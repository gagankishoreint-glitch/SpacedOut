import Foundation

public enum ICSExporter {
    /// Neutral stand-ins used when an export is made without titles (Phase 5, B).
    public static let placeholderReminderTitle = "SpacedOut reminder"
    public static let placeholderHistoryTitle = "SpacedOut entry"

    /// Titles are included by default. With `includeTitles: false`, every title is replaced by a placeholder,
    /// while dates, durations, and outcomes are kept.
    public static func export(
        reminders: [ReminderItem],
        history: [HistoryEntry] = [],
        now: Date = Date(),
        includeTitles: Bool = true
    ) -> String {
        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//SpacedOut//Desktop Reminders//EN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH"
        ]

        let stamp = formatUTC(now)

        for item in reminders {
            let title = includeTitles ? item.displayTitle : placeholderReminderTitle
            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(item.id.uuidString)@spacedout.app")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(formatUTC(item.targetDate))")
            lines.append("DTEND:\(formatUTC(item.targetDate.addingTimeInterval(60)))")
            lines.append("SUMMARY:\(escapeText(title))")
            lines.append("DESCRIPTION:\(escapeText("Created in SpacedOut (\(item.durationSeconds / 60)m)"))")
            lines.append("BEGIN:VALARM")
            lines.append("ACTION:DISPLAY")
            lines.append("DESCRIPTION:\(escapeText(title))")
            lines.append("TRIGGER:PT0S")
            lines.append("END:VALARM")
            lines.append("END:VEVENT")
        }

        for entry in history {
            let title = includeTitles ? entry.displayTitle : placeholderHistoryTitle
            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(entry.id.uuidString)@spacedout.app")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(formatUTC(entry.createdAt))")
            lines.append("DTEND:\(formatUTC(entry.finishedAt))")
            lines.append("SUMMARY:\(escapeText("[\(statusTag(for: entry.outcome))] \(title)"))")
            lines.append("DESCRIPTION:\(escapeText("Planned: \(entry.plannedDurationSeconds)s, Snoozes: \(entry.snoozeCount)"))")
            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Completed, skipped, and dismissed are separate outcomes. A skipped entry is never exported as dismissed (Phase 5, C).
    public static func statusTag(for outcome: HistoryOutcome) -> String {
        outcome.label
    }

    public static func escapeText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
    }

    private static func formatUTC(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }
}
