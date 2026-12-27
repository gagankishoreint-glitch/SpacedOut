import Foundation

public enum ReminderStatus: String, Codable, Sendable, CaseIterable {
    case active
    case paused
    case triggered
    case completed
    case dismissed
}

public enum ReminderStartState: String, Equatable, Sendable {
    case notStarted
    case quietCountdown
    case inProgress
}

public enum AccentPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case mint
    case sky
    case amber
    case coral
    case slate

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .mint: return "Mint"
        case .sky: return "Sky"
        case .amber: return "Amber"
        case .coral: return "Coral"
        case .slate: return "Slate"
        }
    }
}

public struct ReminderItem: Identifiable, Codable, Equatable, Sendable {
    static let helpStartDurationSeconds: TimeInterval = 120

    public let id: UUID
    public var title: String
    public var durationSeconds: Int
    public let createdAt: Date
    public var startedAt: Date
    public var targetDate: Date
    public var pausedRemainingSeconds: TimeInterval?
    public var status: ReminderStatus
    public var snoozeCount: Int
    public var totalSnoozedSeconds: Int
    public var completedAt: Date?
    public var externalReminderID: String?
    public var externalCalendarEventID: String?
    public var accent: AccentPreset
    public var preAlertSent: Bool
    public var firstStep: String?
    public var privateReason: String?
    public var helpStartChosenAt: Date?
    public var dueAt: Date?
    /// Time the first native notification request was submitted; it does not prove OS display.
    public var alertShownAt: Date?
    public var firstActionAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        durationSeconds: Int,
        createdAt: Date,
        startedAt: Date? = nil,
        targetDate: Date,
        pausedRemainingSeconds: TimeInterval? = nil,
        status: ReminderStatus = .active,
        snoozeCount: Int = 0,
        totalSnoozedSeconds: Int = 0,
        completedAt: Date? = nil,
        externalReminderID: String? = nil,
        externalCalendarEventID: String? = nil,
        accent: AccentPreset = .mint,
        preAlertSent: Bool = false,
        firstStep: String? = nil,
        privateReason: String? = nil,
        helpStartChosenAt: Date? = nil,
        dueAt: Date? = nil,
        alertShownAt: Date? = nil,
        firstActionAt: Date? = nil
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.durationSeconds = max(1, durationSeconds)
        self.createdAt = createdAt
        self.startedAt = startedAt ?? createdAt
        self.targetDate = targetDate
        self.pausedRemainingSeconds = pausedRemainingSeconds
        self.status = status
        self.snoozeCount = snoozeCount
        self.totalSnoozedSeconds = totalSnoozedSeconds
        self.completedAt = completedAt
        self.externalReminderID = externalReminderID
        self.externalCalendarEventID = externalCalendarEventID
        self.accent = accent
        self.preAlertSent = preAlertSent
        self.firstStep = Self.cleanedOptional(firstStep)
        self.privateReason = Self.cleanedOptional(privateReason)
        self.helpStartChosenAt = helpStartChosenAt
        self.dueAt = dueAt
        self.alertShownAt = alertShownAt
        self.firstActionAt = firstActionAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let createdAt = try c.decode(Date.self, forKey: .createdAt)
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
            durationSeconds: try c.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? 900,
            createdAt: createdAt,
            startedAt: try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? createdAt,
            targetDate: try c.decode(Date.self, forKey: .targetDate),
            pausedRemainingSeconds: try c.decodeIfPresent(TimeInterval.self, forKey: .pausedRemainingSeconds),
            status: try c.decodeIfPresent(ReminderStatus.self, forKey: .status) ?? .active,
            snoozeCount: try c.decodeIfPresent(Int.self, forKey: .snoozeCount) ?? 0,
            totalSnoozedSeconds: try c.decodeIfPresent(Int.self, forKey: .totalSnoozedSeconds) ?? 0,
            completedAt: try c.decodeIfPresent(Date.self, forKey: .completedAt),
            externalReminderID: try c.decodeIfPresent(String.self, forKey: .externalReminderID),
            externalCalendarEventID: try c.decodeIfPresent(String.self, forKey: .externalCalendarEventID),
            accent: try c.decodeIfPresent(AccentPreset.self, forKey: .accent) ?? .mint,
            preAlertSent: try c.decodeIfPresent(Bool.self, forKey: .preAlertSent) ?? false,
            firstStep: try c.decodeIfPresent(String.self, forKey: .firstStep),
            privateReason: try c.decodeIfPresent(String.self, forKey: .privateReason),
            helpStartChosenAt: try c.decodeIfPresent(Date.self, forKey: .helpStartChosenAt),
            dueAt: try c.decodeIfPresent(Date.self, forKey: .dueAt),
            alertShownAt: try c.decodeIfPresent(Date.self, forKey: .alertShownAt),
            firstActionAt: try c.decodeIfPresent(Date.self, forKey: .firstActionAt)
        )
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Quick Reminder" : trimmed
    }

    private static func cleanedOptional(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var isSyncedExternally: Bool {
        externalReminderID != nil || externalCalendarEventID != nil
    }

    public var hasFirstStep: Bool {
        firstStep != nil
    }

    public func startState(at now: Date) -> ReminderStartState {
        guard let helpStartChosenAt else { return .notStarted }
        if status == .paused {
            return (pausedRemainingSeconds ?? 0) > 0 ? .quietCountdown : .inProgress
        }
        return now.timeIntervalSince(helpStartChosenAt) < Self.helpStartDurationSeconds ? .quietCountdown : .inProgress
    }

    public func helpStartRemainingSeconds(at now: Date) -> TimeInterval? {
        guard let helpStartChosenAt else { return nil }
        if status == .paused {
            return max(0, pausedRemainingSeconds ?? 0)
        }
        return max(0, helpStartChosenAt.addingTimeInterval(Self.helpStartDurationSeconds).timeIntervalSince(now))
    }

    public func formattedTargetDate(relativeTo now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> String {
        let timeFmt = DateFormatter()
        timeFmt.calendar = calendar
        timeFmt.locale = locale
        timeFmt.dateStyle = .none
        timeFmt.timeStyle = .short
        let timePart = timeFmt.string(from: targetDate)

        if calendar.isDate(targetDate, inSameDayAs: now) {
            return timePart
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(targetDate, inSameDayAs: tomorrow) {
            return "Tomorrow, \(timePart)"
        }
        let dateFmt = DateFormatter()
        dateFmt.calendar = calendar
        dateFmt.locale = locale
        dateFmt.setLocalizedDateFormatFromTemplate("MMM d")
        return "\(dateFmt.string(from: targetDate)), \(timePart)"
    }

    public func remainingSeconds(at now: Date) -> TimeInterval {
        switch status {
        case .paused:
            return max(0, pausedRemainingSeconds ?? 0)
        case .active:
            if let helpStartRemaining = helpStartRemainingSeconds(at: now) {
                return helpStartRemaining
            }
            return max(0, targetDate.timeIntervalSince(now))
        case .triggered:
            return targetDate.timeIntervalSince(now)
        case .completed, .dismissed:
            return 0
        }
    }

    public func progressFraction(at now: Date) -> Double {
        let total = max(1.0, Double(durationSeconds))
        switch status {
        case .paused:
            let rem = max(0, pausedRemainingSeconds ?? total)
            let progressDuration = helpStartChosenAt == nil ? total : Self.helpStartDurationSeconds
            return min(1.0, max(0.0, 1.0 - rem / progressDuration))
        case .active:
            if let helpStartRemaining = helpStartRemainingSeconds(at: now) {
                return min(1.0, max(0.0, 1.0 - helpStartRemaining / Self.helpStartDurationSeconds))
            }
            let rem = max(0, targetDate.timeIntervalSince(now))
            return min(1.0, max(0.0, 1.0 - rem / total))
        case .triggered, .completed, .dismissed:
            return 1.0
        }
    }

    public func formattedRemaining(at now: Date) -> String {
        let raw = remainingSeconds(at: now)
        if status == .triggered && raw < 0 {
            return "+" + Self.formatDuration(Int(abs(raw).rounded(.down)))
        }
        let roundedUp = Int(ceil(max(0, raw)))
        return Self.formatDuration(roundedUp)
    }

    public static func formatDuration(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        if clamped >= 86400 {
            let days = clamped / 86400
            let hours = (clamped % 86400) / 3600
            let mins = (clamped % 3600) / 60
            return hours > 0 ? "\(days)d \(hours)h" : (mins > 0 ? "\(days)d \(mins)m" : "\(days)d")
        }
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

public enum HistoryOutcome: String, Codable, Sendable, CaseIterable {
    case completed
    case dismissed
    case skipped

    /// The single user-facing label for an outcome. Used by History, exports, and tests (Phase 8, E).
    public var label: String {
        switch self {
        case .completed: return "Completed"
        case .skipped: return "Skipped"
        case .dismissed: return "Dismissed"
        }
    }
}

public struct HistoryEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var plannedDurationSeconds: Int
    public var actualElapsedSeconds: Int
    public let createdAt: Date
    public let finishedAt: Date
    public let outcome: HistoryOutcome
    public let snoozeCount: Int
    public let accent: AccentPreset
    public let dueAt: Date?
    /// Seconds from first notification request submission to the reminder's first recorded user action.
    public let timeToActionSeconds: Int?
    public let hadFirstStep: Bool?

    public init(
        id: UUID = UUID(),
        title: String,
        plannedDurationSeconds: Int,
        actualElapsedSeconds: Int,
        createdAt: Date,
        finishedAt: Date,
        outcome: HistoryOutcome,
        snoozeCount: Int,
        accent: AccentPreset = .mint,
        dueAt: Date? = nil,
        timeToActionSeconds: Int? = nil,
        hadFirstStep: Bool? = nil
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.plannedDurationSeconds = max(1, plannedDurationSeconds)
        self.actualElapsedSeconds = max(0, actualElapsedSeconds)
        self.createdAt = createdAt
        self.finishedAt = finishedAt
        self.outcome = outcome
        self.snoozeCount = max(0, snoozeCount)
        self.accent = accent
        self.dueAt = dueAt
        self.timeToActionSeconds = timeToActionSeconds.map { max(0, $0) }
        self.hadFirstStep = hadFirstStep
    }

    public var displayTitle: String {
        title.isEmpty ? "Quick Reminder" : title
    }

    /// Lenient decode (Phase 5, D). Missing optional fields get explicit defaults, so older and partly written records still load.
    /// `createdAt`, `finishedAt`, and `outcome` stay required: an unreadable outcome is never guessed as completed.
    /// Missing elapsed time is derived from the two timestamps.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let createdAt = try c.decode(Date.self, forKey: .createdAt)
        let finishedAt = try c.decode(Date.self, forKey: .finishedAt)
        let outcome = try c.decode(HistoryOutcome.self, forKey: .outcome)
        let derivedElapsed = max(0, Int(finishedAt.timeIntervalSince(createdAt).rounded()))
        let actual = try c.decodeIfPresent(Int.self, forKey: .actualElapsedSeconds) ?? derivedElapsed
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
            plannedDurationSeconds: try c.decodeIfPresent(Int.self, forKey: .plannedDurationSeconds) ?? max(1, actual),
            actualElapsedSeconds: actual,
            createdAt: createdAt,
            finishedAt: finishedAt,
            outcome: outcome,
            snoozeCount: try c.decodeIfPresent(Int.self, forKey: .snoozeCount) ?? 0,
            accent: (try? c.decodeIfPresent(AccentPreset.self, forKey: .accent)) ?? .mint,
            dueAt: try c.decodeIfPresent(Date.self, forKey: .dueAt),
            timeToActionSeconds: try c.decodeIfPresent(Int.self, forKey: .timeToActionSeconds),
            hadFirstStep: try c.decodeIfPresent(Bool.self, forKey: .hadFirstStep)
        )
    }
}

public struct DailyFocusStats: Equatable, Sendable {
    public let completedCount: Int
    public let dismissedCount: Int
    /// Clock minutes from creation to Complete, summed in whole seconds and rounded down. Not focus time (Phase 5, C).
    public let totalElapsedMinutes: Int
    public let noSnoozeCount: Int
    /// Reminders the user chose to Skip today. Skips are never counted as completed.
    public let skippedCount: Int

    public init(
        completedCount: Int,
        dismissedCount: Int,
        totalElapsedMinutes: Int,
        noSnoozeCount: Int,
        skippedCount: Int = 0
    ) {
        self.completedCount = completedCount
        self.dismissedCount = dismissedCount
        self.totalElapsedMinutes = totalElapsedMinutes
        self.noSnoozeCount = noSnoozeCount
        self.skippedCount = skippedCount
    }

    public var noSnoozePercentage: Int {
        guard completedCount > 0 else { return 0 }
        return Int((Double(noSnoozeCount) / Double(completedCount) * 100.0).rounded())
    }
}

public enum DisplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case widgetAndMenuBar
    case menuBarOnly
    case widgetOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .widgetAndMenuBar: return "Widget & Menu Bar"
        case .menuBarOnly: return "Menu Bar Only"
        case .widgetOnly: return "Floating Widget Only"
        }
    }

    public var subtitle: String {
        switch self {
        case .widgetAndMenuBar:
            return "Keep the frosted widget on screen plus a live countdown in the menu bar."
        case .menuBarOnly:
            return "Live cleanly in the menu bar; open the widget anytime via icon or shortcut."
        case .widgetOnly:
            return "Display only the floating desktop widget without a menu bar item."
        }
    }
}

public enum ThemeMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return "Match System"
        case .light: return "Frosted Light"
        case .dark: return "Midnight Glass"
        }
    }
}

public enum WidgetScale: String, Codable, Sendable, CaseIterable, Identifiable {
    case compact
    case regular
    case comfortable

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .compact: return "Compact"
        case .regular: return "Regular"
        case .comfortable: return "Comfortable"
        }
    }

    public var width: Double {
        switch self {
        case .compact: return 320
        case .regular: return 360
        case .comfortable: return 408
        }
    }
}

public enum NotificationStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case fullScreen
    case fullScreenWithPreAlert
    case bannerOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fullScreen: return "Native Banner + Widget (formerly Full-Screen)"
        case .fullScreenWithPreAlert: return "Pre-Alert + Native Banner + Widget"
        case .bannerOnly: return "Standard Native Banner + Widget"
        }
    }

    public var description: String {
        switch self {
        case .fullScreen:
            return "This legacy Full-Screen selection now uses native notification banners and the floating widget so other apps remain usable."
        case .fullScreenWithPreAlert:
            return "Shows a countdown nudge before a native notification banner. The floating widget remains actionable; other apps stay usable."
        case .bannerOnly:
            return "Uses standard native macOS notification banners and the floating widget. Alerts never block other apps."
        }
    }
}

public enum SoundPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case glassChime
    case warmMarimba
    case softBell
    case crystalPulse
    case silent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .glassChime: return "Glass Chime"
        case .warmMarimba: return "Warm Marimba"
        case .softBell: return "Soft Bell"
        case .crystalPulse: return "Crystal Pulse"
        case .silent: return "Silent"
        }
    }
}

public struct HotkeyModifiers: OptionSet, Codable, Equatable, Hashable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let command = HotkeyModifiers(rawValue: 1 << 0)
    public static let option  = HotkeyModifiers(rawValue: 1 << 1)
    public static let control = HotkeyModifiers(rawValue: 1 << 2)
    public static let shift   = HotkeyModifiers(rawValue: 1 << 3)
}

public struct HotkeyBinding: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: HotkeyModifiers
    public var keyLabel: String

    public init(keyCode: UInt32, modifiers: HotkeyModifiers, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    // option+space (Carbon kVK_Space = 49)
    public static let defaultToggleWidget = HotkeyBinding(
        keyCode: 49,
        modifiers: [.option],
        keyLabel: "Space"
    )

    public var displayString: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option)  { parts.append("⌥") }
        if modifiers.contains(.shift)   { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        parts.append(keyLabel)
        return parts.joined(separator: " ")
    }
}

public struct SavedPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum ActivityEventKind: String, Codable, Sendable, CaseIterable {
    case created
    case edited
    case adjusted
    case paused
    case resumed
    case snoozed
    case startChosen
    case triggered
    case completed
    case dismissed
    case skipped
    case deleted
    case recoveredAfterRestart
    case externalSyncUpdated
    case externalSyncDeleted
    case watchdogEvent

    public var label: String {
        switch self {
        case .created: return "Created"
        case .edited: return "Edited"
        case .adjusted: return "Adjusted"
        case .paused: return "Paused"
        case .resumed: return "Resumed"
        case .snoozed: return "Snoozed"
        case .startChosen: return "Start chosen"
        case .triggered: return "Due"
        case .completed: return "Completed"
        case .dismissed: return "Dismissed"
        case .skipped: return "Skipped"
        case .deleted: return "Removed"
        case .recoveredAfterRestart: return "Restart Recovery"
        case .externalSyncUpdated: return "Apple Sync"
        case .externalSyncDeleted: return "Apple Sync"
        case .watchdogEvent: return "Watchdog"
        }
    }

    public var category: ActivityLogCategory {
        switch self {
        case .created, .paused, .resumed, .triggered, .startChosen, .completed, .dismissed, .skipped, .deleted:
            return .timers
        case .edited, .adjusted, .snoozed:
            return .edits
        case .externalSyncUpdated, .externalSyncDeleted:
            return .sync
        case .recoveredAfterRestart, .watchdogEvent:
            return .system
        }
    }
}

public enum ActivityLogCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case all = "All"
    case timers = "Timers"
    case edits = "Edits"
    case sync = "Sync"
    case system = "Restarts"

    public var id: String { rawValue }
}

public struct ActivityLogEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let kind: ActivityEventKind
    public let reminderID: UUID?
    public let reminderTitle: String
    public let details: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        kind: ActivityEventKind,
        reminderID: UUID? = nil,
        reminderTitle: String,
        details: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.reminderID = reminderID
        let trimmed = reminderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        self.reminderTitle = trimmed.isEmpty ? "Quick Reminder" : trimmed
        self.details = details
    }

    /// Lenient decode (Phase 5, D). Missing id, title, or details get defaults; kind and timestamp stay required.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            timestamp: try c.decode(Date.self, forKey: .timestamp),
            kind: try c.decode(ActivityEventKind.self, forKey: .kind),
            reminderID: try c.decodeIfPresent(UUID.self, forKey: .reminderID),
            reminderTitle: try c.decodeIfPresent(String.self, forKey: .reminderTitle) ?? "",
            details: try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        )
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var displayMode: DisplayMode
    public var themeMode: ThemeMode
    public var widgetScale: WidgetScale
    public var widgetOpacity: Double
    public var alwaysOnTop: Bool
    public var showDockIcon: Bool
    public var notificationStyle: NotificationStyle
    public var preAlertSeconds: Int
    public var presentationSafeMode: Bool
    public var soundEnabled: Bool
    public var soundPreset: SoundPreset
    public var hapticsEnabled: Bool
    public var quickPresetsMinutes: [Int]
    public var defaultDurationMinutes: Int
    public var globalShortcut: HotkeyBinding
    public var appleRemindersSyncEnabled: Bool
    public var appleRemindersListName: String
    public var appleCalendarSyncEnabled: Bool
    public var appleCalendarName: String
    public var accountabilityWatchdogEnabled: Bool
    public var widgetOrigin: SavedPoint?
    public var launchAtLogin: Bool
    public var alertIntensity: AlertIntensity
    public var quietStartMode: QuietStartMode
    /// Retention for history and activity-log entries. `.keepForever` (default) removes nothing (Phase 5, D).
    public var dataRetention: DataRetentionPeriod

    /// Whether the countdown nudge runs before the due time. Derived from the legacy `notificationStyle`, so existing
    /// settings keep their behavior. `alertIntensity` and `quietStartMode` never change it.
    public var preAlertCountdownEnabled: Bool {
        notificationStyle == .fullScreenWithPreAlert
    }

    /// Turning the countdown on or off writes only the pre-alert meaning of `notificationStyle`.
    /// Setting it to its current value (for example, turning off a legacy `.fullScreen` value) changes nothing.
    public mutating func setPreAlertCountdownEnabled(_ enabled: Bool) {
        guard enabled != preAlertCountdownEnabled else { return }
        notificationStyle = enabled ? .fullScreenWithPreAlert : .bannerOnly
    }

    public init(
        displayMode: DisplayMode = .widgetAndMenuBar,
        themeMode: ThemeMode = .system,
        widgetScale: WidgetScale = .regular,
        widgetOpacity: Double = 0.78,
        alwaysOnTop: Bool = true,
        showDockIcon: Bool = false,
        notificationStyle: NotificationStyle = .fullScreenWithPreAlert,
        preAlertSeconds: Int = 30,
        presentationSafeMode: Bool = false,
        soundEnabled: Bool = true,
        soundPreset: SoundPreset = .glassChime,
        hapticsEnabled: Bool = true,
        quickPresetsMinutes: [Int] = [5, 10, 15, 25],
        defaultDurationMinutes: Int = 15,
        globalShortcut: HotkeyBinding = .defaultToggleWidget,
        appleRemindersSyncEnabled: Bool = true,
        appleRemindersListName: String = "SpacedOut",
        appleCalendarSyncEnabled: Bool = true,
        appleCalendarName: String = "SpacedOut",
        accountabilityWatchdogEnabled: Bool = true,
        widgetOrigin: SavedPoint? = nil,
        launchAtLogin: Bool = false,
        alertIntensity: AlertIntensity = .prominent,
        quietStartMode: QuietStartMode = .nonblocking,
        dataRetention: DataRetentionPeriod = .keepForever
    ) {
        self.displayMode = displayMode
        self.themeMode = themeMode
        self.widgetScale = widgetScale
        self.widgetOpacity = min(1.0, max(0.15, widgetOpacity))
        self.alwaysOnTop = alwaysOnTop
        self.showDockIcon = showDockIcon
        self.notificationStyle = notificationStyle
        self.preAlertSeconds = max(10, min(120, preAlertSeconds))
        self.presentationSafeMode = presentationSafeMode
        self.soundEnabled = soundEnabled
        self.soundPreset = soundPreset
        self.hapticsEnabled = hapticsEnabled
        self.quickPresetsMinutes = quickPresetsMinutes.isEmpty ? [5, 10, 15, 25] : quickPresetsMinutes.map { max(1, min(999, $0)) }
        self.defaultDurationMinutes = max(1, min(999, defaultDurationMinutes))
        self.globalShortcut = globalShortcut
        self.appleRemindersSyncEnabled = appleRemindersSyncEnabled
        self.appleRemindersListName = appleRemindersListName.isEmpty ? "SpacedOut" : appleRemindersListName
        self.appleCalendarSyncEnabled = appleCalendarSyncEnabled
        self.appleCalendarName = appleCalendarName.isEmpty ? "SpacedOut" : appleCalendarName
        self.accountabilityWatchdogEnabled = accountabilityWatchdogEnabled
        self.widgetOrigin = widgetOrigin
        self.launchAtLogin = launchAtLogin
        self.alertIntensity = alertIntensity
        self.quietStartMode = quietStartMode
        self.dataRetention = dataRetention
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        let decodedNotificationStyle = try c.decodeIfPresent(NotificationStyle.self, forKey: .notificationStyle) ?? defaults.notificationStyle
        // Lenient for the U1 fields: an unknown or missing value migrates from the legacy style instead of failing the whole settings file.
        let storedIntensity = try? c.decodeIfPresent(AlertIntensity.self, forKey: .alertIntensity)
        let storedQuietStart = try? c.decodeIfPresent(QuietStartMode.self, forKey: .quietStartMode)
        // An unknown or missing retention value keeps everything, so no data is removed by surprise.
        let storedRetention = try? c.decodeIfPresent(DataRetentionPeriod.self, forKey: .dataRetention)
        self.init(
            displayMode: try c.decodeIfPresent(DisplayMode.self, forKey: .displayMode) ?? defaults.displayMode,
            themeMode: try c.decodeIfPresent(ThemeMode.self, forKey: .themeMode) ?? defaults.themeMode,
            widgetScale: try c.decodeIfPresent(WidgetScale.self, forKey: .widgetScale) ?? defaults.widgetScale,
            widgetOpacity: try c.decodeIfPresent(Double.self, forKey: .widgetOpacity) ?? defaults.widgetOpacity,
            alwaysOnTop: try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? defaults.alwaysOnTop,
            showDockIcon: try c.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? defaults.showDockIcon,
            notificationStyle: decodedNotificationStyle,
            preAlertSeconds: try c.decodeIfPresent(Int.self, forKey: .preAlertSeconds) ?? defaults.preAlertSeconds,
            presentationSafeMode: try c.decodeIfPresent(Bool.self, forKey: .presentationSafeMode) ?? defaults.presentationSafeMode,
            soundEnabled: try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? defaults.soundEnabled,
            soundPreset: try c.decodeIfPresent(SoundPreset.self, forKey: .soundPreset) ?? defaults.soundPreset,
            hapticsEnabled: try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? defaults.hapticsEnabled,
            quickPresetsMinutes: try c.decodeIfPresent([Int].self, forKey: .quickPresetsMinutes) ?? defaults.quickPresetsMinutes,
            defaultDurationMinutes: try c.decodeIfPresent(Int.self, forKey: .defaultDurationMinutes) ?? defaults.defaultDurationMinutes,
            globalShortcut: try c.decodeIfPresent(HotkeyBinding.self, forKey: .globalShortcut) ?? defaults.globalShortcut,
            appleRemindersSyncEnabled: try c.decodeIfPresent(Bool.self, forKey: .appleRemindersSyncEnabled) ?? defaults.appleRemindersSyncEnabled,
            appleRemindersListName: try c.decodeIfPresent(String.self, forKey: .appleRemindersListName) ?? defaults.appleRemindersListName,
            appleCalendarSyncEnabled: try c.decodeIfPresent(Bool.self, forKey: .appleCalendarSyncEnabled) ?? defaults.appleCalendarSyncEnabled,
            appleCalendarName: try c.decodeIfPresent(String.self, forKey: .appleCalendarName) ?? defaults.appleCalendarName,
            accountabilityWatchdogEnabled: try c.decodeIfPresent(Bool.self, forKey: .accountabilityWatchdogEnabled) ?? defaults.accountabilityWatchdogEnabled,
            widgetOrigin: try c.decodeIfPresent(SavedPoint.self, forKey: .widgetOrigin),
            launchAtLogin: try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin,
            alertIntensity: storedIntensity ?? AlertIntensity.migratedFromLegacyStyle(decodedNotificationStyle),
            quietStartMode: storedQuietStart ?? defaults.quietStartMode,
            dataRetention: storedRetention ?? defaults.dataRetention
        )
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 4

    public var schemaVersion: Int
    public var reminders: [ReminderItem]
    public var history: [HistoryEntry]
    public var activityLog: [ActivityLogEntry]
    public var pendingSyncDeletions: [PendingSyncDeletion]
    public var settings: AppSettings
    public var lastSeenAt: Date?

    public init(
        schemaVersion: Int = PersistedState.currentSchemaVersion,
        reminders: [ReminderItem] = [],
        history: [HistoryEntry] = [],
        activityLog: [ActivityLogEntry] = [],
        pendingSyncDeletions: [PendingSyncDeletion] = [],
        settings: AppSettings = AppSettings(),
        lastSeenAt: Date? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.reminders = reminders
        self.history = history
        self.activityLog = activityLog
        self.pendingSyncDeletions = pendingSyncDeletions
        self.settings = settings
        self.lastSeenAt = lastSeenAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.reminders = try c.decodeIfPresent([ReminderItem].self, forKey: .reminders) ?? []
        self.history = try c.decodeIfPresent([HistoryEntry].self, forKey: .history) ?? []
        self.activityLog = try c.decodeIfPresent([ActivityLogEntry].self, forKey: .activityLog) ?? []
        self.pendingSyncDeletions = try c.decodeIfPresent([PendingSyncDeletion].self, forKey: .pendingSyncDeletions) ?? []
        self.settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        self.lastSeenAt = try c.decodeIfPresent(Date.self, forKey: .lastSeenAt)
    }
}

public struct PendingSyncDeletion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let reminderID: String?
    public let calendarEventID: String?

    public init(
        id: UUID = UUID(),
        reminderID: String?,
        calendarEventID: String?
    ) {
        self.id = id
        self.reminderID = reminderID
        self.calendarEventID = calendarEventID
    }
}

/// Deterministic policy for the alert's Return/Enter keyboard shortcut.
public struct AlertKeyboardActivationGuard: Sendable {
    private var alertID: UUID?
    private var presentedAt: Date = .distantPast
    public let guardDuration: TimeInterval

    public init(guardDuration: TimeInterval = 1) {
        self.guardDuration = max(0, guardDuration)
    }

    public mutating func present(alertID: UUID, at now: Date) {
        self.alertID = alertID
        presentedAt = now
    }

    public mutating func shouldActivate(
        keyCode: UInt16,
        isRepeat: Bool,
        modifiersAreEmpty: Bool,
        alertID: UUID,
        now: Date
    ) -> Bool {
        if self.alertID != alertID {
            self.alertID = alertID
            presentedAt = now
            return false
        }
        guard now.timeIntervalSince(presentedAt) >= guardDuration,
              !isRepeat, modifiersAreEmpty else { return false }
        return keyCode == 36 || keyCode == 76
    }
}

/// Associates each notification request with the latest attempt for a reminder so stale callbacks cannot mutate newer attempts.
public struct NotificationSubmissionTokens: Sendable {
    private var tokens: [UUID: UUID] = [:]

    public init() {}

    public mutating func begin(for reminderID: UUID) -> UUID {
        let token = UUID()
        tokens[reminderID] = token
        return token
    }

    public func isCurrent(_ token: UUID, for reminderID: UUID) -> Bool {
        tokens[reminderID] == token
    }

    public mutating func remove(for reminderID: UUID) {
        tokens.removeValue(forKey: reminderID)
    }

    public mutating func retain(only reminderIDs: Set<UUID>) {
        tokens = tokens.filter { reminderIDs.contains($0.key) }
    }
}

public enum AlertQueueResolutionPolicy {
    public static func permitsQueuedResolution(
        reminderID: UUID,
        currentAlertID: UUID?,
        triggeredReminderIDs: Set<UUID>
    ) -> Bool {
        currentAlertID == reminderID || triggeredReminderIDs.contains(reminderID)
    }
}
