import AppKit
import Foundation
import Observation
import SpacedOutCore
import UniformTypeIdentifiers

enum AlertResolutionAction: Sendable {
    case complete
    case dismiss
    case skip
    case snooze(seconds: Int)
    case startTwoMinutes
}

@MainActor
@Observable
final class AppCoordinator {
    let engine: TimerEngine
    let soundHaptics: SoundHapticsService
    let remindersSync: AppleRemindersService
    let notifications: NotificationService
    let hotkeyManager: GlobalHotkeyManager
    let watchdog: WatchdogService
    let focusAccountability: FocusAccountabilityManager

    var isWidgetVisible: Bool = false
    var isMenuBarPopoverVisible: Bool = false
    var isDialExpanded: Bool = false
    var selectedDialMinutes: Int
    var focusInputTrigger: UUID = UUID()
    var lastHotkeyError: String?
    var testPreviewReminder: ReminderItem?
    var focusAccountabilityError: String?

    private var floatingWidgetController: FloatingWidgetController?
    private var fullScreenAlertController: FullScreenAlertController?
    private var statusBarController: StatusBarController?
    private var utilityWindowManager: UtilityWindowManager?

    private var evaluationTimer: Timer?
    private var scheduledRepeatInterval: TimeInterval?
    private var nextLastSeenWriteAt: Date?
    private var nextSyncRetryAt: Date?
    // Process-local request bookkeeping, not proof macOS displayed a banner.
    private var submittedAlertReminderIDs: Set<UUID> = []
    private var notificationSubmissionTokens = NotificationSubmissionTokens()
    private var wakeObserver: NSObjectProtocol?
    private var didStart = false
    private var hasCompletedInitialAppleReconciliation = false
    private var confirmedTermination = false
    private var didReplyToTermination = false
    private var focusPreviewSessionID: UUID?

    init() {
        let engine = TimerEngine()
        let remindersSync = AppleRemindersService()
        remindersSync.configure(
            remindersEnabled: engine.settings.appleRemindersSyncEnabled,
            remindersListName: engine.settings.appleRemindersListName,
            calendarEnabled: engine.settings.appleCalendarSyncEnabled,
            calendarName: engine.settings.appleCalendarName
        )
        engine.attachSyncProvider(remindersSync)

        self.engine = engine
        self.soundHaptics = SoundHapticsService()
        self.remindersSync = remindersSync
        self.notifications = NotificationService()
        self.hotkeyManager = GlobalHotkeyManager()
        self.watchdog = WatchdogService()
        self.focusAccountability = FocusAccountabilityManager()
        self.selectedDialMinutes = engine.settings.defaultDurationMinutes

        wireEngineCallbacks()
    }

    func start() {
        guard !didStart else { return }
        didStart = true

        watchdog.markRunningInstance()
        if watchdog.consumeWatchdogRelaunchFlag() {
            engine.recordWatchdogEvent("Auto-relaunched SpacedOut while active reminder(s) were running")
        }
        watchdog.syncState(armed: engine.shouldArmWatchdog)

        applyActivationPolicy(showDockIcon: engine.settings.showDockIcon)

        notifications.configure()
        notifications.onAction = { [weak self] reminderID, actionID in
            self?.handleNotificationAction(reminderID: reminderID, actionID: actionID)
        }

        remindersSync.onExternalStoreChanged = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.reconcileAppleSyncNow()
            }
        }

        floatingWidgetController = FloatingWidgetController(coordinator: self)
        fullScreenAlertController = FullScreenAlertController(coordinator: self)
        statusBarController = StatusBarController(coordinator: self)
        utilityWindowManager = UtilityWindowManager(coordinator: self)

        registerCurrentHotkey()
        applyDisplayMode(engine.settings.displayMode, initialLaunch: true)

        // re-evaluate immediately after sleep so overdue alerts don't wait
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.reconcileAppleSyncNow()
                self?.evaluateTimersNow()
            }
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.engine.reconcileExistingFromSyncProvider()
            self.completeStartupReconciliation()

            await self.notifications.requestPermissionIfNeeded()
            await self.notifications.refreshAuthorizationStatus()
            await self.remindersSync.requestDefaultAccessIfNeeded(
                reminders: self.engine.settings.appleRemindersSyncEnabled,
                calendar: self.engine.settings.appleCalendarSyncEnabled
            )
            await self.reconcileAppleSyncNow()
        }
    }

    func shutdown() {
        evaluationTimer?.invalidate()
        evaluationTimer = nil
        scheduledRepeatInterval = nil
        nextLastSeenWriteAt = nil
        nextSyncRetryAt = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        hotkeyManager.shutdown()
        engine.touchLastSeen()
        watchdog.clearRunningInstanceIfOwned()
    }

    func showFloatingWidget(focusInput: Bool = false) {
        floatingWidgetController?.show(focusInput: focusInput)
        isWidgetVisible = true
        if focusInput {
            focusInputTrigger = UUID()
        }
    }

    func hideFloatingWidget() {
        floatingWidgetController?.hide()
        isWidgetVisible = false
    }

    func ensureActivePanelKey() {
        if isMenuBarPopoverVisible {
            statusBarController?.makePopoverKeyIfVisible()
        } else {
            floatingWidgetController?.makeKeyIfVisible()
        }
    }

    func toggleFloatingWidget(focusInput: Bool = true) {
        if isWidgetVisible {
            hideFloatingWidget()
        } else {
            showFloatingWidget(focusInput: focusInput)
        }
    }

    func togglePrimaryViaHotkey() {
        switch engine.settings.displayMode {
        case .menuBarOnly:
            statusBarController?.togglePopover()
        case .widgetAndMenuBar, .widgetOnly:
            toggleFloatingWidget(focusInput: true)
        }
    }

    func openHistoryWindow() {
        statusBarController?.closePopover()
        utilityWindowManager?.showHistory()
    }

    func openSettingsWindow() {
        statusBarController?.closePopover()
        utilityWindowManager?.showSettings()
    }

    func openScreenTimeSettings(subpath: String? = nil) {
        let base = "x-apple.systempreferences:com.apple.Screen-Time-Settings.extension"
        let raw = subpath.map { "\(base)?path=\($0)" } ?? base
        if let url = URL(string: raw) {
            NSWorkspace.shared.open(url)
        }
    }

    func applyDisplayMode(_ mode: DisplayMode, initialLaunch: Bool = false) {
        switch mode {
        case .widgetAndMenuBar:
            statusBarController?.setVisible(true)
            statusBarController?.closePopover()
            if initialLaunch || !isWidgetVisible {
                showFloatingWidget(focusInput: false)
            }
        case .menuBarOnly:
            statusBarController?.setVisible(true)
            hideFloatingWidget()
        case .widgetOnly:
            statusBarController?.closePopover()
            statusBarController?.setVisible(lastHotkeyError != nil)
            showFloatingWidget(focusInput: false)
        }
    }

    func applyActivationPolicy(showDockIcon: Bool) {
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
    }

    func resetWidgetPosition() {
        engine.updateSettings { $0.widgetOrigin = nil }
        floatingWidgetController?.resetToDefaultPosition()
    }

    @discardableResult
    func createQuickReminder(from rawInput: String) -> ReminderItem {
        let item = engine.createFromQuickInput(
            rawInput,
            fallbackDurationSeconds: selectedDialMinutes * 60,
            locale: .autoupdatingCurrent
        )
        soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
        return item
    }

    @discardableResult
    func createPresetReminder(minutes: Int, title: String) -> ReminderItem {
        let item = engine.createReminder(
            title: title,
            durationSeconds: minutes * 60
        )
        soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
        return item
    }

    @discardableResult
    func createCalendarReminder(title: String, targetDate: Date, accent: AccentPreset = .mint) -> ReminderItem {
        let seconds = max(10, Int(targetDate.timeIntervalSinceNow.rounded()))
        let item = engine.createReminder(
            title: title,
            durationSeconds: seconds,
            targetDate: targetDate,
            accent: accent
        )
        soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
        return item
    }

    @discardableResult
    func createDialReminder(title: String) -> ReminderItem {
        createPresetReminder(minutes: selectedDialMinutes, title: title)
    }

    func togglePause(id: UUID) {
        engine.togglePause(id: id)
        soundHaptics.performHaptic(.generic, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
        refreshAlertPresentation()
    }

    func adjustRemaining(id: UUID, deltaSeconds: Int) {
        engine.adjustRemaining(id: id, deltaSeconds: deltaSeconds)
        soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
    }

    func updateReminder(
        id: UUID,
        title: String? = nil,
        durationSeconds: Int? = nil,
        targetDate: Date? = nil,
        accent: AccentPreset? = nil,
        firstStep: String? = nil,
        privateReason: String? = nil
    ) {
        engine.updateReminder(
            id: id,
            title: title,
            durationSeconds: durationSeconds,
            targetDate: targetDate,
            accent: accent,
            firstStep: firstStep,
            privateReason: privateReason
        )
        soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        statusBarController?.refreshStatusTitle()
        refreshAlertPresentation()
    }

    func deleteReminder(id: UUID) {
        engine.deleteReminder(id: id)
        submittedAlertReminderIDs.remove(id)
        notificationSubmissionTokens.remove(for: id)
        notifications.clearDelivered(for: id)
        statusBarController?.refreshStatusTitle()
        refreshAlertPresentation()
    }

    func resolveAlert(id: UUID, action: AlertResolutionAction) {
        var clearDeliveredNotification = true
        if isFullScreenAlertActive {
            switch action {
            case .complete:
                break
            case .startTwoMinutes:
                guard currentAlertItem?.id == id,
                      currentAlertItem?.hasFirstStep == true,
                      currentAlertItem?.startState(at: Date()) == .notStarted,
                      engine.quietStartQueue.isEmpty else { return }
            case .snooze, .skip:
                let triggeredIDs = Set(engine.triggeredQueue.map(\.id))
                guard AlertQueueResolutionPolicy.permitsQueuedResolution(
                    reminderID: id,
                    currentAlertID: currentAlertItem?.id,
                    triggeredReminderIDs: triggeredIDs
                ) else { return }
            case .dismiss:
                return
            }
        }

        if let preview = testPreviewReminder, preview.id == id {
            testPreviewReminder = nil
            soundHaptics.performHaptic(.levelChange, enabled: engine.settings.hapticsEnabled)
            refreshAlertPresentation()
            return
        }

        switch action {
        case .complete:
            engine.completeReminder(id: id)
            soundHaptics.performHaptic(.levelChange, enabled: engine.settings.hapticsEnabled)
        case .dismiss:
            engine.dismissReminder(id: id)
        case .skip:
            engine.skipReminder(id: id)
        case .snooze(let seconds):
            engine.snoozeReminder(id: id, addedSeconds: seconds)
            soundHaptics.performHaptic(.alignment, enabled: engine.settings.hapticsEnabled)
        case .startTwoMinutes:
            clearDeliveredNotification = engine.startHelpTimer(id: id)
        }

        if clearDeliveredNotification {
            notifications.clearDelivered(for: id)
            submittedAlertReminderIDs.remove(id)
            notificationSubmissionTokens.remove(for: id)
        }
        if case .startTwoMinutes = action {
            // Keep due reminders visible in the queue and move Starting controls to the nonblocking primary surface.
            showPrimaryReminderSurface()
        }
        statusBarController?.refreshStatusTitle()
        refreshAlertPresentation()
    }

    private func handleNotificationAction(reminderID: UUID, actionID: String) {
        if NotificationService.isDismissAction(actionID) {
            return
        }

        let isStartAction = NotificationService.isStartAction(actionID)
        let isLaterAction = NotificationService.isLaterAction(actionID)
        let isAlreadyDoneAction = NotificationService.isAlreadyDoneAction(actionID)
        if !NotificationService.isCompleteAction(actionID)
            && !NotificationService.isSnoozeAction(actionID)
            && !NotificationService.isSkipAction(actionID)
            && !isStartAction
            && !isLaterAction
            && !isAlreadyDoneAction {
            guard engine.reminders.contains(where: { $0.id == reminderID }) else {
                notifications.clearDelivered(for: reminderID)
                return
            }
            showPrimaryReminderSurface()
            return
        }

        guard engine.triggeredQueue.contains(where: { $0.id == reminderID }) else {
            notifications.clearDelivered(for: reminderID)
            return
        }
        if NotificationService.isSkipAction(actionID) {
            resolveAlert(id: reminderID, action: .skip)
        } else if NotificationService.isCompleteAction(actionID) || isAlreadyDoneAction {
            resolveAlert(id: reminderID, action: .complete)
        } else if NotificationService.isSnoozeAction(actionID) || isLaterAction {
            resolveAlert(id: reminderID, action: .snooze(seconds: 300))
        } else if isStartAction {
            resolveAlert(id: reminderID, action: .startTwoMinutes)
        }
    }

    /// Whether the quiet-start offer is shown for this reminder. Gated by the independent quiet-start mode (U1).
    func offersQuietStart(for item: ReminderItem) -> Bool {
        item.hasFirstStep && engine.settings.quietStartMode.allowsStartAction
    }

    func primaryAlertAction(for item: ReminderItem) -> AlertResolutionAction {
        offersQuietStart(for: item) && item.startState(at: Date()) == .notStarted ? .startTwoMinutes : .complete
    }

    func previewFullScreenAlert() {
        let now = Date()
        do {
            let ambition = try focusAccountability.createAmbition(
                title: "Keyboard Guard Preview",
                purpose: "Practice a transparent completion checkpoint",
                at: now
            )
            let commitment = try focusAccountability.createCommitment(
                title: "Keyboard Guard Preview",
                estimatedDurationSeconds: 15 * 60,
                milestoneTitles: [],
                at: now,
                ambitionID: ambition.id
            )
            let session = try focusAccountability.startSession(
                commitmentID: commitment.id,
                at: now
            )
            focusPreviewSessionID = session.id
            focusAccountabilityError = nil
        } catch {
            focusPreviewSessionID = nil
            focusAccountabilityError = "Could not start focus preview: \(error)"
        }
        testPreviewReminder = ReminderItem(
            title: "Keyboard Guard Preview",
            durationSeconds: 15 * 60,
            createdAt: now.addingTimeInterval(-900),
            targetDate: now,
            status: .triggered,
            accent: .mint
        )
        soundHaptics.playChime(engine.settings.soundPreset, enabled: engine.settings.soundEnabled)
        soundHaptics.performHaptic(.levelChange, enabled: engine.settings.hapticsEnabled)
        refreshAlertPresentation()
    }

    func completeFocusPreview(learned: String, nextAdjustment: String) {
        guard let focusPreviewSessionID else { return }
        do {
            try focusAccountability.endSession(
                id: focusPreviewSessionID,
                outcome: .completed,
                at: Date()
            )
            try focusAccountability.recordReflection(
                sessionID: focusPreviewSessionID,
                outcome: .completed,
                completedThrough: "Finished",
                remaining: "None",
                learned: learned,
                nextAdjustment: nextAdjustment,
                at: Date()
            )
            focusAccountabilityError = nil
        } catch {
            focusAccountabilityError = "Could not record completion: \(error)"
        }
        self.focusPreviewSessionID = nil
    }

    func saveFocusPreviewProgress(
        completedThrough: String,
        remaining: String,
        learned: String,
        nextAdjustment: String
    ) {
        guard let focusPreviewSessionID else { return }
        do {
            try focusAccountability.recordProgress(
                sessionID: focusPreviewSessionID,
                completedThrough: completedThrough,
                remaining: remaining,
                at: Date()
            )
            try focusAccountability.endSession(
                id: focusPreviewSessionID,
                outcome: .partial,
                at: Date()
            )
            try focusAccountability.recordReflection(
                sessionID: focusPreviewSessionID,
                outcome: .partial,
                completedThrough: completedThrough,
                remaining: remaining,
                learned: learned,
                nextAdjustment: nextAdjustment,
                at: Date()
            )
            focusAccountabilityError = nil
        } catch {
            focusAccountabilityError = "Could not save progress: \(error)"
        }
        self.focusPreviewSessionID = nil
    }

    func previewSound(_ preset: SoundPreset) {
        soundHaptics.playChime(preset, enabled: true)
    }

    func togglePresentationSafeMode() {
        engine.updateSettings { $0.presentationSafeMode.toggle() }
        soundHaptics.performHaptic(.generic, enabled: engine.settings.hapticsEnabled)
    }

    func updateGlobalShortcut(_ binding: HotkeyBinding) -> Bool {
        let success = hotkeyManager.register(binding: binding) { [weak self] in
            self?.togglePrimaryViaHotkey()
        }
        if success {
            lastHotkeyError = nil
            engine.updateSettings { $0.globalShortcut = binding }
            if engine.settings.displayMode == .widgetOnly {
                statusBarController?.setVisible(false)
            }
        } else {
            lastHotkeyError = "Could not register \(binding.displayString). Another app or macOS shortcut may already own it."
            _ = hotkeyManager.register(binding: engine.settings.globalShortcut) { [weak self] in
                self?.togglePrimaryViaHotkey()
            }
            if engine.settings.displayMode == .widgetOnly {
                statusBarController?.setVisible(true)
            }
        }
        return success
    }

    func registerCurrentHotkey() {
        let ok = hotkeyManager.register(binding: engine.settings.globalShortcut) { [weak self] in
            self?.togglePrimaryViaHotkey()
        }
        lastHotkeyError = ok ? nil : "Global hotkey \(engine.settings.globalShortcut.displayString) is unavailable (already claimed by another app)."
        if !ok, engine.settings.displayMode == .widgetOnly {
            statusBarController?.setVisible(true)
        }
    }

    func updateAppleRemindersEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await remindersSync.requestAccess()
            engine.updateSettings { $0.appleRemindersSyncEnabled = granted }
            if granted {
                await reconcileAppleSyncNow()
            }
        } else {
            engine.updateSettings { $0.appleRemindersSyncEnabled = false }
        }
    }

    func updateAppleCalendarEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await remindersSync.requestCalendarAccess()
            engine.updateSettings { $0.appleCalendarSyncEnabled = granted }
            if granted {
                await reconcileAppleSyncNow()
            }
        } else {
            engine.updateSettings { $0.appleCalendarSyncEnabled = false }
        }
    }

    func reconcileAppleSyncNow() async {
        if hasCompletedInitialAppleReconciliation {
            let errors = await engine.reconcileAllFromSyncProvider()
            if !errors.isEmpty {
                remindersSync.lastSyncError = errors.joined(separator: "; ")
            }
        } else {
            await engine.reconcileExistingFromSyncProvider()
            completeStartupReconciliation()
        }
        statusBarController?.refreshStatusTitle()
        refreshAlertPresentation()
        rescheduleEvaluationTimer()
    }

    private func completeStartupReconciliation() {
        guard !hasCompletedInitialAppleReconciliation else { return }
        let preexistingOverdue = engine.triggeredQueue
        hasCompletedInitialAppleReconciliation = true
        _ = evaluateTimersNow()
        if !preexistingOverdue.isEmpty {
            handleTriggeredBatch(preexistingOverdue)
        } else {
            refreshAlertPresentation()
            let hasRestoredQuietStart = !engine.quietStartQueue.isEmpty || !engine.pausedQuietStartReminders.isEmpty
            if hasRestoredQuietStart,
               engine.settings.displayMode != .menuBarOnly,
               !engine.settings.presentationSafeMode {
                showFloatingWidget(focusInput: false)
            }
        }
        rescheduleEvaluationTimer()
    }

    func requestIntentionalQuit() {
        guard !isFullScreenAlertActive else { return }
        NSApp.terminate(nil)
    }

    func handleApplicationShouldTerminate() -> NSApplication.TerminateReply {
        guard !isFullScreenAlertActive else { return .terminateCancel }

        if confirmedTermination {
            return .terminateNow
        }

        let unfinished = engine.activeOrPausedReminders.count + engine.triggeredQueue.count
        guard unfinished > 0 && engine.settings.accountabilityWatchdogEnabled else {
            confirmedTermination = true
            return .terminateNow
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Active Reminders Running (\(unfinished))"
        alert.informativeText = "SpacedOut's watchdog restarts missed timers across Mac restarts and force-quits. You can remove timers now, or allow quitting until your next reboot. Only enabled Apple sync destinations are updated or removed."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit Until Reboot")
        alert.addButton(withTitle: "Remove Timers & Quit")

        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            watchdog.recordIntentionalQuitForCurrentBoot()
            engine.recordWatchdogEvent("User quit with \(unfinished) active timer(s); armed to resume on reboot")
            confirmedTermination = true
            return .terminateNow
        case .alertThirdButtonReturn:
            let syncTargets: [SyncIdentifiers] = engine.isAnyAppleSyncEnabled
                ? engine.reminders
                    .filter { $0.status == .active || $0.status == .paused || $0.status == .triggered }
                    .compactMap { item in
                        guard item.externalReminderID != nil || item.externalCalendarEventID != nil else {
                            return nil
                        }
                        return SyncIdentifiers(
                            reminderID: item.externalReminderID,
                            calendarEventID: item.externalCalendarEventID
                        )
                    }
                : []
            guard !syncTargets.isEmpty else {
                engine.removeAllActiveRemindersForQuit(syncExternally: false)
                watchdog.syncStateAndWait(armed: false)
                confirmedTermination = true
                return .terminateNow
            }

            didReplyToTermination = false
            Task { @MainActor [weak self] in
                guard let self else {
                NSApp.reply(toApplicationShouldTerminate: false)
                return
                }

                var syncFailure: String?
                for target in syncTargets {
                    if let error = await self.remindersSync.syncDeleted(
                        reminderID: target.reminderID,
                        calendarEventID: target.calendarEventID
                    ) {
                        syncFailure = error
                    }
                }

                if let syncFailure {
                self.cancelDeferredTerminationBecauseSyncFailed(syncFailure)
                return
                }

                self.engine.removeAllActiveRemindersForQuit(syncExternally: false)
                self.watchdog.syncStateAndWait(armed: false)
                self.confirmedTermination = true
                self.finishDeferredTermination()
            }
            return .terminateLater
        default:
            return .terminateCancel
        }
    }

    private func finishDeferredTermination() {
        guard !didReplyToTermination else { return }
        didReplyToTermination = true
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    private func cancelDeferredTerminationBecauseSyncFailed(_ message: String) {
        guard !didReplyToTermination else { return }
        didReplyToTermination = true
        NSApp.reply(toApplicationShouldTerminate: false)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Apple Sync Could Not Finish"
        alert.informativeText = "\(message)\n\nYour local reminders were kept. Resolve the sync issue and try again."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    func resetAllData() {
        if LaunchAtLoginService.isAvailableInCurrentBundle {
            _ = LaunchAtLoginService.setEnabled(false)
        }
        engine.resetAllData()
        selectedDialMinutes = engine.settings.defaultDurationMinutes
        registerCurrentHotkey()
        applyDisplayMode(engine.settings.displayMode)
    }

    func showPrimaryReminderSurface() {
        if engine.settings.displayMode == .menuBarOnly {
            statusBarController?.openPopover()
        } else {
            showFloatingWidget(focusInput: false)
        }
    }

    func exportICS() {
        let activeReminderCount = engine.reminders.filter { $0.status == .active || $0.status == .triggered }.count
        guard let includeTitles = chooseTitleInclusion(
            what: "calendar file",
            titleCount: activeReminderCount + engine.history.count
        ) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SpacedOut-Reminders.ics"
        panel.allowedContentTypes = [UTType(filenameExtension: "ics") ?? .plainText]
        panel.canCreateDirectories = true

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let content = ICSExporter.export(
            reminders: engine.reminders.filter { $0.status == .active || $0.status == .triggered },
            history: engine.history,
            includeTitles: includeTitles
        )
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            presentExportError(error)
        }
    }

    func exportActivityLog() {
        guard let includeTitles = chooseTitleInclusion(
            what: "activity log",
            titleCount: engine.activityLog.count
        ) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SpacedOut-ActivityLog.txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let content = engine.exportActivityLogText(includeTitles: includeTitles)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            presentExportError(error)
        }
    }

    /// Asks before an export writes titles to a plain-text file (Phase 5, B). Returns nil when the user cancels.
    private func chooseTitleInclusion(what: String, titleCount: Int) -> Bool? {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Include reminder titles in this \(what)?"
        alert.informativeText = "\(titleCount) titles would be written as plain text. Without titles, the file keeps times, durations, and outcomes, and replaces each title with a placeholder."
        alert.addButton(withTitle: "Include Titles")
        alert.addButton(withTitle: "Omit Titles")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn { return true }
        if response == .alertSecondButtonReturn { return false }
        return nil
    }

    private func presentExportError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Export Could Not Be Saved"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    var currentAlertItem: ReminderItem? {
        testPreviewReminder
            ?? engine.quietStartQueue.first
            ?? engine.triggeredQueue.first
            ?? engine.pausedQuietStartReminders.first
    }

    var activeAlertQueueCount: Int {
        if testPreviewReminder != nil { return 1 }
        let activeCount = engine.quietStartQueue.count + engine.triggeredQueue.count
        return activeCount > 0 ? activeCount : engine.pausedQuietStartReminders.count
    }

    private func handleTick() {
        let now = Date()
        let previousAlertID = currentAlertItem?.id
        _ = evaluateTimersNow()
        if previousAlertID != currentAlertItem?.id {
            refreshAlertPresentation()
        }
        if let nextLastSeenWriteAt, now >= nextLastSeenWriteAt {
            engine.touchLastSeen()
            self.nextLastSeenWriteAt = now.addingTimeInterval(300)
        }
        if let nextSyncRetryAt, now >= nextSyncRetryAt {
            self.nextSyncRetryAt = now.addingTimeInterval(60)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let errors = await self.engine.retryPendingSyncDeletions()
                if !errors.isEmpty {
                    self.remindersSync.lastSyncError = errors.joined(separator: "; ")
                }
                if self.engine.pendingSyncDeletions.isEmpty {
                    self.nextSyncRetryAt = nil
                }
                self.rescheduleEvaluationTimer()
            }
        }
        rescheduleEvaluationTimer()
    }

    private func rescheduleEvaluationTimer() {
        guard didStart, hasCompletedInitialAppleReconciliation else { return }

        let now = Date()
        if engine.reminders.isEmpty {
            nextLastSeenWriteAt = nil
        } else if nextLastSeenWriteAt == nil {
            nextLastSeenWriteAt = now.addingTimeInterval(300)
        }

        if engine.pendingSyncDeletions.isEmpty {
            nextSyncRetryAt = nil
        } else if nextSyncRetryAt == nil {
            nextSyncRetryAt = now.addingTimeInterval(60)
        }

        let needsStatusCountdown = (engine.settings.displayMode != .widgetOnly && engine.earliestActiveReminder != nil)
            || !engine.triggeredQueue.isEmpty
            || !engine.quietStartQueue.isEmpty
        let repeatInterval: TimeInterval? = needsStatusCountdown ? 1 : nil
        let nextFireDate: Date?
        if let repeatInterval {
            nextFireDate = now.addingTimeInterval(repeatInterval)
        } else {
            let scheduledDates = [
                engine.nextEvaluationDate,
                nextLastSeenWriteAt,
                nextSyncRetryAt
            ].compactMap { $0 }
            nextFireDate = scheduledDates.min()
        }

        guard let nextFireDate else {
            evaluationTimer?.invalidate()
            evaluationTimer = nil
            scheduledRepeatInterval = nil
            return
        }

        if let evaluationTimer, evaluationTimer.isValid,
           scheduledRepeatInterval == repeatInterval {
            if repeatInterval != nil
                || abs(evaluationTimer.fireDate.timeIntervalSince(nextFireDate)) < 0.5 {
                return
            }
        }

        evaluationTimer?.invalidate()
        let fireDate = max(now.addingTimeInterval(0.05), nextFireDate)
        let timer = Timer(
            fire: fireDate,
            interval: repeatInterval ?? 0,
            repeats: repeatInterval != nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTick()
            }
        }
        timer.tolerance = repeatInterval == nil ? 1 : 0.1
        RunLoop.main.add(timer, forMode: .common)
        evaluationTimer = timer
        scheduledRepeatInterval = repeatInterval
    }

    @discardableResult
    private func evaluateTimersNow() -> [ReminderItem] {
        guard hasCompletedInitialAppleReconciliation else { return [] }
        let triggered = engine.evaluateDueReminders()
        statusBarController?.refreshStatusTitle()
        return triggered
    }

    private func wireEngineCallbacks() {
        engine.onPreAlert = { [weak self] reminder in
            guard let self else { return }
            let secondsLeft = max(1, Int(ceil(reminder.remainingSeconds(at: Date()))))
            self.notifications.postPreAlertBanner(for: reminder, secondsRemaining: secondsLeft)
            self.soundHaptics.performHaptic(.alignment, enabled: self.engine.settings.hapticsEnabled)
        }

        engine.onTriggered = { [weak self] triggered in
            guard let self, !triggered.isEmpty else { return }
            self.handleTriggeredBatch(triggered)
        }

        engine.onRemindersChanged = { [weak self] in
            guard let self else { return }
            let triggeredIDs = Set(self.engine.triggeredQueue.map(\.id))
            self.submittedAlertReminderIDs.formIntersection(triggeredIDs)
            self.notificationSubmissionTokens.retain(only: triggeredIDs)
            self.watchdog.syncState(armed: self.engine.shouldArmWatchdog)
            self.rescheduleEvaluationTimer()
        }

        engine.onSettingsChanged = { [weak self] settings in
            guard let self else { return }
            self.refreshAlertPresentation()
            self.remindersSync.configure(
                remindersEnabled: settings.appleRemindersSyncEnabled,
                remindersListName: settings.appleRemindersListName,
                calendarEnabled: settings.appleCalendarSyncEnabled,
                calendarName: settings.appleCalendarName
            )
            self.floatingWidgetController?.applySettings(settings)
            self.utilityWindowManager?.applyTheme(settings.themeMode)
            self.statusBarController?.applySettings(settings)
            self.applyActivationPolicy(showDockIcon: settings.showDockIcon)
            self.watchdog.syncState(armed: self.engine.shouldArmWatchdog)
            self.rescheduleEvaluationTimer()
        }
    }

    private func handleNotificationSubmissionFailure(reminderID: UUID, attemptToken: UUID) {
        guard notificationSubmissionTokens.isCurrent(attemptToken, for: reminderID) else { return }
        notificationSubmissionTokens.remove(for: reminderID)
        submittedAlertReminderIDs.remove(reminderID)
        engine.clearAlertSubmissionTimestampAfterFailure(for: reminderID)
        // The banner did not reach the user, so the widget is the only visible surface for this reminder (U1 integration fix).
        if AlertPresentationPolicy.opensWidgetWhenDue(settings: engine.settings, banner: .unavailable) {
            showFloatingWidget(focusInput: false)
        }
    }

    private func handleTriggeredBatch(_ triggered: [ReminderItem]) {
        guard !triggered.isEmpty else { return }
        let batchIDs = Set(triggered.map(\.id))
        let ordered = engine.triggeredQueue.filter { batchIDs.contains($0.id) }
        guard !ordered.isEmpty else { return }

        soundHaptics.playChime(engine.settings.soundPreset, enabled: engine.settings.soundEnabled)
        soundHaptics.performHaptic(.levelChange, enabled: engine.settings.hapticsEnabled)
        let banner: BannerDeliveryState = notifications.bannersAvailable ? .available : .unavailable
        for item in ordered where submittedAlertReminderIDs.insert(item.id).inserted {
            let attemptToken = notificationSubmissionTokens.begin(for: item.id)
            _ = engine.recordNotificationSubmission(for: item.id)
            notifications.postDueBanner(for: item, soundEnabled: engine.settings.soundEnabled, offersQuietStart: offersQuietStart(for: item)) { [weak self] in
                self?.handleNotificationSubmissionFailure(reminderID: item.id, attemptToken: attemptToken)
            }
        }
        // Alert intensity (U1) decides whether the widget opens when a reminder is due. An undeliverable banner also opens it.
        if AlertPresentationPolicy.opensWidgetWhenDue(settings: engine.settings, banner: banner) {
            showFloatingWidget(focusInput: false)
        }
    }

    var isFullScreenAlertActive: Bool {
        // Ordinary reminder presentation is always non-blocking. The panel remains available
        // only for the explicit in-app preview.
        testPreviewReminder != nil
    }

    func refreshAlertPresentation() {
        guard hasCompletedInitialAppleReconciliation else { return }
        if isFullScreenAlertActive {
            fullScreenAlertController?.showOrUpdate()
        } else {
            fullScreenAlertController?.dismissAll()
        }
    }
}
