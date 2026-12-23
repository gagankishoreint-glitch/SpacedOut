import Foundation

/// How long history and activity-log entries stay on this Mac (Phase 5, D).
/// The default keeps everything, so nothing is removed unless the user chooses a limit.
public enum DataRetentionPeriod: String, Codable, CaseIterable, Sendable {
    case keepForever
    case days30
    case days90
    case days365

    public var dayCount: Int? {
        switch self {
        case .keepForever: return nil
        case .days30: return 30
        case .days90: return 90
        case .days365: return 365
        }
    }

    public var label: String {
        switch self {
        case .keepForever: return "Keep forever"
        case .days30: return "30 days"
        case .days90: return "90 days"
        case .days365: return "1 year"
        }
    }
}

/// Pure retention rules, so they can be tested without a clock or a store (Phase 5, D).
public enum DataRetention {
    public struct RetentionResult: Equatable, Sendable {
        public let history: [HistoryEntry]
        public let activityLog: [ActivityLogEntry]
        public let removedHistoryCount: Int
        public let removedActivityCount: Int
    }

    /// Entries stamped before the cutoff are removed; entries at or after it are kept.
    /// The window is a fixed number of 24-hour periods, so results do not depend on time zone or daylight saving time.
    public static func cutoff(for period: DataRetentionPeriod, now: Date) -> Date? {
        guard let days = period.dayCount else { return nil }
        return now.addingTimeInterval(-Double(days) * 86_400)
    }

    /// Applies one retention period to history and the activity log. Reminders are never passed in, so open reminders cannot be removed.
    public static func apply(
        history: [HistoryEntry],
        activityLog: [ActivityLogEntry],
        period: DataRetentionPeriod,
        now: Date
    ) -> RetentionResult {
        guard let cutoff = cutoff(for: period, now: now) else {
            return RetentionResult(
                history: history,
                activityLog: activityLog,
                removedHistoryCount: 0,
                removedActivityCount: 0
            )
        }
        let keptHistory = history.filter { $0.finishedAt >= cutoff }
        let keptLog = activityLog.filter { $0.timestamp >= cutoff }
        return RetentionResult(
            history: keptHistory,
            activityLog: keptLog,
            removedHistoryCount: history.count - keptHistory.count,
            removedActivityCount: activityLog.count - keptLog.count
        )
    }
}

/// Export-time redaction for activity-log details (Phase 5, B; Phase 8, B).
/// Entries written before Phase 8 record the old and new title inside `details` (`title '<old>' -> '<new>'`).
/// New entries record only `title changed`. Omitting titles must cover the old format. The stored log is not
/// rewritten, which keeps historical entries intact.
public enum ActivityLogRedaction {
    /// The legacy title-change note is always the first note of an edit entry.
    static let titleChangePrefix = "title '"

    public static func details(_ details: String, includeTitles: Bool) -> String {
        guard !includeTitles, details.hasPrefix(titleChangePrefix) else { return details }
        return "Edited; the title change is omitted from this export"
    }
}
