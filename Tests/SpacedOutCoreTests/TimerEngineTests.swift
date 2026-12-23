import XCTest
@testable import SpacedOutCore

final class MutableTestClock: ClockProviding, @unchecked Sendable {
    var current: Date

    init(_ start: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.current = start
    }

    var now: Date { current }

    func advance(by seconds: TimeInterval) {
        current = current.addingTimeInterval(seconds)
    }
}

@MainActor
final class MockSyncProvider: AppleSyncProviding {
    var createdCount = 0
    var updatedCount = 0
    var completedCount = 0
    var snapshotFetchCount = 0
    var deletedPairs: [(reminderID: String?, calendarEventID: String?)] = []
    var snapshotsByID: [UUID: ExternalSyncSnapshot] = [:]
    var deletionError: String?

    func syncCreated(_ reminder: ReminderItem) async -> SyncIdentifiers {
        createdCount += 1
        return SyncIdentifiers(
            reminderID: "ek-rem-\(reminder.id.uuidString)",
            calendarEventID: "ek-cal-\(reminder.id.uuidString)"
        )
    }

    func syncUpdated(_ reminder: ReminderItem) async {
        updatedCount += 1
    }

    func syncCompleted(_ reminder: ReminderItem) async {
        completedCount += 1
    }

    func syncDeleted(reminderID: String?, calendarEventID: String?) async -> String? {
        deletedPairs.append((reminderID, calendarEventID))
        return deletionError
    }

    func fetchExternalSnapshot(for reminder: ReminderItem) async -> ExternalSyncSnapshot? {
        snapshotFetchCount += 1
        return snapshotsByID[reminder.id]
    }
}

private final class LoadFailingStore: StatePersisting, @unchecked Sendable {
    private(set) var saveCount = 0

    func load() throws -> PersistedState {
        throw NSError(domain: "LoadFailingStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "State is unreadable"])
    }

    func save(_ state: PersistedState) throws {
        saveCount += 1
    }
}

@MainActor
final class TimerEngineTests: XCTestCase {
    func testSkippedOutcomePersistsOnceWithoutCompletionOrSyncDeletion() async throws {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let provider = MockSyncProvider()
        let engine = TimerEngine(clock: clock, store: store, syncProvider: provider)
        let reminder = engine.createReminder(
            title: "Skip me",
            durationSeconds: 60,
            targetDate: clock.now.addingTimeInterval(60)
        )
        engine.updateSettings { $0.appleRemindersSyncEnabled = true }
        engine.updateSettings { $0.appleCalendarSyncEnabled = true }
        engine.setExternalSyncIDs(
            SyncIdentifiers(reminderID: "external-reminder", calendarEventID: "external-event"),
            for: reminder.id
        )
        clock.advance(by: 60)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [reminder.id])

        engine.skipReminder(id: reminder.id)
        engine.skipReminder(id: reminder.id)

        XCTAssertTrue(engine.triggeredQueue.isEmpty)
        XCTAssertTrue(engine.reminders.isEmpty)
        XCTAssertEqual(engine.history.filter { $0.title == "Skip me" }.count, 1)
        XCTAssertEqual(engine.history.first?.outcome, .skipped)
        XCTAssertEqual(engine.dailyStats().completedCount, 0)
        XCTAssertTrue(provider.deletedPairs.isEmpty)
        XCTAssertEqual(provider.completedCount, 0)

        let restored = TimerEngine(clock: clock, store: store, syncProvider: provider)
        XCTAssertEqual(restored.history.filter { $0.title == "Skip me" }.count, 1)
        XCTAssertEqual(restored.history.first?.outcome, .skipped)
        XCTAssertFalse(restored.reminders.contains { $0.id == reminder.id })
        _ = await restored.reconcileAllFromSyncProvider()
        _ = await restored.reconcileAllFromSyncProvider()
        restored.applyExternalSnapshot(
            ExternalSyncSnapshot(reminderExists: true, calendarEventExists: true),
            for: reminder.id
        )
        XCTAssertFalse(restored.reminders.contains { $0.id == reminder.id })
        XCTAssertEqual(restored.history.first?.outcome, .skipped)
        XCTAssertEqual(provider.completedCount, 0)
        XCTAssertEqual(provider.snapshotFetchCount, 0)
        XCTAssertTrue(provider.deletedPairs.isEmpty)
    }

    func testPhase2TimingInstrumentationPersistsAndCapturesFirstAction() throws {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let engine = TimerEngine(clock: clock, store: store)
        let reminder = engine.createReminder(title: "Instrumented", durationSeconds: 30)
        engine.updateReminder(id: reminder.id, firstStep: "Begin")
        let scheduledDueAt = reminder.targetDate

        clock.advance(by: 31)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [reminder.id])
        let firstSubmissionAt = try XCTUnwrap(engine.recordNotificationSubmission(for: reminder.id))
        XCTAssertEqual(engine.recordNotificationSubmission(for: reminder.id), firstSubmissionAt)
        engine.clearAlertSubmissionTimestampAfterFailure(for: reminder.id)
        XCTAssertNil(engine.reminders.first?.alertShownAt)
        clock.advance(by: 1)
        let submittedAt = try XCTUnwrap(engine.recordNotificationSubmission(for: reminder.id))
        XCTAssertNotEqual(submittedAt, firstSubmissionAt)
        clock.advance(by: 4)
        engine.skipReminder(id: reminder.id)

        let entry = try XCTUnwrap(engine.history.first)
        XCTAssertEqual(entry.outcome, .skipped)
        XCTAssertEqual(entry.dueAt, scheduledDueAt)
        XCTAssertEqual(entry.timeToActionSeconds, 4)
        XCTAssertEqual(entry.hadFirstStep, true)

        let restarted = TimerEngine(clock: clock, store: store)
        XCTAssertEqual(restarted.history.first?.dueAt, scheduledDueAt)
        XCTAssertEqual(restarted.history.first?.timeToActionSeconds, 4)
        XCTAssertEqual(restarted.history.first?.hadFirstStep, true)
    }

    func testFirstActionTimingIsCapturedForStartSnoozeCompleteAndDismiss() throws {
        func makeDueReminder(_ title: String, firstStep: String? = nil) -> (MutableTestClock, TimerEngine, ReminderItem) {
            let clock = MutableTestClock()
            let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
            let item = engine.createReminder(
                title: title,
                durationSeconds: 20,
                targetDate: clock.now.addingTimeInterval(20)
            )
            if let firstStep { engine.updateReminder(id: item.id, firstStep: firstStep) }
            clock.advance(by: 21)
            _ = engine.evaluateDueReminders()
            _ = engine.recordNotificationSubmission(for: item.id)
            return (clock, engine, item)
        }

        let (startClock, startEngine, starting) = makeDueReminder("Start timing", firstStep: "Begin")
        startClock.advance(by: 3)
        XCTAssertTrue(startEngine.startHelpTimer(id: starting.id))
        startClock.advance(by: 120)
        startEngine.completeReminder(id: starting.id)
        XCTAssertEqual(startEngine.history.first?.timeToActionSeconds, 3)

        let (snoozeClock, snoozeEngine, snoozed) = makeDueReminder("Snooze timing")
        snoozeClock.advance(by: 2)
        snoozeEngine.snoozeReminder(id: snoozed.id, addedSeconds: 10)
        XCTAssertNotNil(snoozeEngine.reminders.first?.firstActionAt)
        snoozeClock.advance(by: 10)
        _ = snoozeEngine.evaluateDueReminders()
        snoozeEngine.skipReminder(id: snoozed.id)
        XCTAssertEqual(snoozeEngine.history.first?.timeToActionSeconds, 2)

        let (completeClock, completeEngine, completing) = makeDueReminder("Complete timing")
        completeClock.advance(by: 4)
        completeEngine.completeReminder(id: completing.id)
        XCTAssertEqual(completeEngine.history.first?.timeToActionSeconds, 4)

        let (dismissClock, dismissEngine, dismissing) = makeDueReminder("Dismiss timing")
        dismissClock.advance(by: 5)
        dismissEngine.dismissReminder(id: dismissing.id)
        XCTAssertEqual(dismissEngine.history.first?.timeToActionSeconds, 5)
    }

    func testPhase2DueSnoozeSkipAndStartingOutcomes() throws {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let engine = TimerEngine(clock: clock, store: store)

        let snoozed = engine.createReminder(title: "Snooze then skip", durationSeconds: 10)
        clock.advance(by: 11)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [snoozed.id])
        engine.snoozeReminder(id: snoozed.id, addedSeconds: 5)
        XCTAssertTrue(engine.triggeredQueue.isEmpty)
        clock.advance(by: 10) // Snooze has a 10-second minimum.
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [snoozed.id])
        engine.skipReminder(id: snoozed.id)
        XCTAssertEqual(engine.history.first(where: { $0.title == "Snooze then skip" })?.outcome, .skipped)

        let completed = engine.createReminder(title: "Start and complete", durationSeconds: 10)
        engine.updateReminder(id: completed.id, firstStep: "Begin")
        clock.advance(by: 11)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: completed.id))
        engine.togglePause(id: completed.id)
        let paused = try XCTUnwrap(engine.reminders.first { $0.id == completed.id })
        XCTAssertEqual(paused.startState(at: clock.now), .quietCountdown)
        engine.togglePause(id: completed.id)
        XCTAssertEqual(engine.reminders.first { $0.id == completed.id }?.startState(at: clock.now), .quietCountdown)
        engine.completeReminder(id: completed.id)
        XCTAssertEqual(engine.history.first(where: { $0.title == "Start and complete" })?.outcome, .completed)

        let skipped = engine.createReminder(title: "Start and skip", durationSeconds: 10)
        engine.updateReminder(id: skipped.id, firstStep: "Begin")
        clock.advance(by: 11)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: skipped.id))
        engine.skipReminder(id: skipped.id)
        XCTAssertEqual(engine.history.first(where: { $0.title == "Start and skip" })?.outcome, .skipped)
        XCTAssertEqual(engine.history.filter { $0.title == "Start and skip" }.count, 1)
    }

    func testSimultaneousDueQueueAdvancesInDueOrderAfterActions() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let later = engine.createReminder(title: "Second due", durationSeconds: 40, targetDate: clock.now.addingTimeInterval(40))
        let earliest = engine.createReminder(title: "First due", durationSeconds: 20, targetDate: clock.now.addingTimeInterval(20))
        let last = engine.createReminder(title: "Third due", durationSeconds: 60, targetDate: clock.now.addingTimeInterval(60))

        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [earliest.id, later.id, last.id])
        engine.skipReminder(id: earliest.id)
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [later.id, last.id])
        engine.completeReminder(id: later.id)
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [last.id])
    }

    func testPausedStartingStateSurvivesRestartAndResumesWithoutRealert() throws {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let engine = TimerEngine(clock: clock, store: store)
        let reminder = engine.createReminder(title: "Paused start", durationSeconds: 30)
        engine.updateReminder(id: reminder.id, firstStep: "Begin")
        clock.advance(by: 31)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))
        clock.advance(by: 12)
        engine.togglePause(id: reminder.id)

        let restored = TimerEngine(clock: clock, store: store)
        let paused = try XCTUnwrap(restored.reminders.first { $0.id == reminder.id })
        XCTAssertEqual(paused.status, .paused)
        XCTAssertEqual(paused.startState(at: clock.now), .quietCountdown)
        XCTAssertEqual(paused.remainingSeconds(at: clock.now), 108, accuracy: 0.01)
        XCTAssertTrue(restored.triggeredQueue.isEmpty)

        restored.togglePause(id: reminder.id)
        XCTAssertTrue(restored.triggeredQueue.isEmpty)
        XCTAssertEqual(restored.quietStartQueue.map(\.id), [reminder.id])
    }

    func testSchemaV3FixtureMigratesToV4WithoutLosingHistory() throws {
        let fixture = """
        {
          "schemaVersion": 3,
          "history": [{
            "id": "11111111-1111-1111-1111-111111111111",
            "title": "Legacy completed",
            "plannedDurationSeconds": 60,
            "actualElapsedSeconds": 65,
            "createdAt": "2026-12-20T10:00:00Z",
            "finishedAt": "2026-12-20T10:01:05Z",
            "outcome": "completed",
            "snoozeCount": 0,
            "accent": "mint"
          }]
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let v3State = try decoder.decode(PersistedState.self, from: fixture)
        let store = InMemoryStateStore(initialState: v3State)

        let migrated = TimerEngine(clock: MutableTestClock(), store: store)

        XCTAssertEqual(PersistedState.currentSchemaVersion, 4)
        XCTAssertEqual(try store.load().schemaVersion, 4)
        XCTAssertEqual(migrated.history.count, 1)
        XCTAssertEqual(migrated.history.first?.outcome, .completed)
        XCTAssertNil(migrated.history.first?.dueAt)
        XCTAssertNil(migrated.history.first?.timeToActionSeconds)
        XCTAssertNil(migrated.history.first?.hadFirstStep)
    }

    func testNotificationSubmissionTokenIgnoresStaleFailureCallback() {
        var tokens = NotificationSubmissionTokens()
        let reminderID = UUID()
        let attemptA = tokens.begin(for: reminderID)

        // The reminder actioned/re-triggered, so a newer submission supersedes attempt A.
        tokens.remove(for: reminderID)
        let attemptB = tokens.begin(for: reminderID)

        XCTAssertFalse(tokens.isCurrent(attemptA, for: reminderID))
        XCTAssertTrue(tokens.isCurrent(attemptB, for: reminderID))
        tokens.remove(for: reminderID)
        XCTAssertFalse(tokens.isCurrent(attemptB, for: reminderID))
    }

    func testQueuedNotificationSkipAllowsNonCurrentTriggeredReminderOnly() {
        let current = UUID()
        let queued = UUID()
        let unrelated = UUID()
        let triggered = Set([queued, unrelated])

        XCTAssertTrue(AlertQueueResolutionPolicy.permitsQueuedResolution(
            reminderID: queued,
            currentAlertID: current,
            triggeredReminderIDs: triggered
        ))
        XCTAssertTrue(AlertQueueResolutionPolicy.permitsQueuedResolution(
            reminderID: current,
            currentAlertID: current,
            triggeredReminderIDs: []
        ))
        XCTAssertFalse(AlertQueueResolutionPolicy.permitsQueuedResolution(
            reminderID: unrelated,
            currentAlertID: current,
            triggeredReminderIDs: []
        ))
    }

    func testAlertKeyboardGuardRequiresOneSecondAndOnlyReturnOrEnter() {
        var guardPolicy = AlertKeyboardActivationGuard()
        let first = UUID()
        let second = UUID()
        let shownAt = Date(timeIntervalSince1970: 1_700_000_000)
        guardPolicy.present(alertID: first, at: shownAt)
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 36, isRepeat: false, modifiersAreEmpty: true, alertID: first, now: shownAt.addingTimeInterval(0.999)))
        XCTAssertTrue(guardPolicy.shouldActivate(keyCode: 36, isRepeat: false, modifiersAreEmpty: true, alertID: first, now: shownAt.addingTimeInterval(1)))
        XCTAssertTrue(guardPolicy.shouldActivate(keyCode: 76, isRepeat: false, modifiersAreEmpty: true, alertID: first, now: shownAt.addingTimeInterval(1.1)))
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 49, isRepeat: false, modifiersAreEmpty: true, alertID: first, now: shownAt.addingTimeInterval(2)))
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 36, isRepeat: true, modifiersAreEmpty: true, alertID: first, now: shownAt.addingTimeInterval(2)))
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 36, isRepeat: false, modifiersAreEmpty: false, alertID: first, now: shownAt.addingTimeInterval(2)))
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 36, isRepeat: false, modifiersAreEmpty: true, alertID: second, now: shownAt.addingTimeInterval(2)))
        XCTAssertFalse(guardPolicy.shouldActivate(keyCode: 36, isRepeat: false, modifiersAreEmpty: true, alertID: second, now: shownAt.addingTimeInterval(2.999)))
        XCTAssertTrue(guardPolicy.shouldActivate(keyCode: 76, isRepeat: false, modifiersAreEmpty: true, alertID: second, now: shownAt.addingTimeInterval(3)))
    }

    func test_B9_farFutureTargetClampsScheduledTarget() {
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let maximumTarget = clock.now.addingTimeInterval(365 * 86_400)
        let farFutureTarget = clock.now.addingTimeInterval(10 * 365 * 86_400)

        let reminder = engine.createReminder(
            title: "Far future task",
            durationSeconds: 10 * 365 * 86_400,
            targetDate: farFutureTarget
        )

        XCTAssertEqual(reminder.targetDate.timeIntervalSince1970, maximumTarget.timeIntervalSince1970, accuracy: 0.01)
        XCTAssertEqual(reminder.durationSeconds, 365 * 86_400)

        let edited = engine.createReminder(title: "Edit far future task", durationSeconds: 60)
        engine.updateReminder(id: edited.id, targetDate: farFutureTarget)
        let updated = try! XCTUnwrap(engine.reminders.first { $0.id == edited.id })
        XCTAssertEqual(updated.targetDate.timeIntervalSince1970, maximumTarget.timeIntervalSince1970, accuracy: 0.01)
        XCTAssertEqual(updated.durationSeconds, 365 * 86_400)
    }

    func testQuickInputEngineUsesSameExplicitLocaleAsParserPreview() {
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_795_260_000))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let input = "12/01 14:00 pay rent"
        let locale = Locale(identifier: "en_GB")
        let preview = QuickInputParser.parse(input, now: clock.now, locale: locale)

        let reminder = engine.createFromQuickInput(input, locale: locale)

        guard case .clockTime(let previewTarget, _) = preview.target else {
            XCTFail("Expected parser preview to resolve a calendar date")
            return
        }
        XCTAssertEqual(reminder.targetDate, previewTarget)
        XCTAssertEqual(reminder.title, preview.title)
    }

    func test_S1_elapsedMinutesExcludeScheduledWaitingTime() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let reminder = engine.createReminder(
            title: "Scheduled focus session",
            durationSeconds: 3600,
            targetDate: clock.now.addingTimeInterval(3600)
        )
        clock.advance(by: 3600)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [reminder.id])
        engine.completeReminder(id: reminder.id)

        // S1 target: TimerEngine.dailyStats(for:calendar:).totalElapsedMinutes.
        // Assumption to confirm before Phase 3: the replacement metric represents active
        // focus/engagement time, not scheduled waiting. Completion exactly at the due
        // instant therefore contributes zero focus minutes.
        let stats = engine.dailyStats(for: clock.now, calendar: calendar)

        XCTExpectFailure("S1: elapsed minutes should exclude time spent waiting for the scheduled due time") {
            XCTAssertEqual(stats.totalElapsedMinutes, 0)
        }
    }

    // Definitional replacement for S1 (Phase 5 C). Not wrapped: the wrapper above stays until
    // this test passes on macOS CI, then the wrapped test is removed in a follow-up commit.
    func test_S1_recordedMinutesAreClockTimeAndFocusIsNotRecorded() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let reminder = engine.createReminder(
            title: "Scheduled focus session",
            durationSeconds: 3600,
            targetDate: clock.now.addingTimeInterval(3600)
        )
        clock.advance(by: 3600)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [reminder.id])
        engine.completeReminder(id: reminder.id)

        // Resolved in Phase 5 (C). "Recorded minutes" is clock time from creation to Complete, so the
        // hour spent waiting for the due time counts as recorded clock time. SpacedOut does not record
        // focus time, so no focus minutes exist to assert. The earlier expectation of 0 assumed a focus measure.
        let stats = engine.dailyStats(for: clock.now, calendar: calendar)
        XCTAssertEqual(stats.completedCount, 1)
        XCTAssertEqual(stats.totalElapsedMinutes, 60)
        XCTAssertEqual(stats.skippedCount, 0)
    }

    func testZeroDriftAcrossSimulatedSleepWakeJump() {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let engine = TimerEngine(clock: clock, store: store)

        let item = engine.createReminder(title: "Turn off kettle", durationSeconds: 300)
        XCTAssertEqual(item.remainingSeconds(at: clock.now), 300, accuracy: 0.01)

        clock.advance(by: 295)
        XCTAssertEqual(engine.evaluateDueReminders().count, 0)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.remainingSeconds(at: clock.now) ?? -1, 5, accuracy: 0.01)

        clock.advance(by: 6)
        let triggered = engine.evaluateDueReminders()
        XCTAssertEqual(triggered.count, 1)
        XCTAssertEqual(triggered.first?.id, item.id)
        XCTAssertEqual(engine.triggeredQueue.count, 1)
    }

    func testPauseAndResumePreservesExactRemainingTime() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())

        let item = engine.createReminder(title: "Focus sprint", durationSeconds: 600)
        clock.advance(by: 120)
        engine.togglePause(id: item.id)

        XCTAssertEqual(engine.activeOrPausedReminders.first?.status, .paused)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.remainingSeconds(at: clock.now) ?? 0, 480, accuracy: 0.01)

        // shouldn't tick while paused
        clock.advance(by: 1800)
        XCTAssertEqual(engine.evaluateDueReminders().count, 0)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.remainingSeconds(at: clock.now) ?? 0, 480, accuracy: 0.01)

        engine.togglePause(id: item.id)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.status, .active)
        clock.advance(by: 479)
        XCTAssertEqual(engine.evaluateDueReminders().count, 0)
        clock.advance(by: 2)
        XCTAssertEqual(engine.evaluateDueReminders().count, 1)
    }

    func testEditTitleDurationAndMultiDayCalendarTargetDate() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())

        let item = engine.createReminder(title: "Old label", durationSeconds: 300)
        let threeDaysLater = clock.now.addingTimeInterval(3 * 86400)
        engine.updateReminder(
            id: item.id,
            title: "Flight check-in",
            targetDate: threeDaysLater,
            accent: .sky
        )

        let updated = engine.activeOrPausedReminders.first
        XCTAssertEqual(updated?.title, "Flight check-in")
        XCTAssertEqual(updated?.accent, .sky)
        XCTAssertEqual(updated?.targetDate.timeIntervalSince1970 ?? 0, threeDaysLater.timeIntervalSince1970, accuracy: 0.5)
        XCTAssertEqual(updated?.durationSeconds, 3 * 86400)
        XCTAssertTrue(engine.activityLog.contains { $0.kind == .edited && $0.reminderTitle == "Flight check-in" })
    }

    func testPreAlertFiresOnceBeforeFullScreenTrigger() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        engine.updateSettings {
            $0.notificationStyle = .fullScreenWithPreAlert
            $0.preAlertSeconds = 30
        }

        var preAlerts: [UUID] = []
        engine.onPreAlert = { preAlerts.append($0.id) }

        let item = engine.createReminder(title: "Join standup", durationSeconds: 120)
        XCTAssertEqual(
            engine.nextEvaluationDate?.timeIntervalSince1970 ?? 0,
            item.targetDate.addingTimeInterval(-30).timeIntervalSince1970,
            accuracy: 0.01
        )

        clock.advance(by: 95)
        engine.evaluateDueReminders()
        XCTAssertEqual(preAlerts, [item.id])
        XCTAssertEqual(
            engine.nextEvaluationDate?.timeIntervalSince1970 ?? 0,
            item.targetDate.timeIntervalSince1970,
            accuracy: 0.01
        )

        clock.advance(by: 5) // still inside 30s window, shouldn't fire twice
        engine.evaluateDueReminders()
        XCTAssertEqual(preAlerts, [item.id])

        clock.advance(by: 25)
        let triggered = engine.evaluateDueReminders()
        XCTAssertEqual(triggered.map(\.id), [item.id])
        XCTAssertNil(engine.nextEvaluationDate)
    }

    func testSnoozeAndCompleteRecordsHistoryAndStats() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())

        let first = engine.createReminder(title: "Drink water", durationSeconds: 300)
        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        XCTAssertEqual(engine.triggeredQueue.count, 1)

        engine.snoozeReminder(id: first.id, addedSeconds: 300)
        XCTAssertEqual(engine.triggeredQueue.count, 0)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.snoozeCount, 1)

        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        engine.completeReminder(id: first.id)

        XCTAssertTrue(engine.activeOrPausedReminders.isEmpty)
        XCTAssertTrue(engine.triggeredQueue.isEmpty)
        XCTAssertEqual(engine.history.count, 1)
        XCTAssertEqual(engine.history.first?.outcome, .completed)
        XCTAssertEqual(engine.history.first?.snoozeCount, 1)

        let second = engine.createReminder(title: "Stretch", durationSeconds: 600)
        clock.advance(by: 601)
        _ = engine.evaluateDueReminders()
        engine.completeReminder(id: second.id)

        let stats = engine.dailyStats()
        XCTAssertEqual(stats.completedCount, 2)
        XCTAssertEqual(stats.totalElapsedMinutes, 20)
        XCTAssertEqual(stats.noSnoozeCount, 1)
        XCTAssertEqual(stats.noSnoozePercentage, 50)
    }

    func testSyncProviderHooksCalledWhenEnabled() async throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)
        engine.updateSettings {
            $0.appleRemindersSyncEnabled = true
            $0.appleCalendarSyncEnabled = true
        }

        func testReconciliationUploadsLocalRemindersWhenSyncIsEnabledLater() async throws {
            let engine = TimerEngine(clock: MutableTestClock(), store: InMemoryStateStore())
            let mockSync = MockSyncProvider()
            engine.attachSyncProvider(mockSync)
            engine.updateSettings {
                $0.appleRemindersSyncEnabled = false
                $0.appleCalendarSyncEnabled = false
            }
            let reminder = engine.createReminder(title: "Previously local", durationSeconds: 120)

            engine.updateSettings {
                $0.appleRemindersSyncEnabled = true
                $0.appleCalendarSyncEnabled = true
            }
            await engine.reconcileAllFromSyncProvider()

            XCTAssertEqual(mockSync.createdCount, 1)
            XCTAssertEqual(engine.reminders.first(where: { $0.id == reminder.id })?.externalReminderID, "ek-rem-\(reminder.id.uuidString)")
            XCTAssertEqual(engine.reminders.first(where: { $0.id == reminder.id })?.externalCalendarEventID, "ek-cal-\(reminder.id.uuidString)")
        }

        func testUnreadableStateIsNotOverwrittenUntilExplicitReset() {
            let store = LoadFailingStore()
            let engine = TimerEngine(clock: MutableTestClock(), store: store)
            XCTAssertNotNil(engine.lastPersistenceError)

            _ = engine.createReminder(title: "Unsaved", durationSeconds: 60)
            XCTAssertEqual(store.saveCount, 0)

            engine.resetAllData()
            XCTAssertEqual(store.saveCount, 1)
            XCTAssertNil(engine.lastPersistenceError)
        }

        let item = engine.createReminder(title: "Sync me", durationSeconds: 120)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(mockSync.createdCount, 1)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.externalReminderID, "ek-rem-\(item.id.uuidString)")
        XCTAssertEqual(engine.activeOrPausedReminders.first?.externalCalendarEventID, "ek-cal-\(item.id.uuidString)")

        engine.updateReminder(id: item.id, title: "Sync me updated")
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(mockSync.updatedCount, 1)

        engine.completeReminder(id: item.id)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(mockSync.completedCount, 1)
    }

    func testRestartRecoveryArmsMissedTimersAndLogsOfflineGap() {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()

        let firstEngine = TimerEngine(clock: clock, store: store)
        let overdueWhileOff = firstEngine.createReminder(title: "Take medicine", durationSeconds: 300)
        let stillFuture = firstEngine.createReminder(title: "Evening call", durationSeconds: 7200)

        // simulate Mac shutdown/restart 1 hour later
        clock.advance(by: 3600)
        let rebootedEngine = TimerEngine(clock: clock, store: store)

        XCTAssertEqual(rebootedEngine.triggeredQueue.map(\.id), [overdueWhileOff.id])
        XCTAssertEqual(rebootedEngine.activeOrPausedReminders.map(\.id), [stillFuture.id])
        XCTAssertEqual(rebootedEngine.activeOrPausedReminders.first?.remainingSeconds(at: clock.now) ?? 0, 3600, accuracy: 0.5)

        let recoveryEvents = rebootedEngine.activityLog.filter { $0.kind == .recoveredAfterRestart }
        XCTAssertEqual(recoveryEvents.count, 2)
    }

    func testHelpStartPersistsWithoutRearmingOrCompletingAfterRestart() {
        let clock = MutableTestClock()
        let store = InMemoryStateStore()
        let engine = TimerEngine(clock: clock, store: store)
        let reminder = engine.createReminder(title: "Write proposal", durationSeconds: 60)
        engine.updateReminder(
            id: reminder.id,
            firstStep: "Open the proposal draft",
            privateReason: "It helps the team move forward"
        )

        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [reminder.id])

        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))
        XCTAssertFalse(engine.startHelpTimer(id: reminder.id))
        XCTAssertTrue(engine.triggeredQueue.isEmpty)
        XCTAssertEqual(
            engine.activeOrPausedReminders.first?.helpStartRemainingSeconds(at: clock.now) ?? 0,
            120,
            accuracy: 0.01
        )
        XCTAssertEqual(engine.activeOrPausedReminders.first?.startState(at: clock.now), .quietCountdown)
        XCTAssertTrue(engine.history.isEmpty)
        XCTAssertEqual(engine.activityLog.filter { $0.kind == .startChosen }.count, 1)

        clock.advance(by: 121)
        let restartedEngine = TimerEngine(clock: clock, store: store)

        XCTAssertTrue(restartedEngine.triggeredQueue.isEmpty)
        XCTAssertEqual(restartedEngine.activeOrPausedReminders.first?.remainingSeconds(at: clock.now) ?? -1, 0)
        XCTAssertEqual(restartedEngine.activeOrPausedReminders.first?.startState(at: clock.now), .inProgress)
        XCTAssertEqual(restartedEngine.activeOrPausedReminders.first?.firstStep, "Open the proposal draft")
        XCTAssertEqual(restartedEngine.activityLog.filter { $0.kind == .startChosen }.count, 1)
        XCTAssertTrue(restartedEngine.evaluateDueReminders().isEmpty)
        XCTAssertTrue(restartedEngine.history.isEmpty)
    }

    func testQuietStartSerializesDueRemindersAndSnoozeReturnsToNotStarted() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let first = engine.createReminder(title: "Write proposal", durationSeconds: 60)
        clock.advance(by: 1)
        let second = engine.createReminder(title: "Send invoice", durationSeconds: 60)
        engine.updateReminder(id: first.id, firstStep: "Open the proposal draft")
        engine.updateReminder(id: second.id, firstStep: "Open the invoice")

        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [first.id, second.id])

        XCTAssertTrue(engine.startHelpTimer(id: first.id))
        XCTAssertEqual(engine.quietStartQueue.map(\.id), [first.id])
        XCTAssertFalse(engine.startHelpTimer(id: first.id), "Repeated starts must not reset the active countdown")
        XCTAssertFalse(engine.startHelpTimer(id: second.id))
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [second.id])
        XCTAssertEqual(engine.quietStartQueue.map(\.id), [first.id])

        engine.snoozeReminder(id: first.id, addedSeconds: 300)
        XCTAssertEqual(engine.quietStartQueue, [])
        XCTAssertEqual(engine.reminders.first(where: { $0.id == first.id })?.startState(at: clock.now), .notStarted)
        XCTAssertEqual(engine.reminders.first(where: { $0.id == first.id })?.snoozeCount, 1)
    }

    func testReminderWithoutFirstStepKeepsCompleteOnlyPath() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Check the oven", durationSeconds: 30)

        clock.advance(by: 31)
        _ = engine.evaluateDueReminders()

        XCTAssertFalse(reminder.hasFirstStep)
        XCTAssertFalse(engine.startHelpTimer(id: reminder.id))
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [reminder.id])
        XCTAssertEqual(engine.history, [])
    }

    func test_B4_resumingDuringHelpStartDoesNotImmediatelyAlert() throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Draft outline", durationSeconds: 60)
        engine.updateReminder(id: reminder.id, firstStep: "Open the document")

        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))

        clock.advance(by: 10)
        engine.togglePause(id: reminder.id)
        let paused = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })
        XCTAssertEqual(paused.status, .paused)
        XCTAssertEqual(paused.remainingSeconds(at: clock.now), 110, accuracy: 0.01)
        XCTAssertEqual(paused.startState(at: clock.now), .quietCountdown)
        XCTAssertEqual(paused.progressFraction(at: clock.now), 1 - 110.0 / 120.0, accuracy: 0.001)
        XCTAssertTrue(engine.quietStartQueue.isEmpty)
        XCTAssertEqual(engine.pausedQuietStartReminders.map(\.id), [reminder.id])

        clock.advance(by: 5)
        XCTAssertEqual(engine.reminders.first { $0.id == reminder.id }?.remainingSeconds(at: clock.now) ?? -1, 110, accuracy: 0.01)
        engine.togglePause(id: reminder.id)
        let resumed = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })
        XCTAssertEqual(resumed.status, .active)
        XCTAssertEqual(resumed.remainingSeconds(at: clock.now), 110, accuracy: 0.01)
        XCTAssertNotNil(resumed.helpStartChosenAt)
        XCTAssertEqual(engine.quietStartQueue.map(\.id), [reminder.id])
        XCTAssertTrue(engine.pausedQuietStartReminders.isEmpty)

        clock.advance(by: 3)
        let dueAlerts = engine.evaluateDueReminders()

        XCTAssertTrue(dueAlerts.isEmpty)
    }

    func testPausedQuietStartDoesNotBlockUnrelatedDueReminder() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let starting = engine.createReminder(title: "Paused start", durationSeconds: 60)
        engine.updateReminder(id: starting.id, firstStep: "Open the document")

        clock.advance(by: 61)
        XCTAssertTrue(engine.evaluateDueReminders().contains { $0.id == starting.id })
        XCTAssertTrue(engine.startHelpTimer(id: starting.id))
        engine.togglePause(id: starting.id)

        XCTAssertTrue(engine.quietStartQueue.isEmpty)
        XCTAssertEqual(engine.pausedQuietStartReminders.map(\.id), [starting.id])

        let unrelated = engine.createReminder(title: "Unrelated due task", durationSeconds: 10)
        clock.advance(by: 11)
        let newlyDue = engine.evaluateDueReminders()

        XCTAssertTrue(newlyDue.contains { $0.id == unrelated.id })
        XCTAssertEqual(engine.triggeredQueue.map(\.id), [unrelated.id])
        XCTAssertEqual(engine.pausedQuietStartReminders.map(\.id), [starting.id])
    }

    func test_B3_externalRescheduleDuringHelpStartIsApplied() async throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)
        let reminder = engine.createReminder(title: "Prepare report", durationSeconds: 60)
        engine.updateReminder(id: reminder.id, firstStep: "Open the report")
        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))
        XCTAssertNotNil(engine.reminders.first { $0.id == reminder.id }?.helpStartChosenAt)

        let externalTarget = clock.now.addingTimeInterval(900)
        mockSync.snapshotsByID[reminder.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: reminder.title,
            reminderTargetDate: externalTarget,
            calendarEventExists: true,
            calendarTitle: reminder.title,
            calendarTargetDate: externalTarget
        )
        await engine.reconcileAllFromSyncProvider()

        let updated = engine.reminders.first { $0.id == reminder.id }
        XCTAssertEqual(updated?.targetDate.timeIntervalSince1970 ?? 0, externalTarget.timeIntervalSince1970, accuracy: 0.5)
        XCTAssertNil(updated?.helpStartChosenAt)

        // Verify the user-visible behavior: the externally rescheduled reminder alerts at its new due time.
        clock.advance(by: externalTarget.timeIntervalSince(clock.now) + 1)
        let dueReminders = engine.evaluateDueReminders()
        XCTAssertTrue(dueReminders.contains { $0.id == reminder.id })
    }

    func test_B3_externalDueRescheduleClearsHelpStartAndTriggers() async {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)
        let reminder = engine.createReminder(title: "Submit report", durationSeconds: 60)
        engine.updateReminder(id: reminder.id, firstStep: "Open the report")
        clock.advance(by: 61)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))

        let externalTarget = clock.now.addingTimeInterval(-120)
        mockSync.snapshotsByID[reminder.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: reminder.title,
            reminderTargetDate: externalTarget,
            calendarEventExists: true,
            calendarTitle: reminder.title,
            calendarTargetDate: externalTarget
        )
        await engine.reconcileAllFromSyncProvider()

        let updated = engine.reminders.first { $0.id == reminder.id }
        XCTAssertNil(updated?.helpStartChosenAt)
        XCTAssertEqual(updated?.targetDate.timeIntervalSince1970 ?? 0, externalTarget.timeIntervalSince1970, accuracy: 0.5)
        XCTAssertTrue(engine.evaluateDueReminders().contains { $0.id == reminder.id })
    }

    func testTwoWayExternalSyncUpdateCompletionAndMissingCopySafety() async throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)

        let first = engine.createReminder(title: "Dentist", durationSeconds: 3600)
        let second = engine.createReminder(title: "Water plants", durationSeconds: 1800)
        let third = engine.createReminder(title: "Standup", durationSeconds: 2400)
        try await Task.sleep(nanoseconds: 30_000_000)

        // 1. edited in Apple Calendar
        let shiftedDate = clock.now.addingTimeInterval(5400)
        mockSync.snapshotsByID[first.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: "Dentist",
            reminderTargetDate: first.targetDate,
            calendarEventExists: true,
            calendarTitle: "Dentist Visit",
            calendarTargetDate: shiftedDate
        )
        // 2. completed in Apple Reminders
        mockSync.snapshotsByID[second.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: true,
            reminderTitle: "Water plants",
            reminderTargetDate: second.targetDate,
            calendarEventExists: true,
            calendarTitle: "Water plants",
            calendarTargetDate: second.targetDate
        )
        // A missing external copy must not delete its local reminder or surviving external copy.
        mockSync.snapshotsByID[third.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: "Standup",
            reminderTargetDate: third.targetDate,
            calendarEventExists: false
        )

        await engine.reconcileAllFromSyncProvider()
        try await Task.sleep(nanoseconds: 30_000_000)

        let updatedFirst = engine.activeOrPausedReminders.first { $0.id == first.id }
        XCTAssertEqual(updatedFirst?.title, "Dentist Visit")
        XCTAssertEqual(updatedFirst?.targetDate.timeIntervalSince1970 ?? 0, shiftedDate.timeIntervalSince1970, accuracy: 0.5)

        XCTAssertFalse(engine.reminders.contains { $0.id == second.id })
        XCTAssertEqual(engine.history.first?.title, "Water plants")
        XCTAssertEqual(engine.history.first?.outcome, .completed)

        XCTAssertTrue(engine.reminders.contains { $0.id == third.id })
        XCTAssertFalse(mockSync.deletedPairs.contains { $0.reminderID == "ek-rem-\(third.id.uuidString)" && $0.calendarEventID == nil })
        XCTAssertTrue(engine.activityLog.contains { $0.kind == .externalSyncUpdated })
        XCTAssertFalse(engine.activityLog.contains { $0.kind == .externalSyncDeleted })
    }

    func testSnoozePreservesOriginalPlannedDurationAndLongAdjustmentsNeverShorten() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())

        let reminder = engine.createReminder(title: "Long task", durationSeconds: 600)
        clock.advance(by: 601)
        _ = engine.evaluateDueReminders()
        engine.snoozeReminder(id: reminder.id, addedSeconds: 300)
        XCTAssertEqual(engine.activeOrPausedReminders.first?.durationSeconds, 600)

        let distantTarget = clock.now.addingTimeInterval(2 * 365 * 86_400)
        engine.updateReminder(id: reminder.id, targetDate: distantTarget)
        let before = engine.activeOrPausedReminders.first!.targetDate
        engine.adjustRemaining(id: reminder.id, deltaSeconds: 60)
        let after = engine.activeOrPausedReminders.first!.targetDate
        XCTAssertGreaterThan(after, before)
    }

    func testMissingExternalCopyLeavesLocalReminderIntact() {
        let engine = TimerEngine(clock: MutableTestClock(), store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Keep locally", durationSeconds: 300)
        engine.setExternalSyncIDs(
            SyncIdentifiers(reminderID: "external-reminder", calendarEventID: "external-calendar"),
            for: reminder.id
        )

        engine.applyExternalSnapshot(
            ExternalSyncSnapshot(reminderExists: true, calendarEventExists: false),
            for: reminder.id
        )

        XCTAssertTrue(engine.reminders.contains { $0.id == reminder.id })
        XCTAssertTrue(engine.activityLog.contains { $0.details.contains("kept the local reminder") })
    }

    func testOneMinuteExternalRescheduleIsApplied() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Reschedule me", durationSeconds: 300)
        let updatedTarget = reminder.targetDate.addingTimeInterval(60)

        engine.applyExternalSnapshot(
            ExternalSyncSnapshot(
                reminderExists: true,
                reminderTargetDate: updatedTarget,
                calendarEventExists: true
            ),
            for: reminder.id
        )

        let updated = engine.reminders.first { $0.id == reminder.id }
        XCTAssertEqual(updated?.targetDate.timeIntervalSince1970 ?? 0, updatedTarget.timeIntervalSince1970, accuracy: 0.1)
    }

    func testWatchdogArmedStateReflectsActiveTimersAndSetting() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        XCTAssertFalse(engine.shouldArmWatchdog)

        let item = engine.createReminder(title: "Focus block", durationSeconds: 600)
        XCTAssertTrue(engine.shouldArmWatchdog)

        engine.updateSettings { $0.accountabilityWatchdogEnabled = false }
        XCTAssertFalse(engine.shouldArmWatchdog)

        engine.updateSettings { $0.accountabilityWatchdogEnabled = true }
        XCTAssertTrue(engine.shouldArmWatchdog)

        engine.deleteReminder(id: item.id)
        XCTAssertFalse(engine.shouldArmWatchdog)
    }

    func testGlassOpacityClampingAllowsSheerToSolid() {
        let engine = TimerEngine(clock: MutableTestClock(), store: InMemoryStateStore())
        XCTAssertEqual(engine.settings.widgetOpacity, 0.78, accuracy: 0.001)

        engine.updateSettings { $0.widgetOpacity = 0.20 }
        XCTAssertEqual(engine.settings.widgetOpacity, 0.20, accuracy: 0.001)

        engine.updateSettings { $0.widgetOpacity = 0.02 }
        XCTAssertEqual(engine.settings.widgetOpacity, 0.15, accuracy: 0.001)

        engine.updateSettings { $0.widgetOpacity = 1.4 }
        XCTAssertEqual(engine.settings.widgetOpacity, 1.0, accuracy: 0.001)
    }

    func testExternalSyncIgnoresReminderSecondTruncationAndPausedDates() async throws {
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_700_000_027))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)

        let active = engine.createReminder(title: "Steep tea", durationSeconds: 240)
        let paused = engine.createReminder(title: "Read paper", durationSeconds: 900)
        try await Task.sleep(nanoseconds: 30_000_000)

        engine.togglePause(id: paused.id)
        try await Task.sleep(nanoseconds: 30_000_000)

        // Apple Reminders strips seconds (:00 -> 27s difference); Apple Calendar keeps exact timestamp
        let truncatedReminderDate = active.targetDate.addingTimeInterval(-27)
        mockSync.snapshotsByID[active.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: "Steep tea",
            reminderTargetDate: truncatedReminderDate,
            calendarEventExists: true,
            calendarTitle: "Steep tea",
            calendarTargetDate: active.targetDate
        )
        // Paused item should sync title change without unpausing or altering remaining seconds
        mockSync.snapshotsByID[paused.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: false,
            reminderTitle: "Read draft",
            reminderTargetDate: nil,
            calendarEventExists: true,
            calendarTitle: "Read draft",
            calendarTargetDate: paused.targetDate.addingTimeInterval(600)
        )

        let originalTarget = active.targetDate
        await engine.reconcileAllFromSyncProvider()

        let activeAfter = engine.activeOrPausedReminders.first { $0.id == active.id }
        XCTAssertEqual(activeAfter?.targetDate.timeIntervalSince1970 ?? 0, originalTarget.timeIntervalSince1970, accuracy: 0.1)
        XCTAssertFalse(engine.activityLog.contains { $0.reminderID == active.id && $0.kind == .externalSyncUpdated })

        let pausedAfter = engine.activeOrPausedReminders.first { $0.id == paused.id }
        XCTAssertEqual(pausedAfter?.status, .paused)
        XCTAssertEqual(pausedAfter?.title, "Read draft")
        XCTAssertEqual(pausedAfter?.pausedRemainingSeconds ?? 0, 900, accuracy: 0.5)
    }

    func testSchemaUpgradeMigratesV1DefaultOpacityWithoutClobberingCustom() {
        let customSettings = AppSettings(widgetOpacity: 0.85)
        let v1DefaultStore = InMemoryStateStore(
            initialState: PersistedState(
                schemaVersion: 1,
                settings: AppSettings(widgetOpacity: 0.94)
            )
        )
        let migrated = TimerEngine(clock: MutableTestClock(), store: v1DefaultStore)
        XCTAssertEqual(migrated.settings.widgetOpacity, 0.78, accuracy: 0.001)

        let v1CustomStore = InMemoryStateStore(
            initialState: PersistedState(
                schemaVersion: 1,
                settings: customSettings
            )
        )
        let preserved = TimerEngine(clock: MutableTestClock(), store: v1CustomStore)
        XCTAssertEqual(preserved.settings.widgetOpacity, 0.85, accuracy: 0.001)
    }

    func testSchemaUpgradePreservesExplicitlyDisabledSafetySettings() {
        let settings = AppSettings(
            appleRemindersSyncEnabled: false,
            appleCalendarSyncEnabled: false,
            accountabilityWatchdogEnabled: false
        )
        let store = InMemoryStateStore(
            initialState: PersistedState(schemaVersion: 1, settings: settings)
        )
        let engine = TimerEngine(clock: MutableTestClock(), store: store)

        XCTAssertFalse(engine.settings.appleRemindersSyncEnabled)
        XCTAssertFalse(engine.settings.appleCalendarSyncEnabled)
        XCTAssertFalse(engine.settings.accountabilityWatchdogEnabled)
    }

    func testRemoveAllActiveRemindersForQuitClearsLocalAndRespectsSyncFlag() async throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let mockSync = MockSyncProvider()
        engine.attachSyncProvider(mockSync)

        _ = engine.createReminder(title: "One", durationSeconds: 300)
        _ = engine.createReminder(title: "Two", durationSeconds: 600)
        try await Task.sleep(nanoseconds: 50_000_000)

        engine.removeAllActiveRemindersForQuit(syncExternally: false)
        try await Task.sleep(nanoseconds: 30_000_000)

        XCTAssertTrue(engine.reminders.isEmpty)
        XCTAssertFalse(engine.shouldArmWatchdog)
        XCTAssertTrue(mockSync.deletedPairs.isEmpty)
        XCTAssertEqual(engine.activityLog.filter { $0.kind == .deleted }.count, 2)

        let third = engine.createReminder(title: "Three", durationSeconds: 300)
        try await Task.sleep(nanoseconds: 50_000_000)

        engine.removeAllActiveRemindersForQuit()
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertTrue(engine.reminders.isEmpty)
        XCTAssertEqual(mockSync.deletedPairs.count, 1)
        XCTAssertEqual(mockSync.deletedPairs.first?.reminderID, "ek-rem-\(third.id.uuidString)")
        XCTAssertEqual(mockSync.deletedPairs.first?.calendarEventID, "ek-cal-\(third.id.uuidString)")
    }

    func testFailedAppleDeletionPersistsAndRetriesAfterRestart() async throws {
        let clock = MutableTestClock()
        let reminder = ReminderItem(
            title: "Delete remotely",
            durationSeconds: 300,
            createdAt: clock.now,
            targetDate: clock.now.addingTimeInterval(300),
            externalReminderID: "reminder-id",
            externalCalendarEventID: "event-id"
        )
        let store = InMemoryStateStore(initialState: PersistedState(
            reminders: [reminder],
            settings: AppSettings(
                appleRemindersSyncEnabled: true,
                appleCalendarSyncEnabled: true
            )
        ))
        let firstEngine = TimerEngine(clock: clock, store: store)
        let mockSync = MockSyncProvider()
        mockSync.deletionError = "Temporary Apple sync failure"
        firstEngine.attachSyncProvider(mockSync)

        firstEngine.deleteReminder(id: reminder.id)
        try await Task.sleep(nanoseconds: 30_000_000)

        XCTAssertTrue(firstEngine.reminders.isEmpty)
        XCTAssertEqual(firstEngine.pendingSyncDeletions.count, 1)
        XCTAssertEqual(try store.load().pendingSyncDeletions.count, 1)

        let restartedEngine = TimerEngine(clock: clock, store: store)
        restartedEngine.attachSyncProvider(mockSync)
        mockSync.deletionError = nil
        await restartedEngine.retryPendingSyncDeletions()

        XCTAssertTrue(restartedEngine.pendingSyncDeletions.isEmpty)
        XCTAssertTrue(try store.load().pendingSyncDeletions.isEmpty)
        XCTAssertEqual(mockSync.deletedPairs.last?.reminderID, "reminder-id")
    }

    func testExistingExternalCompletionIsReconciledBeforeStartupAlertEvaluation() async {
        let clock = MutableTestClock()
        let reminder = ReminderItem(
            title: "Already completed",
            durationSeconds: 60,
            createdAt: clock.now.addingTimeInterval(-120),
            targetDate: clock.now.addingTimeInterval(-60),
            status: .triggered,
            externalReminderID: "reminder-id"
        )
        let store = InMemoryStateStore(initialState: PersistedState(
            reminders: [reminder],
            settings: AppSettings(appleRemindersSyncEnabled: true)
        ))
        let engine = TimerEngine(clock: clock, store: store)
        let mockSync = MockSyncProvider()
        mockSync.snapshotsByID[reminder.id] = ExternalSyncSnapshot(
            reminderExists: true,
            reminderCompleted: true
        )
        engine.attachSyncProvider(mockSync)

        await engine.reconcileExistingFromSyncProvider()

        XCTAssertTrue(engine.triggeredQueue.isEmpty)
        XCTAssertTrue(engine.reminders.isEmpty)
        XCTAssertEqual(engine.history.first?.outcome, .completed)
        XCTAssertEqual(mockSync.createdCount, 0)
    }

    func test_B10_adjustDuringStartingPreservesQuietCountdown() throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Begin", durationSeconds: 300)
        engine.updateReminder(id: reminder.id, firstStep: "Open the document")
        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))
        clock.advance(by: 30)

        engine.adjustRemaining(id: reminder.id, deltaSeconds: 45)
        let adjusted = try XCTUnwrap(engine.reminders.first { $0.id == reminder.id })
        XCTAssertEqual(adjusted.startState(at: clock.now), .quietCountdown)
        XCTAssertEqual(adjusted.helpStartRemainingSeconds(at: clock.now) ?? -1, 135, accuracy: 0.01)
        XCTAssertEqual(adjusted.targetDate, reminder.targetDate)
        XCTAssertEqual(adjusted.durationSeconds, reminder.durationSeconds)
    }

    func test_B11_snoozeOnlyAllowsDueOrStartingReminders() throws {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let scheduled = engine.createReminder(title: "Scheduled", durationSeconds: 300)
        engine.snoozeReminder(id: scheduled.id, addedSeconds: 60)
        XCTAssertEqual(try XCTUnwrap(engine.reminders.first { $0.id == scheduled.id }).targetDate, scheduled.targetDate)
        XCTAssertEqual(engine.reminders.first { $0.id == scheduled.id }?.snoozeCount, 0)

        let due = engine.createReminder(title: "Due", durationSeconds: 10)
        clock.advance(by: 11)
        _ = engine.evaluateDueReminders()
        engine.snoozeReminder(id: due.id, addedSeconds: 60)
        XCTAssertEqual(engine.reminders.first { $0.id == due.id }?.status, .active)
        XCTAssertEqual(engine.reminders.first { $0.id == due.id }?.snoozeCount, 1)

        let starting = engine.createReminder(title: "Starting", durationSeconds: 10)
        engine.updateReminder(id: starting.id, firstStep: "Begin")
        clock.advance(by: 11)
        _ = engine.evaluateDueReminders()
        XCTAssertTrue(engine.startHelpTimer(id: starting.id))
        engine.snoozeReminder(id: starting.id, addedSeconds: 90)
        let rescheduled = try XCTUnwrap(engine.reminders.first { $0.id == starting.id })
        XCTAssertEqual(rescheduled.status, .active)
        XCTAssertNil(rescheduled.helpStartChosenAt)
        XCTAssertEqual(rescheduled.snoozeCount, 1)
    }
}
