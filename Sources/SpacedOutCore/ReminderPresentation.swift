import Foundation

/// User-visible timer state vocabulary (Phase 3 design system).
///
/// This is a presentation mapping only. It derives labels from the existing
/// status and quiet-start fields and never changes timer semantics, outcomes,
/// or persisted data.
public enum ReminderDisplayState: String, Equatable, Sendable {
    /// Open and counting down toward its target; no quiet start chosen.
    case running
    /// Quiet-start countdown is in its start window.
    case starting
    /// Quiet-start window has ended; the item remains open until the user chooses an outcome.
    case inProgress
    /// Paused by the user. Labels qualify whether a quiet start was in effect.
    case paused
    /// Reached its target and is awaiting a response. Remains open until the user acts.
    case due
    /// Completed, skipped, or removed; not part of the active queue.
    case closed
}

public struct ReminderStatePresentation: Equatable, Sendable {
    public let state: ReminderDisplayState
    /// Short visible label, always shown as text (never color alone).
    public let label: String
    /// SF Symbol name paired with the label.
    public let symbolName: String
}

public extension ReminderItem {
    func displayState(at now: Date) -> ReminderDisplayState {
        switch status {
        case .completed, .dismissed:
            return .closed
        case .triggered:
            return .due
        case .paused:
            return .paused
        case .active:
            switch startState(at: now) {
            case .notStarted: return .running
            case .quietCountdown: return .starting
            case .inProgress: return .inProgress
            }
        }
    }

    func statePresentation(at now: Date) -> ReminderStatePresentation {
        let state = displayState(at: now)
        let startedQuietly = helpStartChosenAt != nil
        switch state {
        case .running:
            return ReminderStatePresentation(state: state, label: "Running", symbolName: "timer")
        case .starting:
            return ReminderStatePresentation(
                state: state,
                label: "Starting · quiet countdown",
                symbolName: "play.circle"
            )
        case .inProgress:
            return ReminderStatePresentation(state: state, label: "In progress", symbolName: "play.circle.fill")
        case .paused:
            let label: String
            switch startState(at: now) {
            case .quietCountdown: label = "Paused · Starting"
            case .inProgress where startedQuietly: label = "Paused · In progress"
            default: label = "Paused"
            }
            return ReminderStatePresentation(state: state, label: label, symbolName: "pause.circle.fill")
        case .due:
            return ReminderStatePresentation(state: state, label: "Due", symbolName: "bell.fill")
        case .closed:
            return ReminderStatePresentation(state: state, label: "Closed", symbolName: "checkmark.circle")
        }
    }
}

public extension ReminderItem {
    /// Spoken duration such as "4 minutes 30 seconds". Whole seconds, rounded down; zero reads as "0 seconds".
    static func spokenDuration(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        var parts: [String] = []
        if hours > 0 { parts.append(hours == 1 ? "1 hour" : "\(hours) hours") }
        if minutes > 0 { parts.append(minutes == 1 ? "1 minute" : "\(minutes) minutes") }
        if seconds > 0 || parts.isEmpty { parts.append(seconds == 1 ? "1 second" : "\(seconds) seconds") }
        return parts.joined(separator: " ")
    }

    /// Accessible state and time for a row, for example "Starting · quiet countdown, 1 minute 40 seconds remaining".
    /// Mirrors the visible countdown: remaining time rounds up, overdue time rounds down.
    func accessibilityStateValue(at now: Date) -> String {
        let presentation = statePresentation(at: now)
        switch displayState(at: now) {
        case .closed:
            return presentation.label
        case .due:
            let overdue = Int(abs(min(0, remainingSeconds(at: now))).rounded(.down))
            return "\(presentation.label), \(Self.spokenDuration(overdue)) overdue"
        case .running, .starting, .inProgress, .paused:
            let remaining = Int(ceil(max(0, remainingSeconds(at: now))))
            return "\(presentation.label), \(Self.spokenDuration(remaining)) remaining"
        }
    }
}
