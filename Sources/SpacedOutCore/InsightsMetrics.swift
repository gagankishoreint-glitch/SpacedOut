import Foundation

/// A factual metric with its definition and sample note (Phase 4, U3; definitions finalized in Phase 5, C).
public struct InsightMetric: Equatable, Sendable, Identifiable {
    public var id: String { title }
    public let title: String
    public let value: String
    public let definition: String
    public let sampleNote: String

    public init(title: String, value: String, definition: String, sampleNote: String) {
        self.title = title
        self.value = value
        self.definition = definition
        self.sampleNote = sampleNote
    }
}

/// A recorded or describable outcome, explained in plain language.
public struct OutcomeDefinition: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let meaning: String

    public init(name: String, meaning: String) {
        self.name = name
        self.meaning = meaning
    }
}

public enum InsightsMetrics {
    /// Minimum completed reminders before a completion rate is shown.
    /// Provisional: the Phase 5 metric definitions are a proposal until approved.
    public static let minimumSampleForRate = 3

    /// Shown above the Insights tiles at all times, not only in the disclosure, so recorded time is never read as focus time.
    public static let recordedTimeCaption =
        "Recorded minutes is clock time from creation to Complete. It is not focus time. SpacedOut does not record focus time."

    /// Today's metrics. Every value comes from recorded history. Missing data is shown as a dash or a reason, never as a zero.
    public static func todayMetrics(_ stats: DailyFocusStats) -> [InsightMetric] {
        let completed = stats.completedCount
        let sample = completed == 0
            ? "No completed reminders today."
            : "Based on \(completed) completed \(completed == 1 ? "reminder" : "reminders") today."

        let rateValue: String
        if completed == 0 {
            rateValue = "—"
        } else if completed < minimumSampleForRate {
            rateValue = "Not enough data"
        } else {
            rateValue = "\(stats.noSnoozePercentage)%"
        }

        // With no completions there is no recorded time to report, so a dash is shown instead of a zero.
        let recordedValue = completed == 0 ? "—" : "\(stats.totalElapsedMinutes)m"

        return [
            InsightMetric(
                title: "Completed today",
                value: "\(completed)",
                definition: "Reminders you marked Complete on this local day. Skipped, dismissed, and still-open reminders are not counted.",
                sampleNote: sample
            ),
            InsightMetric(
                title: "Recorded minutes",
                value: recordedValue,
                definition: "Clock minutes from when each completed reminder was created until you marked it Complete, added together and rounded down. It includes time spent waiting for the due time. This is recorded clock time, not focus time.",
                sampleNote: sample
            ),
            InsightMetric(
                title: "Completed without Not now",
                value: rateValue,
                definition: "Share of today's completed reminders that never used Not now. Shown only with at least \(minimumSampleForRate) completed reminders.",
                sampleNote: sample
            )
        ]
    }

    /// What each outcome means. Only outcomes the app can record are described.
    public static let outcomeDefinitions: [OutcomeDefinition] = [
        OutcomeDefinition(
            name: "Completed",
            meaning: "You chose Complete. Counted as completed and included in Recorded minutes."
        ),
        OutcomeDefinition(
            name: "Skipped",
            meaning: "You chose Skip. Recorded as skipped. Never counted as completed, and not included in Recorded minutes."
        ),
        OutcomeDefinition(
            name: "Not now",
            meaning: "Moved 5 minutes later. The reminder stays open. It is not an outcome and is not counted."
        ),
        OutcomeDefinition(
            name: "Still open",
            meaning: "Due or in progress with no outcome chosen. No outcome is written to history while it stays open."
        ),
        OutcomeDefinition(
            name: "Dismissed",
            meaning: "You chose Dismiss on an alert. Archived as dismissed, which is not completed and not skipped."
        )
    ]
}
