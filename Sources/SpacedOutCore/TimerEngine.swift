import Foundation
import Observation

public protocol ClockProviding: Sendable {
    var now: Date { get }
}

public struct SystemClock: ClockProviding {
    public init() {}
    public var now: Date { Date() }
}

public struct SyncIdentifiers: Equatable, Sendable {
    public var reminderID: String?
    public var calendarEventID: String?

    public init(reminderID: String? = nil, calendarEventID: String? = nil) {
        self.reminderID = reminderID
        self.calendarEventID = calendarEventID
    }
}

public struct ExternalSyncSnapshot: Equatable, Sendable {
    public var reminderExists: Bool?
    public var reminderCompleted: Bool
    public var reminderTitle: String?
    public var reminderTargetDate: Date?
    public var calendarEventExists: Bool?
    public var calendarTitle: String?
    public var calendarTargetDate: Date?

    public init(
        reminderExists: Bool? = nil,
        reminderCompleted: Bool = false,
        reminderTitle: String? = nil,
        reminderTargetDate: Date? = nil,
        calendarEventExists: Bool? = nil,
        calendarTitle: String? = nil,
        calendarTargetDate: Date? = nil
    ) {
        self.reminderExists = reminderExists
        self.reminderCompleted = reminderCompleted
        self.reminderTitle = reminderTitle
        self.reminderTargetDate = reminderTargetDate
        self.calendarEventExists = calendarEventExists
        self.calendarTitle = calendarTitle
        self.calendarTargetDate = calendarTargetDate
    }
}

@MainActor
public protocol AppleSyncProviding: AnyObject {
    func syncCreated(_ reminder: ReminderItem) async -> SyncIdentifiers
    func syncUpdated(_ reminder: ReminderItem) async
    func syncCompleted(_ reminder: ReminderItem) async
    func syncDeleted(reminderID: String?, calendarEventID: String?) async -> String?
    func fetchExternalSnapshot(for reminder: ReminderItem) async -> ExternalSyncSnapshot?
}

public typealias RemindersSyncProviding = AppleSyncProviding

@MainActor
@Observable
public final class TimerEngine {
    public private(set) var reminders: [ReminderItem] = []
    public private(set) var history: [HistoryEntry] = []
    public private(set) var activityLog: [ActivityLogEntry] = []
    public private(set) var pendingSyncDeletions: [PendingSyncDeletion] = []
    public private(set) var settings: AppSettings = AppSettings()
    public private(set) var lastPersistenceError: String?
    /// Most recent timer adjustment, kept for a short Undo window (Phase 4, U5). Cleared implicitly when the reminder changes again.
    private var lastAdjustment: AdjustmentRecord?

    private struct AdjustmentRecord {
        let reminderID: UUID
        let previous: ReminderItem
        let resulting: ReminderItem
        let deltaSeconds: Int
        let appliedAt: Date
    }

    public static let adjustmentUndoWindowSeconds: TimeInterval = 10

    private let clock: ClockProviding
    private let store: StatePersisting
    private weak var syncProvider: AppleSyncProviding?
    private var lastSeenAt: Date?
    private var persistenceLoadFailed = false
    private var isRetryingPendingSyncDeletions = false

    public var onPreAlert: ((ReminderItem) -> Void)?
    public var onTriggered: (([ReminderItem]) -> Void)?
    public var onSettingsChanged: ((AppSettings) -> Void)?
    public var onRemindersChanged: (() -> Void)?

    private static let maxDurationSeconds = 365 * 86400
    private static let maxActivityLogEntries = 1500

    public init(
        clock: ClockProviding = SystemClock(),
        store: StatePersisting = AtomicJSONStore(),
        syncProvider: AppleSyncProviding? = nil
    ) {
        self.clock = clock
        self.store = store
        self.syncProvider = syncProvider
        loadInitialState()
    }

    public func attachSyncProvider(_ provider: AppleSyncProviding?) {
        self.syncProvider = provider
    }

    public var isAnyAppleSyncEnabled: Bool {
        settings.appleRemindersSyncEnabled || settings.appleCalendarSyncEnabled
    }

    public var shouldArmWatchdog: Bool {
        settings.accountabilityWatchdogEnabled
            && (!activeOrPausedReminders.isEmpty || !triggeredQueue.isEmpty)
    }

    public var activeOrPausedReminders: [ReminderItem] {
        reminders
            .filter { $0.status == .active || $0.status == .paused }
            .sorted { lhs, rhs in
                if lhs.status != rhs.status { return lhs.status == .active }
                return lhs.targetDate < rhs.targetDate
            }
    }

    public var triggeredQueue: [ReminderItem] {
        reminders
            .filter { $0.status == .triggered }
            .sorted { $0.targetDate < $1.targetDate }
    }

    public var quietStartQueue: [ReminderItem] {
        reminders
            .filter { $0.status == .active && $0.startState(at: clock.now) == .quietCountdown }
            .sorted { ($0.helpStartChosenAt ?? .distantFuture) < ($1.helpStartChosenAt ?? .distantFuture) }
    }

    public var pausedQuietStartReminders: [ReminderItem] {
        reminders
            .filter { $0.status == .paused && $0.startState(at: clock.now) == .quietCountdown }
            .sorted { ($0.helpStartChosenAt ?? .distantFuture) < ($1.helpStartChosenAt ?? .distantFuture) }
    }

    public var earliestActiveReminder: ReminderItem? {
        reminders
            .filter { $0.status == .active && $0.helpStartChosenAt == nil }
            .min { $0.targetDate < $1.targetDate }
    }

    public var nextEvaluationDate: Date? {
        let now = clock.now
        let preAlertEnabled = settings.preAlertCountdownEnabled
        return reminders
            .filter { $0.status == .active && $0.helpStartChosenAt == nil }
            .map { item in
                if preAlertEnabled && !item.preAlertSent {
                    return min(item.targetDate, item.targetDate.addingTimeInterval(-TimeInterval(settings.preAlertSeconds)))
                }
                return item.targetDate
            }
            .map { max(now, $0) }
            .min()
    }

    public var currentPreAlertReminder: ReminderItem? {
        guard settings.preAlertCountdownEnabled else { return nil }
        let now = clock.now
        let window = TimeInterval(settings.preAlertSeconds)
        return reminders
            .filter { $0.status == .active && $0.helpStartChosenAt == nil }
            .filter {
                let rem = $0.remainingSeconds(at: now)
                return rem > 0 && rem <= window
            }
            .min { $0.targetDate < $1.targetDate }
    }

    @discardableResult
    public func createFromQuickInput(
        _ rawInput: String,
        fallbackDurationSeconds: Int? = nil,
        accent: AccentPreset = .mint,
        locale: Locale = Locale(identifier: "en_US")
    ) -> ReminderItem {
        let now = clock.now
        let fallback = fallbackDurationSeconds ?? (settings.defaultDurationMinutes * 60)
        let parsed = QuickInputParser.parse(rawInput, now: now, fallbackDurationSeconds: fallback, locale: locale)

        switch parsed.target {
        case .duration(let seconds):
            return createReminder(title: parsed.title, durationSeconds: seconds, accent: accent)
        case .clockTime(let targetDate, let secondsFromNow):
            return createReminder(title: parsed.title, durationSeconds: secondsFromNow, targetDate: targetDate, accent: accent)
        }
    }

    @discardableResult
    public func createReminder(
        title: String,
        durationSeconds: Int,
        targetDate: Date? = nil,
        accent: AccentPreset = .mint
    ) -> ReminderItem {
        let now = clock.now
        let resolvedTarget: Date
        let resolvedDuration: Int
        if let targetDate {
            let earliestTarget = now.addingTimeInterval(5)
            let latestTarget = now.addingTimeInterval(TimeInterval(Self.maxDurationSeconds))
            resolvedTarget = min(max(earliestTarget, targetDate), latestTarget)
            let delta = Int(resolvedTarget.timeIntervalSince(now).rounded())
            resolvedDuration = max(5, min(Self.maxDurationSeconds, delta))
        } else {
            resolvedDuration = max(5, min(Self.maxDurationSeconds, durationSeconds))
            resolvedTarget = now.addingTimeInterval(TimeInterval(resolvedDuration))
        }

        let item = ReminderItem(
            title: title,
            durationSeconds: resolvedDuration,
            createdAt: now,
            startedAt: now,
            targetDate: resolvedTarget,
            status: .active,
            accent: accent
        )

        reminders.append(item)
        appendLog(
            kind: .created,
            reminderID: item.id,
            title: item.displayTitle,
            details: "Scheduled for \(item.formattedTargetDate(relativeTo: now)) (\(ReminderItem.formatDuration(resolvedDuration)))"
        )
        persistState()
        onRemindersChanged?()

        if isAnyAppleSyncEnabled, let syncProvider {
            let itemID = item.id
            Task { @MainActor [weak self] in
                let ids = await syncProvider.syncCreated(item)
                guard let self else {
                    _ = await syncProvider.syncDeleted(
                        reminderID: ids.reminderID,
                        calendarEventID: ids.calendarEventID
                    )
                    return
                }
                guard let currentIndex = self.reminders.firstIndex(where: { $0.id == itemID }) else {
                    self.queueSyncDeletion(
                        reminderID: ids.reminderID,
                        calendarEventID: ids.calendarEventID
                    )
                    self.persistState()
                    self.onRemindersChanged?()
                    await self.retryPendingSyncDeletions()
                    return
                }

                let currentReminder = self.reminders[currentIndex]
                self.setExternalSyncIDs(ids, for: itemID)
                if currentReminder != item {
                    var updatedReminder = currentReminder
                    updatedReminder.externalReminderID = ids.reminderID
                    updatedReminder.externalCalendarEventID = ids.calendarEventID
                    await syncProvider.syncUpdated(updatedReminder)
                }
            }
        }
        return item
    }

    public func updateReminder(
        id: UUID,
        title: String? = nil,
        durationSeconds: Int? = nil,
        targetDate: Date? = nil,
        accent: AccentPreset? = nil,
        firstStep: String? = nil,
        privateReason: String? = nil
    ) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        var item = reminders[idx]
        let now = clock.now
        var changeNotes: [String] = []

        if let title {
            let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned != item.title {
                item.title = cleaned
                // Phase 8 (B): the change is logged without either title. Historical entries still hold the
                // old format, which export redacts (ActivityLogRedaction).
                changeNotes.append("title changed")
            }
        }

        if let firstStep {
            let cleaned = firstStep.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = cleaned.isEmpty ? nil : cleaned
            if normalized != item.firstStep {
                item.firstStep = normalized
                changeNotes.append("first step updated")
            }
        }

        if let privateReason {
            let cleaned = privateReason.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = cleaned.isEmpty ? nil : cleaned
            if normalized != item.privateReason {
                item.privateReason = normalized
                changeNotes.append("private note updated")
            }
        }

        if let targetDate {
            let clampedTarget = min(
                max(now.addingTimeInterval(10), targetDate),
                now.addingTimeInterval(TimeInterval(Self.maxDurationSeconds))
            )
            let newDuration = max(10, min(Self.maxDurationSeconds, Int(clampedTarget.timeIntervalSince(now).rounded())))
            item.durationSeconds = newDuration
            item.targetDate = clampedTarget
            item.startedAt = now
            item.helpStartChosenAt = nil
            if item.status == .paused {
                item.pausedRemainingSeconds = TimeInterval(newDuration)
            } else if item.status == .triggered {
                item.status = .active
            }
            if newDuration > settings.preAlertSeconds {
                item.preAlertSent = false
            }
            changeNotes.append("scheduled for \(item.formattedTargetDate(relativeTo: now))")
        } else if let durationSeconds {
            let clamped = max(10, min(Self.maxDurationSeconds, durationSeconds))
            item.durationSeconds = clamped
            if item.status == .paused {
                item.pausedRemainingSeconds = TimeInterval(clamped)
            } else if item.status == .active || item.status == .triggered {
                item.status = .active
                item.startedAt = now
                item.targetDate = now.addingTimeInterval(TimeInterval(clamped))
                item.helpStartChosenAt = nil
                if clamped > settings.preAlertSeconds {
                    item.preAlertSent = false
                }
            }
            changeNotes.append("duration -> \(ReminderItem.formatDuration(clamped))")
        }

        if let accent, accent != item.accent {
            item.accent = accent
        }

        reminders[idx] = item
        if !changeNotes.isEmpty {
            appendLog(
                kind: .edited,
                reminderID: item.id,
                title: item.displayTitle,
                details: changeNotes.joined(separator: "; ")
            )
        }
        persistState()
        onRemindersChanged?()

        if isAnyAppleSyncEnabled, let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(item)
            }
        }
    }

    public func adjustRemaining(id: UUID, deltaSeconds: Int) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        var item = reminders[idx]
        let previousItem = item
        let now = clock.now

        switch item.status {
        case .active:
            let currentRem = item.remainingSeconds(at: now)
            let proposedRem = currentRem + TimeInterval(deltaSeconds)
            let nextRem = deltaSeconds >= 0
                ? max(10, proposedRem)
                : max(10, min(TimeInterval(Self.maxDurationSeconds), proposedRem))
            if item.helpStartChosenAt != nil {
                item.helpStartChosenAt = now.addingTimeInterval(nextRem - ReminderItem.helpStartDurationSeconds)
            } else {
                item.targetDate = now.addingTimeInterval(nextRem)
            }
            if nextRem <= TimeInterval(Self.maxDurationSeconds), Int(nextRem.rounded()) > item.durationSeconds {
                item.durationSeconds = Int(nextRem.rounded())
            }
            if nextRem > TimeInterval(settings.preAlertSeconds) {
                item.preAlertSent = false
            }
        case .paused:
            let currentRem = item.pausedRemainingSeconds ?? TimeInterval(item.durationSeconds)
            let proposedRem = currentRem + TimeInterval(deltaSeconds)
            let nextRem = deltaSeconds >= 0
                ? max(10, proposedRem)
                : max(10, min(TimeInterval(Self.maxDurationSeconds), proposedRem))
            item.pausedRemainingSeconds = nextRem
            if nextRem <= TimeInterval(Self.maxDurationSeconds), Int(nextRem.rounded()) > item.durationSeconds {
                item.durationSeconds = Int(nextRem.rounded())
            }
            if nextRem > TimeInterval(settings.preAlertSeconds) {
                item.preAlertSent = false
            }
        case .triggered, .completed, .dismissed:
            return
        }

        reminders[idx] = item
        lastAdjustment = AdjustmentRecord(
            reminderID: item.id,
            previous: previousItem,
            resulting: item,
            deltaSeconds: deltaSeconds,
            appliedAt: now
        )
        let sign = deltaSeconds >= 0 ? "+" : "-"
        appendLog(
            kind: .adjusted,
            reminderID: item.id,
            title: item.displayTitle,
            details: "\(sign)\(ReminderItem.formatDuration(abs(deltaSeconds))) (ends \(item.formattedTargetDate(relativeTo: now)))"
        )
        persistState()

        if isAnyAppleSyncEnabled, let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(item)
            }
        }
    }

    /// Label for an Undo control. Available only for the most recent adjustment of this reminder, within the undo window, and only while the reminder is unchanged since that adjustment.
    public func adjustmentUndoLabel(for id: UUID) -> String? {
        guard let record = currentAdjustmentRecord(for: id) else { return nil }
        let sign = record.deltaSeconds >= 0 ? "+" : "-"
        return "Undo \(sign)\(ReminderItem.spokenDuration(abs(record.deltaSeconds)))"
    }

    @discardableResult
    public func undoLastAdjustment(id: UUID) -> Bool {
        guard let record = currentAdjustmentRecord(for: id),
              let idx = reminders.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let restored = record.previous
        reminders[idx] = restored
        lastAdjustment = nil
        let sign = record.deltaSeconds >= 0 ? "+" : "-"
        appendLog(
            kind: .adjusted,
            reminderID: restored.id,
            title: restored.displayTitle,
            details: "Undid \(sign)\(ReminderItem.formatDuration(abs(record.deltaSeconds))) (ends \(restored.formattedTargetDate(relativeTo: clock.now)))"
        )
        persistState()
        if isAnyAppleSyncEnabled, let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(restored)
            }
        }
        onRemindersChanged?()
        return true
    }

    private func currentAdjustmentRecord(for id: UUID) -> AdjustmentRecord? {
        guard let record = lastAdjustment,
              record.reminderID == id,
              let current = reminders.first(where: { $0.id == id }),
              current == record.resulting else {
            return nil
        }
        let elapsed = clock.now.timeIntervalSince(record.appliedAt)
        guard elapsed >= 0, elapsed < Self.adjustmentUndoWindowSeconds else { return nil }
        return record
    }

    public func togglePause(id: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        var item = reminders[idx]
        let now = clock.now
        let logKind: ActivityEventKind
        let detail: String

        if item.status == .active {
            let rem: TimeInterval
            if item.helpStartChosenAt != nil {
                rem = item.helpStartRemainingSeconds(at: now) ?? 0
            } else {
                rem = max(1, item.targetDate.timeIntervalSince(now))
            }
            item.pausedRemainingSeconds = rem
            item.status = .paused
            logKind = .paused
            detail = "Paused with \(ReminderItem.formatDuration(Int(rem.rounded()))) remaining"
        } else if item.status == .paused {
            let rem = max(0, item.pausedRemainingSeconds ?? TimeInterval(item.durationSeconds))
            if let helpStartChosenAt = item.helpStartChosenAt {
                if rem > 0 {
                    item.helpStartChosenAt = now.addingTimeInterval(rem - ReminderItem.helpStartDurationSeconds)
                } else {
                    item.helpStartChosenAt = helpStartChosenAt
                }
            } else {
                item.targetDate = now.addingTimeInterval(max(1, rem))
            }
            item.pausedRemainingSeconds = nil
            item.status = .active
            logKind = .resumed
            detail = "Resumed; ends \(item.formattedTargetDate(relativeTo: now))"
        } else {
            return
        }

        reminders[idx] = item
        appendLog(kind: logKind, reminderID: item.id, title: item.displayTitle, details: detail)
        persistState()

        if isAnyAppleSyncEnabled, let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(item)
            }
        }
    }

    public func deleteReminder(id: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        let removed = reminders.remove(at: idx)
        queueSyncDeletion(for: removed)
        appendLog(
            kind: .deleted,
            reminderID: removed.id,
            title: removed.displayTitle,
            details: "Removed active reminder"
        )
        persistState()
        onRemindersChanged?()

        schedulePendingSyncDeletionRetry()
    }

    public func removeAllActiveRemindersForQuit(syncExternally: Bool = true) {
        let toRemove = reminders.filter { $0.status == .active || $0.status == .paused || $0.status == .triggered }
        guard !toRemove.isEmpty else { return }
        for item in toRemove {
            if syncExternally {
                queueSyncDeletion(for: item)
            }
            appendLog(
                kind: .deleted,
                reminderID: item.id,
                title: item.displayTitle,
                details: "Removed before quitting app"
            )
        }
        reminders.removeAll()
        persistState()
        onRemindersChanged?()
        if syncExternally {
            schedulePendingSyncDeletionRetry()
        }
    }

    @discardableResult
    public func evaluateDueReminders() -> [ReminderItem] {
        let now = clock.now
        var newlyTriggered: [ReminderItem] = []
        var preAlerts: [ReminderItem] = []
        var didMutate = false

        for idx in reminders.indices {
            guard reminders[idx].status == .active,
                  reminders[idx].helpStartChosenAt == nil else { continue }
            let remaining = reminders[idx].targetDate.timeIntervalSince(now)

            if remaining <= 0 {
                reminders[idx].status = .triggered
                reminders[idx].dueAt = reminders[idx].dueAt ?? reminders[idx].targetDate
                newlyTriggered.append(reminders[idx])
                appendLog(
                    kind: .triggered,
                    reminderID: reminders[idx].id,
                    title: reminders[idx].displayTitle,
                    details: "Due time reached"
                )
                didMutate = true
            } else if settings.preAlertCountdownEnabled,
                      !reminders[idx].preAlertSent,
                      remaining <= TimeInterval(settings.preAlertSeconds) {
                reminders[idx].preAlertSent = true
                preAlerts.append(reminders[idx])
                didMutate = true
            }
        }

        if didMutate {
            persistState()
            if !newlyTriggered.isEmpty {
                onRemindersChanged?()
            }
        }

        for item in preAlerts {
            onPreAlert?(item)
        }

        if !newlyTriggered.isEmpty {
            onTriggered?(newlyTriggered)
        }

        return newlyTriggered
    }

    public func snoozeReminder(id: UUID, addedSeconds: Int) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        let eligible = reminders[idx].status == .triggered
            || (reminders[idx].status == .active && reminders[idx].helpStartChosenAt != nil)
        guard eligible else { return }
        let now = clock.now
        let clamped = max(10, min(Self.maxDurationSeconds, addedSeconds))

        var item = reminders[idx]
        item.firstActionAt = item.firstActionAt ?? now
        item.status = .active
        item.targetDate = now.addingTimeInterval(TimeInterval(clamped))
        item.pausedRemainingSeconds = nil
        item.helpStartChosenAt = nil
        item.snoozeCount += 1
        item.totalSnoozedSeconds += clamped
        item.preAlertSent = false

        reminders[idx] = item
        appendLog(
            kind: .snoozed,
            reminderID: item.id,
            title: item.displayTitle,
            details: "Snoozed +\(ReminderItem.formatDuration(clamped)) (#\(item.snoozeCount))"
        )
        persistState()
        onRemindersChanged?()

        if isAnyAppleSyncEnabled, let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(item)
            }
        }
    }

    @discardableResult
    public func startHelpTimer(id: UUID) -> Bool {
        guard let idx = reminders.firstIndex(where: { $0.id == id }),
              reminders[idx].status == .triggered,
              reminders[idx].hasFirstStep,
              settings.quietStartMode.allowsStartAction,
              quietStartQueue.isEmpty else {
            return false
        }

        let previousItem = reminders[idx]
        let previousActivityLog = activityLog
        let now = clock.now
        var item = reminders[idx]
        item.firstActionAt = item.firstActionAt ?? now
        item.status = .active
        item.helpStartChosenAt = now
        item.preAlertSent = true
        reminders[idx] = item
        appendLog(
            kind: .startChosen,
            reminderID: item.id,
            title: item.displayTitle,
            details: "Started the two-minute first step"
        )
        persistState()
        guard lastPersistenceError == nil else {
            reminders[idx] = previousItem
            activityLog = previousActivityLog
            onRemindersChanged?()
            return false
        }
        onRemindersChanged?()
        return true
    }

    @discardableResult
    public func recordNotificationSubmission(for id: UUID) -> Date? {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return nil }
        if let submittedAt = reminders[idx].alertShownAt { return submittedAt }
        let submittedAt = clock.now
        reminders[idx].alertShownAt = submittedAt
        persistState()
        return submittedAt
    }

    public func clearAlertSubmissionTimestampAfterFailure(for id: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }),
              reminders[idx].status == .triggered,
              reminders[idx].firstActionAt == nil,
              reminders[idx].alertShownAt != nil else { return }
        reminders[idx].alertShownAt = nil
        persistState()
    }

    public func completeReminder(id: UUID) {
        markFirstAction(for: id)
        archiveReminder(id: id, outcome: .completed)
    }

    public func dismissReminder(id: UUID) {
        markFirstAction(for: id)
        archiveReminder(id: id, outcome: .dismissed)
    }

    public func skipReminder(id: UUID) {
        markFirstAction(for: id)
        archiveReminder(id: id, outcome: .skipped)
    }

    private func markFirstAction(for id: UUID) {
        guard let index = reminders.firstIndex(where: { $0.id == id }),
              reminders[index].firstActionAt == nil else { return }
        reminders[index].firstActionAt = clock.now
    }

    private func archiveReminder(
        id: UUID,
        outcome: HistoryOutcome,
        customLogKind: ActivityEventKind? = nil,
        customLogDetail: String? = nil
    ) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        var item = reminders.remove(at: idx)
        if outcome == .dismissed {
            queueSyncDeletion(for: item)
        }
        let now = clock.now
        item.status = outcome == .completed ? .completed : .dismissed
        item.completedAt = now

        let actualElapsed = max(0, Int(now.timeIntervalSince(item.createdAt).rounded()))
        let entry = HistoryEntry(
            title: item.title,
            plannedDurationSeconds: item.durationSeconds,
            actualElapsedSeconds: actualElapsed,
            createdAt: item.createdAt,
            finishedAt: now,
            outcome: outcome,
            snoozeCount: item.snoozeCount,
            accent: item.accent,
            dueAt: item.dueAt ?? item.targetDate,
            timeToActionSeconds: item.alertShownAt.flatMap { submittedAt in
                item.firstActionAt.map { max(0, Int($0.timeIntervalSince(submittedAt).rounded())) }
            },
            hadFirstStep: item.hasFirstStep
        )

        history.insert(entry, at: 0)
        applyRetention()
        appendLog(
            kind: customLogKind ?? (outcome == .completed ? .completed : (outcome == .skipped ? .skipped : .dismissed)),
            reminderID: item.id,
            title: item.displayTitle,
            details: customLogDetail ?? (
                outcome == .completed
                    ? "Completed after \(ReminderItem.formatDuration(actualElapsed))"
                    : (outcome == .skipped ? "Skipped without completing" : "Dismissed without completing")
            )
        )
        persistState()
        onRemindersChanged?()

        if isAnyAppleSyncEnabled, let syncProvider {
            if outcome == .completed {
                Task { @MainActor in
                    await syncProvider.syncCompleted(item)
                }
            } else {
                schedulePendingSyncDeletionRetry()
            }
        }
    }

    @discardableResult
    public func reconcileAllFromSyncProvider() async -> [String] {
        guard isAnyAppleSyncEnabled, let syncProvider else { return [] }
        let deletionErrors = await retryPendingSyncDeletions()

        let missingSyncTargets = reminders.filter { item in
            let isPending = item.status == .active || item.status == .paused || item.status == .triggered
            let missingEnabledCopy = (settings.appleRemindersSyncEnabled && item.externalReminderID == nil)
                || (settings.appleCalendarSyncEnabled && item.externalCalendarEventID == nil)
            return isPending && missingEnabledCopy
        }
        for item in missingSyncTargets {
            let ids = await syncProvider.syncCreated(item)
            setExternalSyncIDs(ids, for: item.id)
            if let currentItem = reminders.first(where: { $0.id == item.id }), currentItem != item {
                await syncProvider.syncUpdated(currentItem)
            }
        }

        await reconcileExistingFromSyncProvider()
        return deletionErrors
    }

    public func reconcileExistingFromSyncProvider() async {
        guard isAnyAppleSyncEnabled, let syncProvider else { return }
        let snapshotTargets = reminders.filter {
            ($0.status == .active || $0.status == .paused || $0.status == .triggered)
                && ($0.externalReminderID != nil || $0.externalCalendarEventID != nil)
        }
        for item in snapshotTargets {
            guard let snapshot = await syncProvider.fetchExternalSnapshot(for: item) else { continue }
            applyExternalSnapshot(snapshot, for: item.id)
        }
    }

    @discardableResult
    public func retryPendingSyncDeletions() async -> [String] {
        guard isAnyAppleSyncEnabled,
              let syncProvider,
              !isRetryingPendingSyncDeletions else {
            return []
        }
        isRetryingPendingSyncDeletions = true
        defer { isRetryingPendingSyncDeletions = false }

        var attempted = Set<UUID>()
        var errors: [String] = []
        while let deletion = pendingSyncDeletions.first(where: { !attempted.contains($0.id) }) {
            attempted.insert(deletion.id)
            if let error = await syncProvider.syncDeleted(
                reminderID: deletion.reminderID,
                calendarEventID: deletion.calendarEventID
            ) {
                errors.append(error)
                continue
            }
            pendingSyncDeletions.removeAll { $0.id == deletion.id }
            persistState()
            onRemindersChanged?()
        }
        return errors
    }

    public func applyExternalSnapshot(_ snapshot: ExternalSyncSnapshot, for reminderID: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == reminderID }) else { return }
        var item = reminders[idx]
        let now = clock.now

        let missingReminder = item.externalReminderID != nil && snapshot.reminderExists == false
        let missingCalendar = item.externalCalendarEventID != nil && snapshot.calendarEventExists == false

        if (missingReminder || missingCalendar) && !snapshot.reminderCompleted {
            let missingSources = [
                missingReminder ? "Apple Reminders" : nil,
                missingCalendar ? "Apple Calendar" : nil
            ].compactMap { $0 }.joined(separator: " and ")
            let details = "Could not find the linked item in \(missingSources); kept the local reminder for review"
            if !activityLog.contains(where: { $0.reminderID == item.id && $0.details == details }) {
                appendLog(
                    kind: .externalSyncUpdated,
                    reminderID: item.id,
                    title: item.displayTitle,
                    details: details
                )
                persistState()
            }
            return
        }

        if snapshot.reminderCompleted {
            archiveReminder(
                id: item.id,
                outcome: .completed,
                customLogKind: .externalSyncUpdated,
                customLogDetail: "Marked completed in Apple Reminders"
            )
            return
        }

        // check title or schedule changes from either Apple Reminders or Apple Calendar
        var changedFields: [String] = []
        var changeSource = "Apple Sync"

        let currentTitle = item.displayTitle
        if let rTitle = snapshot.reminderTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rTitle.isEmpty, rTitle != currentTitle {
            item.title = rTitle
            changedFields.append("title -> '\(rTitle)'")
            changeSource = "Apple Reminders"
        } else if let cTitle = snapshot.calendarTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !cTitle.isEmpty, cTitle != currentTitle {
            item.title = cTitle
            changedFields.append("title -> '\(cTitle)'")
            changeSource = "Apple Calendar"
        }

        if item.status != .paused {
            if let rDate = snapshot.reminderTargetDate,
               abs(rDate.timeIntervalSince(item.targetDate)) > 59 {
                applyExternalTargetDate(rDate, onto: &item, now: now)
                changedFields.append("time -> \(item.formattedTargetDate(relativeTo: now))")
                changeSource = "Apple Reminders"
            } else if let cDate = snapshot.calendarTargetDate,
                      abs(cDate.timeIntervalSince(item.targetDate)) > 2 {
                applyExternalTargetDate(cDate, onto: &item, now: now)
                changedFields.append("time -> \(item.formattedTargetDate(relativeTo: now))")
                changeSource = "Apple Calendar"
            }
        }

        guard !changedFields.isEmpty else { return }

        reminders[idx] = item
        appendLog(
            kind: .externalSyncUpdated,
            reminderID: item.id,
            title: item.displayTitle,
            details: "Updated from \(changeSource): \(changedFields.joined(separator: ", "))"
        )
        persistState()
        onRemindersChanged?()

        if let syncProvider {
            Task { @MainActor in
                await syncProvider.syncUpdated(item)
            }
        }
    }

    private func applyExternalTargetDate(_ newDate: Date, onto item: inout ReminderItem, now: Date) {
        guard item.status != .paused else { return }
        item.targetDate = newDate
        item.helpStartChosenAt = nil
        if newDate > now {
            let secs = max(10, min(Self.maxDurationSeconds, Int(newDate.timeIntervalSince(now).rounded())))
            item.durationSeconds = secs
            if item.status == .triggered {
                item.status = .active
            }
            if secs > settings.preAlertSeconds {
                item.preAlertSent = false
            }
        }
    }

    @discardableResult
    public func rerunHistoryEntry(_ entry: HistoryEntry) -> ReminderItem {
        createReminder(
            title: entry.title,
            durationSeconds: entry.plannedDurationSeconds,
            accent: entry.accent
        )
    }

    public func deleteHistoryEntry(id: UUID) {
        history.removeAll { $0.id == id }
        persistState()
    }

    public func clearHistory() {
        history.removeAll()
        persistState()
    }

    public func clearActivityLog() {
        activityLog.removeAll()
        persistState()
    }

    public func recordWatchdogEvent(_ details: String, title: String = "Accountability Watchdog") {
        appendLog(kind: .watchdogEvent, reminderID: nil, title: title, details: details)
        persistState()
    }

    public func touchLastSeen() {
        guard !reminders.isEmpty else { return }
        persistState()
    }

    /// Activity-log text. With `includeTitles: false` only the reminder title is replaced; details never contain titles (Phase 5, B).
    public func exportActivityLogText(includeTitles: Bool = true) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var lines: [String] = ["SpacedOut Activity Log (\(activityLog.count) events)", ""]
        for entry in activityLog {
            let title = includeTitles ? entry.reminderTitle : "[title omitted]"
            let details = ActivityLogRedaction.details(entry.details, includeTitles: includeTitles)
            lines.append("[\(formatter.string(from: entry.timestamp))] [\(entry.kind.label)] \(title) — \(details)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Removes history and activity-log entries older than the user's retention period (Phase 5, D).
    /// Open reminders are never touched. Returns how many entries were removed.
    @discardableResult
    public func applyRetention() -> Int {
        let result = DataRetention.apply(
            history: history,
            activityLog: activityLog,
            period: settings.dataRetention,
            now: clock.now
        )
        let removed = result.removedHistoryCount + result.removedActivityCount
        guard removed > 0 else { return 0 }
        history = result.history
        activityLog = result.activityLog
        persistState()
        return removed
    }

    /// Read-only adaptive insights over retained history (Phase 7). Nothing is written.
    public func adaptiveInsights(window: InsightWindow = .last30Days, calendar: Calendar = .current) -> AdaptiveInsightsReport {
        AdaptiveInsights.report(
            history: history,
            now: clock.now,
            window: window,
            retention: settings.dataRetention,
            defaultDurationMinutes: settings.defaultDurationMinutes,
            calendar: calendar
        )
    }

    public func dailyStats(for date: Date? = nil, calendar: Calendar = .current) -> DailyFocusStats {
        let ref = date ?? clock.now
        let todaysEntries = history.filter { calendar.isDate($0.finishedAt, inSameDayAs: ref) }
        let completed = todaysEntries.filter { $0.outcome == .completed }
        let dismissed = todaysEntries.filter { $0.outcome == .dismissed }
        let skipped = todaysEntries.filter { $0.outcome == .skipped }
        // Whole seconds are summed before dividing, so short reminders are not inflated to a full minute each (Phase 5, C).
        let totalSeconds = completed.reduce(0) { $0 + $1.actualElapsedSeconds }
        let noSnooze = completed.filter { $0.snoozeCount == 0 }.count

        return DailyFocusStats(
            completedCount: completed.count,
            dismissedCount: dismissed.count,
            totalElapsedMinutes: totalSeconds / 60,
            noSnoozeCount: noSnooze,
            skippedCount: skipped.count
        )
    }

    public func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        settings.widgetOpacity = min(1.0, max(0.15, settings.widgetOpacity))
        settings.preAlertSeconds = max(10, min(120, settings.preAlertSeconds))
        settings.defaultDurationMinutes = max(1, min(999, settings.defaultDurationMinutes))
        if settings.quickPresetsMinutes.isEmpty {
            settings.quickPresetsMinutes = [5, 10, 15, 25]
        } else {
            var seen = Set<Int>()
            settings.quickPresetsMinutes = settings.quickPresetsMinutes
                .map { max(1, min(999, $0)) }
                .filter { seen.insert($0).inserted }
        }
        applyRetention()
        persistState()
        onSettingsChanged?(settings)
        onRemindersChanged?()
    }

    public func setExternalSyncIDs(_ ids: SyncIdentifiers, for id: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        if let remID = ids.reminderID {
            reminders[idx].externalReminderID = remID
        }
        if let calID = ids.calendarEventID {
            reminders[idx].externalCalendarEventID = calID
        }
        persistState()
    }

    public func resetAllData() {
        persistenceLoadFailed = false
        reminders.removeAll()
        history.removeAll()
        activityLog.removeAll()
        pendingSyncDeletions.removeAll()
        settings = AppSettings()
        store.removeRecoveryBackups()
        persistState()
        onSettingsChanged?(settings)
        onRemindersChanged?()
    }

    private func appendLog(kind: ActivityEventKind, reminderID: UUID?, title: String, details: String) {
        let entry = ActivityLogEntry(
            timestamp: clock.now,
            kind: kind,
            reminderID: reminderID,
            reminderTitle: title,
            details: details
        )
        activityLog.insert(entry, at: 0)
        if activityLog.count > Self.maxActivityLogEntries {
            activityLog.removeLast(activityLog.count - Self.maxActivityLogEntries)
        }
    }

    private func queueSyncDeletion(for item: ReminderItem) {
        queueSyncDeletion(
            reminderID: item.externalReminderID,
            calendarEventID: item.externalCalendarEventID
        )
    }

    private func queueSyncDeletion(reminderID: String?, calendarEventID: String?) {
        guard isAnyAppleSyncEnabled,
              reminderID != nil || calendarEventID != nil else {
            return
        }
        let deletion = PendingSyncDeletion(
            reminderID: reminderID,
            calendarEventID: calendarEventID
        )
        guard !pendingSyncDeletions.contains(where: {
            $0.reminderID == deletion.reminderID && $0.calendarEventID == deletion.calendarEventID
        }) else {
            return
        }
        pendingSyncDeletions.append(deletion)
    }

    private func schedulePendingSyncDeletionRetry() {
        guard isAnyAppleSyncEnabled, !pendingSyncDeletions.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.retryPendingSyncDeletions()
        }
    }

    private func loadInitialState() {
        do {
            let loaded = try store.load()
            let now = clock.now
            var recovered = loaded.reminders.filter {
                $0.status == .active || $0.status == .paused || $0.status == .triggered
            }
            self.history = loaded.history.sorted { $0.finishedAt > $1.finishedAt }
            self.activityLog = loaded.activityLog.sorted { $0.timestamp > $1.timestamp }
            self.pendingSyncDeletions = loaded.pendingSyncDeletions
            var loadedSettings = loaded.settings
            self.lastSeenAt = loaded.lastSeenAt

            // upgrade v1 state so default Apple sync, watchdog, and glass opacity update cleanly
            var needsPersist = loaded.schemaVersion < PersistedState.currentSchemaVersion
            if loaded.schemaVersion < 2 {
                if abs(loadedSettings.widgetOpacity - 0.94) < 0.001 {
                    loadedSettings.widgetOpacity = 0.78
                }
                needsPersist = true
            }
            self.settings = loadedSettings

            // Apply the saved retention period at launch. The default keeps everything, so this removes nothing unless the user chose a limit.
            let retained = DataRetention.apply(
                history: self.history,
                activityLog: self.activityLog,
                period: loadedSettings.dataRetention,
                now: now
            )
            if retained.removedHistoryCount + retained.removedActivityCount > 0 {
                self.history = retained.history
                self.activityLog = retained.activityLog
                needsPersist = true
            }

            for idx in recovered.indices {
                if recovered[idx].status == .active,
                   recovered[idx].helpStartChosenAt == nil,
                   recovered[idx].targetDate <= now {
                    recovered[idx].status = .triggered
                    recovered[idx].dueAt = recovered[idx].dueAt ?? recovered[idx].targetDate
                    appendLog(
                        kind: .recoveredAfterRestart,
                        reminderID: recovered[idx].id,
                        title: recovered[idx].displayTitle,
                        details: "Expired at \(recovered[idx].formattedTargetDate(relativeTo: now)) while app was closed — re-armed alert on launch"
                    )
                    needsPersist = true
                } else if recovered[idx].status == .triggered {
                    if recovered[idx].dueAt == nil {
                        recovered[idx].dueAt = recovered[idx].targetDate
                        needsPersist = true
                    }
                    appendLog(
                        kind: .recoveredAfterRestart,
                        reminderID: recovered[idx].id,
                        title: recovered[idx].displayTitle,
                        details: "Unresolved overdue alert restored after restart"
                    )
                    needsPersist = true
                } else if let prevSeen = loaded.lastSeenAt, now.timeIntervalSince(prevSeen) > 15 {
                    let gap = Int(now.timeIntervalSince(prevSeen).rounded())
                    appendLog(
                        kind: .recoveredAfterRestart,
                        reminderID: recovered[idx].id,
                        title: recovered[idx].displayTitle,
                        details: "Restored \(recovered[idx].status.rawValue) timer after restart (offline \(ReminderItem.formatDuration(gap)))"
                    )
                    needsPersist = true
                }
            }

            self.reminders = recovered
            self.lastPersistenceError = nil
            if needsPersist || !recovered.isEmpty {
                persistState()
            }
        } catch {
            persistenceLoadFailed = true
            self.reminders = []
            self.history = []
            self.activityLog = []
            self.settings = AppSettings()
            self.lastPersistenceError = error.localizedDescription
        }
    }

    private func persistState() {
        guard !persistenceLoadFailed else { return }
        let now = clock.now
        lastSeenAt = now
        let snapshot = PersistedState(
            schemaVersion: PersistedState.currentSchemaVersion,
            reminders: reminders,
            history: history,
            activityLog: activityLog,
            pendingSyncDeletions: pendingSyncDeletions,
            settings: settings,
            lastSeenAt: now
        )
        do {
            try store.save(snapshot)
            self.lastPersistenceError = nil
        } catch {
            self.lastPersistenceError = error.localizedDescription
        }
    }
}
