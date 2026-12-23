import XCTest
@testable import SpacedOutCore

final class ReminderPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func item(
        status: ReminderStatus = .active,
        helpStartChosenAt: Date? = nil,
        pausedRemainingSeconds: TimeInterval? = nil
    ) -> ReminderItem {
        ReminderItem(
            title: "Draft proposal",
            durationSeconds: 600,
            createdAt: now,
            targetDate: now.addingTimeInterval(600),
            pausedRemainingSeconds: pausedRemainingSeconds,
            status: status,
            helpStartChosenAt: helpStartChosenAt
        )
    }

    func test_activeWithoutQuietStartIsRunning() {
        let presentation = item().statePresentation(at: now)
        XCTAssertEqual(presentation.state, .running)
        XCTAssertEqual(presentation.label, "Running")
        XCTAssertEqual(presentation.symbolName, "timer")
    }

    func test_quietStartInsideWindowIsStarting() {
        let reminder = item(helpStartChosenAt: now)
        XCTAssertEqual(reminder.statePresentation(at: now.addingTimeInterval(30)).state, .starting)
        XCTAssertEqual(reminder.statePresentation(at: now.addingTimeInterval(30)).label, "Starting · quiet countdown")
    }

    func test_quietStartAtWindowEndIsInProgressAndStillOpen() {
        // Boundary: startState uses `< helpStartDurationSeconds` (120s) for the quiet countdown.
        let reminder = item(helpStartChosenAt: now)
        let presentation = reminder.statePresentation(at: now.addingTimeInterval(120))
        XCTAssertEqual(presentation.state, .inProgress)
        XCTAssertEqual(presentation.label, "In progress")
        XCTAssertEqual(reminder.status, .active, "Quiet-start expiry must not complete or close the reminder")
    }

    func test_pausedDuringStartingIsLabelledAsStarting() {
        let presentation = item(
            status: .paused,
            helpStartChosenAt: now,
            pausedRemainingSeconds: 60
        ).statePresentation(at: now)
        XCTAssertEqual(presentation.state, .paused)
        XCTAssertEqual(presentation.label, "Paused · Starting")
    }

    func test_pausedAfterQuietStartEndedIsLabelledInProgress() {
        let presentation = item(
            status: .paused,
            helpStartChosenAt: now,
            pausedRemainingSeconds: 0
        ).statePresentation(at: now)
        XCTAssertEqual(presentation.label, "Paused · In progress")
    }

    func test_pausedWithoutQuietStartIsPlainPaused() {
        let presentation = item(status: .paused, pausedRemainingSeconds: 300).statePresentation(at: now)
        XCTAssertEqual(presentation.state, .paused)
        XCTAssertEqual(presentation.label, "Paused")
    }

    func test_triggeredIsDue() {
        let presentation = item(status: .triggered).statePresentation(at: now)
        XCTAssertEqual(presentation.state, .due)
        XCTAssertEqual(presentation.label, "Due")
    }

    func test_completedAndDismissedAreClosed() {
        XCTAssertEqual(item(status: .completed).displayState(at: now), .closed)
        XCTAssertEqual(item(status: .dismissed).displayState(at: now), .closed)
    }

    func test_everyVisibleStateHasDistinctLabelAndSymbol() {
        let labels = [
            item().statePresentation(at: now),
            item(helpStartChosenAt: now).statePresentation(at: now),
            item(helpStartChosenAt: now).statePresentation(at: now.addingTimeInterval(120)),
            item(status: .paused, pausedRemainingSeconds: 300).statePresentation(at: now),
            item(status: .triggered).statePresentation(at: now)
        ]
        XCTAssertEqual(Set(labels.map(\.label)).count, labels.count)
        XCTAssertEqual(Set(labels.map(\.symbolName)).count, labels.count)
    }
}
