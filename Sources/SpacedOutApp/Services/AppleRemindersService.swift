import AppKit
import EventKit
import Foundation
import Observation
import SpacedOutCore

enum RemindersAuthState: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case writeOnly
    case unavailableUnbundled

    var label: String {
        switch self {
        case .notDetermined: return "Not Requested"
        case .authorized: return "Connected"
        case .denied: return "Denied in System Settings"
        case .restricted: return "Restricted"
        case .writeOnly: return "Write-Only (Full Access Needed)"
        case .unavailableUnbundled: return "Requires .app Bundle"
        }
    }
}

@MainActor
@Observable
final class AppleRemindersService: AppleSyncProviding {
    private let eventStore = EKEventStore()

    var authState: RemindersAuthState = .notDetermined
    var calendarAuthState: RemindersAuthState = .notDetermined
    var availableLists: [String] = []
    var availableCalendars: [String] = []
    var lastSyncError: String?

    var onExternalStoreChanged: (@MainActor () -> Void)?

    private var remindersSyncEnabled: Bool = true
    private var calendarSyncEnabled: Bool = true
    private var targetListName: String = "SpacedOut"
    private var targetCalendarName: String = "SpacedOut"

    private var storeObserver: NSObjectProtocol?
    private var debounceTask: Task<Void, Never>?
    private var suppressExternalNotificationUntil: Date = .distantPast

    private var canUseRemindersSafely: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
            && Bundle.main.object(forInfoDictionaryKey: "NSRemindersFullAccessUsageDescription") != nil
    }

    private var canUseCalendarSafely: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
            && Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
    }

    init() {
        refreshStatus()
        installStoreObserver()
    }

    func configure(
        remindersEnabled: Bool,
        remindersListName: String,
        calendarEnabled: Bool,
        calendarName: String
    ) {
        self.remindersSyncEnabled = remindersEnabled
        self.calendarSyncEnabled = calendarEnabled
        let trimmedList = remindersListName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetListName = trimmedList.isEmpty ? "SpacedOut" : trimmedList
        let trimmedCal = calendarName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetCalendarName = trimmedCal.isEmpty ? "SpacedOut" : trimmedCal
    }

    func refreshStatus() {
        if canUseRemindersSafely {
            authState = mapStatus(EKEventStore.authorizationStatus(for: .reminder))
            if authState == .authorized { reloadLists() } else { availableLists = [] }
        } else {
            authState = .unavailableUnbundled
            availableLists = []
        }

        if canUseCalendarSafely {
            calendarAuthState = mapStatus(EKEventStore.authorizationStatus(for: .event))
            if calendarAuthState == .authorized { reloadCalendars() } else { availableCalendars = [] }
        } else {
            calendarAuthState = .unavailableUnbundled
            availableCalendars = []
        }
    }

    @discardableResult
    func requestAccess() async -> Bool {
        guard canUseRemindersSafely else {
            authState = .unavailableUnbundled
            return false
        }
        do {
            let granted = try await eventStore.requestFullAccessToReminders()
            refreshStatus()
            lastSyncError = nil
            return granted
        } catch {
            lastSyncError = error.localizedDescription
            refreshStatus()
            return false
        }
    }

    @discardableResult
    func requestCalendarAccess() async -> Bool {
        guard canUseCalendarSafely else {
            calendarAuthState = .unavailableUnbundled
            return false
        }
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            refreshStatus()
            lastSyncError = nil
            return granted
        } catch {
            lastSyncError = error.localizedDescription
            refreshStatus()
            return false
        }
    }

    func requestDefaultAccessIfNeeded(reminders: Bool, calendar: Bool) async {
        refreshStatus()
        if reminders && authState == .notDetermined {
            _ = await requestAccess()
        }
        if calendar && calendarAuthState == .notDetermined {
            _ = await requestCalendarAccess()
        }
    }

    func openSystemRemindersPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSystemCalendarPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func reloadLists() {
        guard authState == .authorized else {
            availableLists = []
            return
        }
        availableLists = eventStore.calendars(for: .reminder)
            .map(\.title)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func reloadCalendars() {
        guard calendarAuthState == .authorized else {
            availableCalendars = []
            return
        }
        availableCalendars = eventStore.calendars(for: .event)
            .filter(\.allowsContentModifications)
            .map(\.title)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func syncCreated(_ reminder: ReminderItem) async -> SyncIdentifiers {
        lastSyncError = nil
        var ids = SyncIdentifiers(
            reminderID: reminder.externalReminderID,
            calendarEventID: reminder.externalCalendarEventID
        )

        if remindersSyncEnabled, ids.reminderID == nil, await ensureRemindersAuthorized() {
            if let calendar = resolveTargetReminderList() {
                let ekReminder = EKReminder(eventStore: eventStore)
                ekReminder.title = reminder.displayTitle
                ekReminder.notes = "Created with SpacedOut [\(reminder.id.uuidString)]"
                ekReminder.calendar = calendar
                if reminder.status != .paused {
                    ekReminder.dueDateComponents = Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second],
                        from: reminder.targetDate
                    )
                    if reminder.status != .triggered {
                        ekReminder.addAlarm(EKAlarm(absoluteDate: reminder.targetDate))
                    }
                }

                markLocalWrite()
                do {
                    try eventStore.save(ekReminder, commit: true)
                    ids.reminderID = ekReminder.calendarItemIdentifier
                } catch {
                    lastSyncError = error.localizedDescription
                }
            }
        }

        if calendarSyncEnabled, ids.calendarEventID == nil, await ensureCalendarAuthorized() {
            if let cal = resolveTargetEventCalendar() {
                let ekEvent = EKEvent(eventStore: eventStore)
                ekEvent.title = reminder.status == .paused ? "[Paused] \(reminder.displayTitle)" : reminder.displayTitle
                ekEvent.notes = "Created with SpacedOut [\(reminder.id.uuidString)]"
                ekEvent.calendar = cal
                ekEvent.startDate = reminder.targetDate
                ekEvent.endDate = reminder.targetDate.addingTimeInterval(15 * 60)
                if reminder.status != .paused && reminder.status != .triggered {
                    ekEvent.addAlarm(EKAlarm(relativeOffset: 0))
                }

                markLocalWrite()
                do {
                    try eventStore.save(ekEvent, span: .thisEvent, commit: true)
                    ids.calendarEventID = ekEvent.calendarItemIdentifier
                } catch {
                    lastSyncError = error.localizedDescription
                }
            }
        }

        return ids
    }

    func syncUpdated(_ reminder: ReminderItem) async {
        lastSyncError = nil
        if remindersSyncEnabled, let remID = reminder.externalReminderID,
           await ensureRemindersAuthorized(),
           let ekReminder = eventStore.calendarItem(withIdentifier: remID) as? EKReminder {
            ekReminder.title = reminder.displayTitle
            let existingTarget = ekReminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
            let scheduleChanged: Bool
            if reminder.status == .paused {
                scheduleChanged = ekReminder.dueDateComponents != nil
            } else {
                scheduleChanged = existingTarget.map { abs($0.timeIntervalSince(reminder.targetDate)) > 2 } ?? true
            }
            if scheduleChanged {
                ekReminder.alarms?.forEach { ekReminder.removeAlarm($0) }
                if reminder.status == .paused {
                    ekReminder.dueDateComponents = nil
                } else {
                    ekReminder.dueDateComponents = Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second],
                        from: reminder.targetDate
                    )
                    ekReminder.addAlarm(EKAlarm(absoluteDate: reminder.targetDate))
                }
            }
            markLocalWrite()
            do {
                try eventStore.save(ekReminder, commit: true)
            } catch {
                lastSyncError = error.localizedDescription
            }
        }

        if calendarSyncEnabled, let calID = reminder.externalCalendarEventID,
           await ensureCalendarAuthorized(),
           let ekEvent = lookupEvent(identifier: calID) {
            let wasPaused = ekEvent.title?.hasPrefix("[Paused] ") == true
            let isPaused = reminder.status == .paused
            let scheduleChanged = abs(ekEvent.startDate.timeIntervalSince(reminder.targetDate)) > 2
                || wasPaused != isPaused
            ekEvent.title = reminder.status == .paused
                ? "[Paused] \(reminder.displayTitle)"
                : reminder.displayTitle
            if scheduleChanged {
                let eventDuration = max(0, ekEvent.endDate.timeIntervalSince(ekEvent.startDate))
                ekEvent.startDate = reminder.targetDate
                ekEvent.endDate = reminder.targetDate.addingTimeInterval(eventDuration > 0 ? eventDuration : 15 * 60)
                ekEvent.alarms?.forEach { ekEvent.removeAlarm($0) }
                if !isPaused {
                    ekEvent.addAlarm(EKAlarm(relativeOffset: 0))
                }
            }
            markLocalWrite()
            do {
                try eventStore.save(ekEvent, span: .thisEvent, commit: true)
            } catch {
                lastSyncError = error.localizedDescription
            }
        }
    }

    func syncCompleted(_ reminder: ReminderItem) async {
        lastSyncError = nil
        if remindersSyncEnabled, let remID = reminder.externalReminderID,
           await ensureRemindersAuthorized(),
           let ekReminder = eventStore.calendarItem(withIdentifier: remID) as? EKReminder {
            ekReminder.isCompleted = true
            ekReminder.completionDate = Date()
            markLocalWrite()
            do {
                try eventStore.save(ekReminder, commit: true)
            } catch {
                lastSyncError = error.localizedDescription
            }
        }

        if calendarSyncEnabled, let calID = reminder.externalCalendarEventID,
           await ensureCalendarAuthorized(),
           let ekEvent = lookupEvent(identifier: calID) {
            ekEvent.alarms?.forEach { ekEvent.removeAlarm($0) }
            markLocalWrite()
            do {
                try eventStore.save(ekEvent, span: .thisEvent, commit: true)
            } catch {
                lastSyncError = error.localizedDescription
            }
        }
    }

    func syncDeleted(reminderID: String?, calendarEventID: String?) async -> String? {
        var errors: [String] = []
        if remindersSyncEnabled, let remID = reminderID {
            if await ensureRemindersAuthorized() {
                if let ekReminder = eventStore.calendarItem(withIdentifier: remID) as? EKReminder {
                    markLocalWrite()
                    do {
                        try eventStore.remove(ekReminder, commit: true)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
            } else {
                errors.append("Apple Reminders access is unavailable (\(authState.label)).")
            }
        }

        if calendarSyncEnabled, let calID = calendarEventID {
            if await ensureCalendarAuthorized() {
                if let ekEvent = lookupEvent(identifier: calID) {
                    markLocalWrite()
                    do {
                        try eventStore.remove(ekEvent, span: .thisEvent, commit: true)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
            } else {
                errors.append("Apple Calendar access is unavailable (\(calendarAuthState.label)).")
            }
        }
        lastSyncError = errors.isEmpty ? nil : errors.joined(separator: "; ")
        return lastSyncError
    }

    func fetchExternalSnapshot(for reminder: ReminderItem) async -> ExternalSyncSnapshot? {
        refreshStatus()
        var snapshot = ExternalSyncSnapshot()
        var checkedAnything = false

        if remindersSyncEnabled, authState == .authorized, let remID = reminder.externalReminderID {
            checkedAnything = true
            if let ekReminder = eventStore.calendarItem(withIdentifier: remID) as? EKReminder {
                snapshot.reminderExists = true
                snapshot.reminderCompleted = ekReminder.isCompleted
                snapshot.reminderTitle = ekReminder.title
                if let dueComps = ekReminder.dueDateComponents {
                    snapshot.reminderTargetDate = Calendar.current.date(from: dueComps)
                }
            } else {
                snapshot.reminderExists = false
            }
        }

        if calendarSyncEnabled, calendarAuthState == .authorized, let calID = reminder.externalCalendarEventID {
            checkedAnything = true
            if let ekEvent = lookupEvent(identifier: calID) {
                snapshot.calendarEventExists = true
                let rawTitle = ekEvent.title ?? ""
                snapshot.calendarTitle = rawTitle.hasPrefix("[Paused] ")
                    ? String(rawTitle.dropFirst("[Paused] ".count))
                    : rawTitle
                snapshot.calendarTargetDate = ekEvent.startDate
            } else {
                snapshot.calendarEventExists = false
            }
        }

        return checkedAnything ? snapshot : nil
    }

    private func lookupEvent(identifier: String) -> EKEvent? {
        if let byItemID = eventStore.calendarItem(withIdentifier: identifier) as? EKEvent {
            return byItemID
        }
        return eventStore.event(withIdentifier: identifier)
    }

    private func mapStatus(_ status: EKAuthorizationStatus) -> RemindersAuthState {
        switch status {
        case .notDetermined: return .notDetermined
        case .fullAccess: return .authorized
        case .writeOnly: return .writeOnly
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .notDetermined
        }
    }

    private func ensureRemindersAuthorized() async -> Bool {
        refreshStatus()
        if authState == .authorized { return true }
        if authState == .notDetermined { return await requestAccess() }
        return false
    }

    private func ensureCalendarAuthorized() async -> Bool {
        refreshStatus()
        if calendarAuthState == .authorized { return true }
        if calendarAuthState == .notDetermined { return await requestCalendarAccess() }
        return false
    }

    private func resolveTargetReminderList() -> EKCalendar? {
        let lists = eventStore.calendars(for: .reminder)
        let namedLists = lists.filter {
            $0.title.caseInsensitiveCompare(targetListName) == .orderedSame
        }
        let writableLists = namedLists.filter(\.allowsContentModifications)
        if writableLists.count == 1, let existing = writableLists.first {
            return existing
        }
        if writableLists.count > 1 {
            lastSyncError = "More than one writable Reminders list is named \"\(targetListName)\". Rename the duplicates in Apple Reminders so the destination is unambiguous."
            return nil
        }
        if !namedLists.isEmpty {
            lastSyncError = "The Reminders list named \"\(targetListName)\" is not writable. Choose or create a writable list."
            return nil
        }
        let source = eventStore.defaultCalendarForNewReminders()?.source
            ?? resolveFallbackSource(for: "Apple Reminders")
        if let source {
            let created = EKCalendar(for: .reminder, eventStore: eventStore)
            created.title = targetListName
            created.source = source
            do {
                try eventStore.saveCalendar(created, commit: true)
                reloadLists()
                return created
            } catch {
                lastSyncError = error.localizedDescription
                return nil
            }
        }
        if lastSyncError == nil {
            lastSyncError = "Could not find or create a writable Reminders list named \"\(targetListName)\"."
        }
        return nil
    }

    private func resolveTargetEventCalendar() -> EKCalendar? {
        let namedCalendars = eventStore.calendars(for: .event).filter {
            $0.title.caseInsensitiveCompare(targetCalendarName) == .orderedSame
        }
        let writableCalendars = namedCalendars.filter(\.allowsContentModifications)
        if writableCalendars.count == 1, let existing = writableCalendars.first {
            return existing
        }
        if writableCalendars.count > 1 {
            lastSyncError = "More than one writable calendar is named \"\(targetCalendarName)\". Rename the duplicates in Apple Calendar so the destination is unambiguous."
            return nil
        }
        if !namedCalendars.isEmpty {
            lastSyncError = "The calendar named \"\(targetCalendarName)\" is not writable. Choose or create a writable calendar."
            return nil
        }
        let source = eventStore.defaultCalendarForNewEvents?.source
            ?? resolveFallbackSource(for: "Apple Calendar")
        if let source {
            let created = EKCalendar(for: .event, eventStore: eventStore)
            created.title = targetCalendarName
            created.source = source
            do {
                try eventStore.saveCalendar(created, commit: true)
                reloadCalendars()
                return created
            } catch {
                lastSyncError = error.localizedDescription
                return nil
            }
        }
        if lastSyncError == nil {
            lastSyncError = "Could not find or create a writable calendar named \"\(targetCalendarName)\"."
        }
        return nil
    }

    private func resolveFallbackSource(for destination: String) -> EKSource? {
        let sources = eventStore.sources.filter {
            $0.sourceType == .calDAV || $0.sourceType == .local
        }
        guard sources.count == 1, let source = sources.first else {
            if sources.isEmpty {
                lastSyncError = "No writable account is available for \(destination). Choose an account in Apple Reminders or Apple Calendar."
            } else {
                lastSyncError = "Multiple Apple accounts can receive \(destination) items, and no default is selected. Set a default account or create the destination list/calendar first."
            }
            return nil
        }
        return source
    }

    private func markLocalWrite() {
        suppressExternalNotificationUntil = Date().addingTimeInterval(1.5)
    }

    private func installStoreObserver() {
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleExternalReconciliation()
            }
        }
    }

    private func scheduleExternalReconciliation() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let delay = max(0.65, self.suppressExternalNotificationUntil.timeIntervalSinceNow + 0.05)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.onExternalStoreChanged?()
        }
    }
}
