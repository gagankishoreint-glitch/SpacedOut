import Foundation

/// Grouping for the Today surface (Phase 4, U2).
///
/// The queue passed in must already be in the engine's order
/// (`TimerEngine.activeOrPausedReminders`: active before paused, then by target date).
/// This type only splits that order into Next and Upcoming; it never reorders, filters,
/// or changes timer state.
public struct TodayLayout: Equatable, Sendable {
    public let next: ReminderItem?
    public let upcoming: [ReminderItem]

    public static func make(queue: [ReminderItem]) -> TodayLayout {
        guard let first = queue.first else {
            return TodayLayout(next: nil, upcoming: [])
        }
        return TodayLayout(next: first, upcoming: Array(queue.dropFirst()))
    }

    /// Every item in display order: Next first, then Upcoming.
    public var orderedIDs: [UUID] {
        var ids: [UUID] = []
        if let next { ids.append(next.id) }
        ids.append(contentsOf: upcoming.map(\.id))
        return ids
    }
}
