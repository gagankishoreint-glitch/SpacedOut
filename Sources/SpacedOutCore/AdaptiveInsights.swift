import Foundation

// Phase 7 adaptive insights.
//
// Deterministic and read-only. Every value is computed from HistoryEntry records the app actually stored.
// Nothing here measures focus, productivity, intent, or task quality, and nothing leaves the device.
// Thresholds are provisional proposals, not approved product decisions (see docs/PHASE7_ADAPTIVE_INSIGHTS.md).

/// The observation window for adaptive insights. Retention can shorten it.
public enum InsightWindow: Int, CaseIterable, Hashable, Sendable {
    case last7Days = 7
    case last30Days = 30
    case last90Days = 90

    public var days: Int { rawValue }

    public var label: String {
        switch self {
        case .last7Days: return "7 days"
        case .last30Days: return "30 days"
        case .last90Days: return "90 days"
        }
    }
}

/// Whether a result describes recorded history or proposes an action. No estimates or forecasts exist in this layer.
public enum InsightRole: String, Hashable, Sendable {
    case observed
    case suggestion
}

public enum InsightCategory: String, CaseIterable, Hashable, Sendable {
    case outcomeDistribution
    case recordedClockTime
    case responseTiming
    case completionTimeOfDay
    case plannedDurationPattern

    public var title: String {
        switch self {
        case .outcomeDistribution: return "Outcomes"
        case .recordedClockTime: return "Recorded clock time"
        case .responseTiming: return "Time to first response"
        case .completionTimeOfDay: return "When you completed reminders"
        case .plannedDurationPattern: return "Default duration"
        }
    }

    /// Only the planned-duration pattern is a suggestion. Every other category is a summary of recorded history.
    public var role: InsightRole {
        self == .plannedDurationPattern ? .suggestion : .observed
    }
}

/// Provisional sample thresholds. They are proposals until approved.
public enum AdaptiveThresholds {
    public static let minimumOutcomeSample = 5
    public static let minimumClockTimeSample = 5
    public static let minimumResponseSample = 5
    public static let minimumTimeOfDaySample = 10
    public static let minimumTimeOfDayDays = 3
    public static let timeOfDayShare = 0.40
    public static let minimumPlannedSample = 10
    public static let minimumPlannedDays = 3
    public static let plannedDurationShare = 0.40
    /// Durations longer than this are left out of median-based summaries and counted in the coverage line.
    public static let longDurationSeconds = 24 * 3600
}

/// Why a category shows no result. Every suppression states what was required and what was recorded.
public enum InsightSuppression: Equatable, Sendable {
    case noRecordedHistory
    case insufficientSample(have: Int, need: Int, unit: String)
    case insufficientDays(have: Int, need: Int)
    case noClearPattern(String)
    case matchesCurrentDefault(minutes: Int)

    public var headline: String {
        switch self {
        case .noRecordedHistory: return "No data in this window"
        case .insufficientSample, .insufficientDays: return "Not enough data yet"
        case .noClearPattern: return "No clear pattern"
        case .matchesCurrentDefault: return "Matches your default"
        }
    }

    public var message: String {
        switch self {
        case .noRecordedHistory:
            return "No reminders are recorded in this window yet."
        case let .insufficientSample(have, need, unit):
            return "Needs \(need) \(unit). \(have) recorded in this window."
        case let .insufficientDays(have, need):
            return "Needs reminders from \(need) different days. \(have) recorded in this window."
        case let .noClearPattern(text):
            return text
        case let .matchesCurrentDefault(minutes):
            return "The most common planned duration, \(minutes) minutes, already matches your default, so there is no suggestion."
        }
    }
}

public struct InsightResult: Equatable, Sendable {
    public let category: InsightCategory
    public let role: InsightRole
    public let title: String
    public let value: String
    /// Why this appears: the sample, the window, and the rule that produced it.
    public let explanation: String
    public let sampleSize: Int
}

public enum InsightEvaluation: Equatable, Sendable, Identifiable {
    case shown(InsightResult)
    case suppressed(InsightCategory, InsightSuppression)

    public var category: InsightCategory {
        switch self {
        case let .shown(result): return result.category
        case let .suppressed(category, _): return category
        }
    }

    public var id: InsightCategory { category }
    public var title: String { category.title }
}

/// What the report covers and what it left out. Shown with every report so omissions are visible.
public struct InsightCoverage: Equatable, Sendable {
    public let window: InsightWindow
    /// The window actually used: the requested window, shortened by the retention setting when needed.
    public let effectiveDays: Int
    public let limitedByRetention: Bool
    public let entriesInWindow: Int
    public let observedDays: Int
    public let outsideWindow: Int
    public let excludedFutureDated: Int
    public let excludedInvalidTimestamps: Int
    /// Completed reminders longer than the cutoff, left out of the clock-time median.
    public let excludedLongElapsed: Int
    /// Entries with a first-action time longer than the cutoff, left out of the response-time median.
    public let excludedLongResponse: Int
    /// Entries in the window with no recorded first-action time. They were not assumed to have one.
    public let missingFirstActionTime: Int

    public var summary: String {
        var text: String
        if entriesInWindow == 0 {
            text = "No reminders recorded in the last \(effectiveDays) days."
        } else {
            let countWord = entriesInWindow == 1 ? "reminder" : "reminders"
            let dayWord = observedDays == 1 ? "day" : "days"
            text = "Based on \(entriesInWindow) recorded \(countWord) from \(observedDays) \(dayWord) in the last \(effectiveDays) days."
        }
        if limitedByRetention {
            text += " Your retention setting keeps only \(effectiveDays) days, so this window is shorter than the one selected."
        }
        let invalid = excludedFutureDated + excludedInvalidTimestamps
        if invalid > 0 {
            text += invalid == 1
                ? " 1 entry was left out because its timestamps cannot be right."
                : " \(invalid) entries were left out because their timestamps cannot be right."
        }
        return text
    }
}

public struct AdaptiveInsightsReport: Equatable, Sendable {
    public let coverage: InsightCoverage
    public let evaluations: [InsightEvaluation]

    public var observations: [InsightEvaluation] {
        evaluations.filter { $0.category.role == .observed }
    }

    public var suggestions: [InsightEvaluation] {
        evaluations.filter { $0.category.role == .suggestion }
    }

    /// Every user-visible sentence in the report. Used by copy tests.
    public var allCopy: [String] {
        var copy = [coverage.summary]
        for evaluation in evaluations {
            switch evaluation {
            case let .shown(result):
                copy += [result.title, result.value, result.explanation]
            case let .suppressed(category, reason):
                copy += [category.title, reason.headline, reason.message]
            }
        }
        return copy
    }
}

public enum AdaptiveInsights {
    /// Builds the report. Pure: the same inputs always give the same output, and nothing is written.
    public static func report(
        history: [HistoryEntry],
        now: Date,
        window: InsightWindow,
        retention: DataRetentionPeriod,
        defaultDurationMinutes: Int,
        calendar: Calendar
    ) -> AdaptiveInsightsReport {
        let retentionDays = retention.dayCount
        let effectiveDays = min(window.days, retentionDays ?? window.days)
        let limitedByRetention = (retentionDays ?? Int.max) < window.days
        let windowStart = now.addingTimeInterval(-Double(effectiveDays) * 86_400)

        var inWindow: [HistoryEntry] = []
        var outsideWindow = 0
        var futureDated = 0
        var invalid = 0
        for entry in history {
            if entry.finishedAt < entry.createdAt {
                invalid += 1
            } else if entry.finishedAt > now {
                futureDated += 1
            } else if entry.finishedAt < windowStart {
                outsideWindow += 1
            } else {
                inWindow.append(entry)
            }
        }

        let longCutoff = AdaptiveThresholds.longDurationSeconds
        let coverage = InsightCoverage(
            window: window,
            effectiveDays: effectiveDays,
            limitedByRetention: limitedByRetention,
            entriesInWindow: inWindow.count,
            observedDays: distinctDays(inWindow.map(\.finishedAt), calendar: calendar),
            outsideWindow: outsideWindow,
            excludedFutureDated: futureDated,
            excludedInvalidTimestamps: invalid,
            excludedLongElapsed: inWindow.filter { $0.outcome == .completed && $0.actualElapsedSeconds > longCutoff }.count,
            excludedLongResponse: inWindow.filter { ($0.timeToActionSeconds ?? 0) > longCutoff }.count,
            missingFirstActionTime: inWindow.filter { $0.timeToActionSeconds == nil }.count
        )

        let evaluations: [InsightEvaluation]
        if inWindow.isEmpty {
            evaluations = InsightCategory.allCases.map { .suppressed($0, .noRecordedHistory) }
        } else {
            evaluations = [
                outcomeEvaluation(inWindow),
                clockTimeEvaluation(inWindow),
                responseEvaluation(inWindow),
                timeOfDayEvaluation(inWindow, calendar: calendar),
                plannedEvaluation(inWindow, defaultMinutes: defaultDurationMinutes, calendar: calendar)
            ]
        }

        return AdaptiveInsightsReport(coverage: coverage, evaluations: evaluations)
    }

    // MARK: Categories

    /// Counts of each closing outcome among reminders in the window. Descriptive only.
    private static func outcomeEvaluation(_ entries: [HistoryEntry]) -> InsightEvaluation {
        let need = AdaptiveThresholds.minimumOutcomeSample
        guard entries.count >= need else {
            return .suppressed(.outcomeDistribution, .insufficientSample(have: entries.count, need: need, unit: "reminders"))
        }
        let completed = entries.filter { $0.outcome == .completed }.count
        let skipped = entries.filter { $0.outcome == .skipped }.count
        let dismissed = entries.filter { $0.outcome == .dismissed }.count
        return result(
            .outcomeDistribution,
            value: "\(completed) completed · \(skipped) skipped · \(dismissed) dismissed",
            explanation: "Counts the \(entries.count) reminders recorded in this window by how they closed. Skipped and dismissed reminders are not counted as completed. Reminders that are still open are not in history, so they are not counted.",
            sample: entries.count
        )
    }

    /// Median clock time from creation to Complete, for completed reminders no longer than the cutoff.
    private static func clockTimeEvaluation(_ entries: [HistoryEntry]) -> InsightEvaluation {
        let category = InsightCategory.recordedClockTime
        let completed = entries.filter { $0.outcome == .completed }
        let kept = completed.filter { $0.actualElapsedSeconds <= AdaptiveThresholds.longDurationSeconds }
        let need = AdaptiveThresholds.minimumClockTimeSample
        guard kept.count >= need else {
            return .suppressed(category, .insufficientSample(have: kept.count, need: need, unit: "completed reminders"))
        }
        let medianSeconds = median(kept.map { Double($0.actualElapsedSeconds) })
        let excluded = completed.count - kept.count
        var explanation = "Median clock time from creation to Complete across \(kept.count) completed reminders, rounded down. Clock time includes waiting for the due time, so it is not focus time."
        if excluded > 0 {
            explanation += excluded == 1
                ? " 1 completion longer than 24 hours is left out of this median."
                : " \(excluded) completions longer than 24 hours are left out of this median."
        }
        return result(category, value: "\(Int(medianSeconds / 60))m", explanation: explanation, sample: kept.count)
    }

    /// Median seconds from showing an alert to the first recorded action on it. Not Start or a focus measure.
    private static func responseEvaluation(_ entries: [HistoryEntry]) -> InsightEvaluation {
        let category = InsightCategory.responseTiming
        let samples = entries.compactMap { $0.timeToActionSeconds }
        let kept = samples.filter { $0 <= AdaptiveThresholds.longDurationSeconds }.map(Double.init)
        let need = AdaptiveThresholds.minimumResponseSample
        guard kept.count >= need else {
            return .suppressed(category, .insufficientSample(have: kept.count, need: need, unit: "reminders with a recorded first action"))
        }
        let excluded = samples.count - kept.count
        var explanation = "Median time from when an alert was shown to the first recorded response on it, across \(kept.count) reminders. A response can be Not now (which reschedules the reminder, so it counts), starting the first step, Complete, Skip, or Dismiss. This is not a start time and does not measure how long work took to begin."
        if excluded > 0 {
            explanation += excluded == 1
                ? " 1 response longer than 24 hours is left out."
                : " \(excluded) responses longer than 24 hours are left out."
        }
        return result(category, value: formatSeconds(median(kept)), explanation: explanation, sample: kept.count)
    }

    /// Local time of Complete, in four bands. Shown only when one band clearly dominates.
    private static func timeOfDayEvaluation(_ entries: [HistoryEntry], calendar: Calendar) -> InsightEvaluation {
        let category = InsightCategory.completionTimeOfDay
        let completed = entries.filter { $0.outcome == .completed }
        let need = AdaptiveThresholds.minimumTimeOfDaySample
        guard completed.count >= need else {
            return .suppressed(category, .insufficientSample(have: completed.count, need: need, unit: "completed reminders"))
        }
        let days = distinctDays(completed.map(\.finishedAt), calendar: calendar)
        let needDays = AdaptiveThresholds.minimumTimeOfDayDays
        guard days >= needDays else {
            return .suppressed(category, .insufficientDays(have: days, need: needDays))
        }
        let bands = completed.map { band(forHour: calendar.component(.hour, from: $0.finishedAt)) }
        guard let leader = dominant(bands, share: AdaptiveThresholds.timeOfDayShare) else {
            return .suppressed(
                category,
                .noClearPattern("No single time of day holds at least \(percentText(AdaptiveThresholds.timeOfDayShare)) of the \(completed.count) completions, so no pattern is shown.")
            )
        }
        let share = percentText(Double(leader.count) / Double(completed.count))
        return result(
            category,
            value: "\(bandNames[leader.key]): \(share) of completions",
            explanation: "Local time of Complete for \(completed.count) completed reminders on \(days) days. Night is 0 to 5, morning 6 to 11, afternoon 12 to 17, and evening 18 to 23. A band is shown only when it holds at least \(percentText(AdaptiveThresholds.timeOfDayShare)). This describes when you completed reminders, not when you worked.",
            sample: completed.count
        )
    }

    /// The most common planned duration among reminders in the window, offered as an optional suggestion.
    private static func plannedEvaluation(_ entries: [HistoryEntry], defaultMinutes: Int, calendar: Calendar) -> InsightEvaluation {
        let category = InsightCategory.plannedDurationPattern
        let need = AdaptiveThresholds.minimumPlannedSample
        guard entries.count >= need else {
            return .suppressed(category, .insufficientSample(have: entries.count, need: need, unit: "reminders"))
        }
        let days = distinctDays(entries.map(\.finishedAt), calendar: calendar)
        let needDays = AdaptiveThresholds.minimumPlannedDays
        guard days >= needDays else {
            return .suppressed(category, .insufficientDays(have: days, need: needDays))
        }
        let minutes = entries.map { plannedMinutes(seconds: $0.plannedDurationSeconds) }
        guard let leader = dominant(minutes, share: AdaptiveThresholds.plannedDurationShare) else {
            return .suppressed(
                category,
                .noClearPattern("No planned duration accounts for at least \(percentText(AdaptiveThresholds.plannedDurationShare)) of the \(entries.count) reminders, so no suggestion is made.")
            )
        }
        if leader.key == defaultMinutes {
            return .suppressed(category, .matchesCurrentDefault(minutes: leader.key))
        }
        return result(
            category,
            value: "\(leader.key) minutes most often",
            explanation: "Why this appears: \(leader.count) of the \(entries.count) reminders recorded in this window were planned for \(leader.key) minutes, and your default is \(defaultMinutes) minutes. This suggestion changes nothing. You can change the default in Settings.",
            sample: entries.count
        )
    }

    // MARK: Helpers

    private static let bandNames = ["Night", "Morning", "Afternoon", "Evening"]

    private static func band(forHour hour: Int) -> Int {
        switch hour {
        case 0..<6: return 0
        case 6..<12: return 1
        case 12..<18: return 2
        default: return 3
        }
    }

    private static func plannedMinutes(seconds: Int) -> Int {
        max(1, Int((Double(seconds) / 60).rounded()))
    }

    private static func result(
        _ category: InsightCategory,
        value: String,
        explanation: String,
        sample: Int
    ) -> InsightEvaluation {
        .shown(InsightResult(
            category: category,
            role: category.role,
            title: category.title,
            value: value,
            explanation: explanation,
            sampleSize: sample
        ))
    }

    private static func distinctDays(_ dates: [Date], calendar: Calendar) -> Int {
        Set(dates.map { calendar.startOfDay(for: $0) }).count
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let count = sorted.count
        guard count > 0 else { return 0 }
        if count % 2 == 1 { return sorted[count / 2] }
        return (sorted[count / 2 - 1] + sorted[count / 2]) / 2
    }

    /// The single most frequent key, only when it is unique and holds at least `share` of all observations.
    /// A tie returns nil, so contradictory patterns never become a result.
    static func dominant<Key: Hashable>(_ keys: [Key], share: Double) -> (key: Key, count: Int)? {
        guard !keys.isEmpty else { return nil }
        var counts: [Key: Int] = [:]
        for key in keys {
            counts[key, default: 0] += 1
        }
        let ranked = counts.sorted { $0.value > $1.value }
        guard let top = ranked.first else { return nil }
        if ranked.count > 1, ranked[1].value == top.value { return nil }
        guard Double(top.value) / Double(keys.count) >= share else { return nil }
        return (top.key, top.value)
    }

    private static func formatSeconds(_ seconds: Double) -> String {
        let whole = Int(seconds)
        if whole < 120 { return "\(whole)s" }
        return "\(whole / 60)m"
    }

    private static func percentText(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
