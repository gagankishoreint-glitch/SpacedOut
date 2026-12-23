import Foundation

/// Validation and fallback feedback for the Capture field (Phase 4, U4).
/// Derived only from the parser result, so the UI and tests share one interpretation.
public struct CaptureFeedback: Equatable, Sendable {
    public enum Level: Equatable, Sendable {
        /// Nothing to report; the input is interpreted as typed.
        case none
        /// Usable, but the app will interpret it differently than the user might expect (for example, a time that has already passed).
        case notice
        /// A date in the input cannot be scheduled as typed. Submission is blocked until the user corrects it.
        case invalid
    }

    public let level: Level
    public let message: String?

    public var blocksSubmission: Bool {
        level == .invalid
    }

    public static func make(for parsed: ParsedReminderInput, rawInput: String) -> CaptureFeedback {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CaptureFeedback(level: .none, message: nil)
        }
        if let reason = parsed.invalidDateReason {
            return CaptureFeedback(level: .invalid, message: reason)
        }
        if let notice = parsed.previewNotice {
            let duration = ReminderItem.spokenDuration(parsed.effectiveDurationSeconds)
            return CaptureFeedback(
                level: .notice,
                message: "\(notice). A timer of \(duration) is used instead. To set a time, type one such as at 9am or tomorrow 9am, or use the calendar button."
            )
        }
        return CaptureFeedback(level: .none, message: nil)
    }
}
