import XCTest
@testable import SpacedOutCore

@MainActor
final class TimerAdjustmentUndoTests: XCTestCase {
    private func makeEngine() -> (TimerEngine, MutableTestClock) {
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_700_000_000))
        return (TimerEngine(clock: clock, store: InMemoryStateStore()), clock)
    }

    func test_undoRestoresTheExactPreviousTimerWithinWindow() throws {
        let (engine, _) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        let before = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })

        engine.adjustRemaining(id: reminder.id, deltaSeconds: 300)
        XCTAssertEqual(engine.adjustmentUndoLabel(for: reminder.id), "Undo +5 minutes")

        XCTAssertTrue(engine.undoLastAdjustment(id: reminder.id))
        XCTAssertEqual(engine.reminders.first { $0.id == reminder.id }, before)
        XCTAssertNil(engine.adjustmentUndoLabel(for: reminder.id))
        XCTAssertTrue(engine.activityLog.contains { $0.details.hasPrefix("Undid +") })
    }

    func test_undoLabelDescribesNegativeAdjustments() {
        let (engine, _) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.adjustRemaining(id: reminder.id, deltaSeconds: -60)
        XCTAssertEqual(engine.adjustmentUndoLabel(for: reminder.id), "Undo -1 minute")
    }

    func test_undoExpiresAfterTheWindow() {
        let (engine, clock) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.adjustRemaining(id: reminder.id, deltaSeconds: 300)

        clock.advance(by: TimerEngine.adjustmentUndoWindowSeconds)
        XCTAssertNil(engine.adjustmentUndoLabel(for: reminder.id))
        XCTAssertFalse(engine.undoLastAdjustment(id: reminder.id))
    }

    func test_undoIsAvailableJustBeforeTheWindowEnds() {
        let (engine, clock) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.adjustRemaining(id: reminder.id, deltaSeconds: 300)

        clock.advance(by: TimerEngine.adjustmentUndoWindowSeconds - 1)
        XCTAssertTrue(engine.undoLastAdjustment(id: reminder.id))
    }

    func test_undoIsInvalidatedByAnyLaterChangeToTheReminder() {
        let (engine, _) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.adjustRemaining(id: reminder.id, deltaSeconds: 300)

        engine.togglePause(id: reminder.id)
        XCTAssertNil(engine.adjustmentUndoLabel(for: reminder.id))
        XCTAssertFalse(engine.undoLastAdjustment(id: reminder.id))
        XCTAssertEqual(engine.reminders.first?.status, .paused, "A rejected undo must not change the reminder")
    }

    func test_undoIsRejectedForAnotherReminder() {
        let (engine, _) = makeEngine()
        let first = engine.createReminder(title: "First", durationSeconds: 600)
        let second = engine.createReminder(title: "Second", durationSeconds: 600)
        engine.adjustRemaining(id: first.id, deltaSeconds: 300)

        XCTAssertNil(engine.adjustmentUndoLabel(for: second.id))
        XCTAssertFalse(engine.undoLastAdjustment(id: second.id))
        XCTAssertNotNil(engine.adjustmentUndoLabel(for: first.id))
    }

    func test_secondAdjustmentReplacesTheUndoStepOnly() throws {
        let (engine, _) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.adjustRemaining(id: reminder.id, deltaSeconds: 60)
        let afterFirst = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })

        engine.adjustRemaining(id: reminder.id, deltaSeconds: 300)
        XCTAssertTrue(engine.undoLastAdjustment(id: reminder.id))
        XCTAssertEqual(engine.reminders.first { $0.id == reminder.id }, afterFirst)
        XCTAssertNil(engine.adjustmentUndoLabel(for: reminder.id), "Only one step is undoable")
    }

    func test_undoRestoresPausedRemainingTime() throws {
        let (engine, _) = makeEngine()
        let reminder = engine.createReminder(title: "Plan", durationSeconds: 600)
        engine.togglePause(id: reminder.id)
        let paused = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })

        engine.adjustRemaining(id: reminder.id, deltaSeconds: 60)
        XCTAssertTrue(engine.undoLastAdjustment(id: reminder.id))
        XCTAssertEqual(engine.reminders.first { $0.id == reminder.id }, paused)
    }

    func test_undoForUnknownReminderIsRejected() {
        let (engine, _) = makeEngine()
        XCTAssertFalse(engine.undoLastAdjustment(id: UUID()))
    }
}
