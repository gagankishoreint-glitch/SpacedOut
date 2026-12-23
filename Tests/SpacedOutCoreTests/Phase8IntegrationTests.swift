
import XCTest
@testable import SpacedOutCore

/// Phase 8 cross-phase integration tests. Each test crosses a boundary between phases (persistence, retention,
/// export, insights, outcome wording). Per-phase behavior is covered by the Phase 1–7 test files.
/// Every fixture is synthetic and deterministic. Source-level only: not compiled or run in this session.
final class Phase8IntegrationTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("spacedout-phase8-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var stateURL: URL { directory.appendingPathComponent("state.json") }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private func backupNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("state.corrupt.") }
            .sorted()
    }

    private func result(_ report: AdaptiveInsightsReport, _ category: InsightCategory) -> InsightResult? {
        for evaluation in report.evaluations {
            if case let .shown(shown) = evaluation, shown.category == category {
                return shown
            }
        }
        return nil
    }

    private func historyEntry(
        title: String = "Synthetic",
        daysBefore reference: Date,
        daysAgo: Double,
        elapsed: Int = 600,
        outcome: HistoryOutcome = .completed
    ) -> HistoryEntry {
        let finished = reference.addingTimeInterval(-daysAgo * 86_400)
        return HistoryEntry(
            title: title,
            plannedDurationSeconds: 900,
            actualElapsedSeconds: elapsed,
            createdAt: finished.addingTimeInterval(-Double(elapsed)),
            finishedAt: finished,
            outcome: outcome,
            snoozeCount: 0
        )
    }

    // MARK: A. Damaged-file backup retention (pure policy)

    func test_policyKeepsTheNewestFiveBackupsByEpoch() {
        let names = (1...7).map { "state.corrupt.\($0 * 100).json" }

        let pruned = RecoveryBackupPolicy.namesToPrune(names)

        XCTAssertEqual(Set(pruned), ["state.corrupt.100.json", "state.corrupt.200.json"])
        XCTAssertEqual(pruned.count, 2)
    }

    func test_policyNeverTouchesFilesItDoesNotOwn() {
        let names = [
            "state.json",
            "notes.txt",
            "state.corrupt.notanumber.json",
            "state.corrupt.5.json.bak",
            "state.corrupt.1.json"
        ]

        XCTAssertEqual(RecoveryBackupPolicy.namesToPrune(names, keep: 0), ["state.corrupt.1.json"])
    }

    func test_policyTieBreaksSameEpochDeterministically() {
        let names = ["state.corrupt.900.json", "state.corrupt.900.aaaaaaaa.json", "state.corrupt.900.bbbbbbbb.json"]

        let pruned = RecoveryBackupPolicy.namesToPrune(names, keep: 1)

        // Same epoch sorts by name, descending: "…900.json" > "…900.bbbbbbbb.json" > "…900.aaaaaaaa.json".
        XCTAssertEqual(Set(pruned), ["state.corrupt.900.aaaaaaaa.json", "state.corrupt.900.bbbbbbbb.json"])
    }

    func test_backupNameAddsAUniqueSuffixWhenTheEpochIsTaken() {
        XCTAssertEqual(
            RecoveryBackupPolicy.backupName(epoch: 42, existing: [], uniqueSuffix: "abc"),
            "state.corrupt.42.json"
        )
        XCTAssertEqual(
            RecoveryBackupPolicy.backupName(epoch: 42, existing: ["state.corrupt.42.json"], uniqueSuffix: "abc"),
            "state.corrupt.42.abc.json"
        )
        XCTAssertEqual(RecoveryBackupPolicy.epoch(of: "state.corrupt.42.abc.json"), 42)
    }

    // MARK: A. Damaged-file backup retention (store)

    func test_repeatedFailedLoadsOfTheSameDamagedBytesKeepOneBackup() throws {
        let box = TimeBox(1_000)
        let store = AtomicJSONStore(fileURL: stateURL, now: { Date(timeIntervalSince1970: box.seconds) })
        try Data("{ damaged".utf8).write(to: stateURL)

        for _ in 0..<4 {
            box.seconds += 60
            XCTAssertThrowsError(try store.load())
        }

        XCTAssertEqual(try backupNames(), ["state.corrupt.1060.json"], "first failure was at 1060, later ones add nothing")
    }

    func test_distinctDamagedPayloadsAreBoundedToTheNewestFive() throws {
        let box = TimeBox(1_000)
        let store = AtomicJSONStore(fileURL: stateURL, now: { Date(timeIntervalSince1970: box.seconds) })

        for index in 0..<7 {
            box.seconds += 60
            try Data("damaged \(index)".utf8).write(to: stateURL)
            XCTAssertThrowsError(try store.load())
        }

        // Epochs written: 1060, 1120, ... 1420. The newest five are 1180 through 1420.
        XCTAssertEqual(try backupNames(), [1180, 1240, 1300, 1360, 1420].map { "state.corrupt.\($0).json" })
    }

    func test_sameSecondDifferentPayloadsGetDistinctBackups() throws {
        let box = TimeBox(2_000)
        let store = AtomicJSONStore(fileURL: stateURL, now: { Date(timeIntervalSince1970: box.seconds) })

        try Data("first damage".utf8).write(to: stateURL)
        XCTAssertThrowsError(try store.load())
        try Data("second damage".utf8).write(to: stateURL)
        XCTAssertThrowsError(try store.load())

        let names = try backupNames()
        XCTAssertEqual(names.count, 2, "two payloads in the same second must not overwrite each other")
        XCTAssertTrue(names.contains("state.corrupt.2000.json"))
    }

    func test_validFileCreatesNoBackup() throws {
        let store = AtomicJSONStore(fileURL: stateURL)
        try store.save(PersistedState())

        _ = try store.load()

        XCTAssertEqual(try backupNames(), [])
    }

    func test_resetRemovesOwnedBackupsAndLeavesUnrelatedFiles() throws {
        let store = AtomicJSONStore(fileURL: stateURL)
        try Data("damaged".utf8).write(to: stateURL)
        XCTAssertThrowsError(try store.load())
        try Data("keep me".utf8).write(to: directory.appendingPathComponent("notes.txt"))
        XCTAssertEqual(try backupNames().count, 1)

        store.removeRecoveryBackups()

        XCTAssertEqual(try backupNames(), [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("notes.txt").path))
    }

    // MARK: B. Titles and excluded content in exports and logs

    @MainActor
    func test_renamingAReminderLogsTheChangeWithoutEitherTitle() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let item = engine.createReminder(title: "Quarterly tax filing", durationSeconds: 600)

        engine.updateReminder(id: item.id, title: "Annual audit")

        let edits = engine.activityLog.filter { $0.kind == .edited }
        XCTAssertEqual(edits.count, 1)
        XCTAssertEqual(edits.first?.details, "title changed")

        let omitted = engine.exportActivityLogText(includeTitles: false)
        XCTAssertFalse(omitted.contains("Quarterly tax filing"))
        XCTAssertFalse(omitted.contains("Annual audit"))
    }

    @MainActor
    func test_historicalTitleChangeNoteIsRedactedOnExportAndStoredTextIsUnchanged() {
        let legacy = ActivityLogEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            kind: .edited,
            reminderID: UUID(),
            reminderTitle: "Renewal",
            details: "title 'Secret legal matter' -> 'Renewal'; scheduled for tomorrow"
        )
        let engine = TimerEngine(
            clock: MutableTestClock(),
            store: InMemoryStateStore(initialState: PersistedState(activityLog: [legacy]))
        )

        let omitted = engine.exportActivityLogText(includeTitles: false)

        XCTAssertFalse(omitted.contains("Secret legal matter"))
        XCTAssertEqual(engine.activityLog.first?.details, legacy.details)
    }

    @MainActor
    func test_privateReasonAndFirstStepNeverReachAnyExport() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let open = engine.createReminder(title: "Open item", durationSeconds: 3600)
        engine.updateReminder(id: open.id, firstStep: "Find card SECRETSTEP", privateReason: "Because SECRETREASON")

        let done = engine.createReminder(title: "Done item", durationSeconds: 300)
        engine.updateReminder(id: done.id, firstStep: "Open app SECRETSTEP", privateReason: "Because SECRETREASON")
        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        engine.completeReminder(id: done.id)

        let exports = [
            ICSExporter.export(reminders: engine.reminders, history: engine.history, now: clock.now, includeTitles: true),
            ICSExporter.export(reminders: engine.reminders, history: engine.history, now: clock.now, includeTitles: false),
            engine.exportActivityLogText(includeTitles: true),
            engine.exportActivityLogText(includeTitles: false)
        ]
        for export in exports {
            XCTAssertFalse(export.contains("SECRETSTEP"))
            XCTAssertFalse(export.contains("SECRETREASON"))
        }
    }

    // MARK: C. Migration of an older persisted file (real store, real engine)

    @MainActor
    func test_olderFixtureFileLoadsWithoutLosingOutcomesOrCreatingBackups() throws {
        let fixture = """
        {
          "schemaVersion": 2,
          "reminders": [
            {"id": "6F1C2B3D-1111-4A5B-8C9D-0E1F2A3B4C5D", "title": "Pay rent",
             "createdAt": "2026-12-19T09:00:00Z", "targetDate": "2026-12-25T09:00:00Z", "status": "active"}
          ],
          "history": [
            {"title": "Water", "createdAt": "2026-12-20T10:00:00Z",
             "finishedAt": "2026-12-20T10:05:30Z", "outcome": "skipped"},
            {"title": "Stretch", "createdAt": "2026-12-21T10:00:00Z",
             "finishedAt": "2026-12-21T10:10:00Z", "outcome": "dismissed", "snoozeCount": 1}
          ],
          "activityLog": [
            {"timestamp": "2026-12-20T10:05:30Z", "kind": "skipped", "reminderTitle": "Water",
             "details": "Skipped without completing"},
            {"timestamp": "2026-12-21T10:01:00Z", "kind": "edited", "reminderTitle": "Stretch",
             "details": "title 'Stretch slowly' -> 'Stretch'"}
          ],
          "settings": {}
        }
        """
        try Data(fixture.utf8).write(to: stateURL)
        let clock = MutableTestClock(date("2026-12-21T12:00:00Z"))
        let store = AtomicJSONStore(fileURL: stateURL)

        let engine = TimerEngine(clock: clock, store: store)

        XCTAssertEqual(engine.reminders.map(\.title), ["Pay rent"])
        XCTAssertEqual(engine.history.map(\.outcome), [.dismissed, .skipped], "historical outcomes are kept, never guessed")
        XCTAssertEqual(engine.history.map(\.title), ["Stretch", "Water"])
        XCTAssertEqual(engine.history.last?.actualElapsedSeconds, 330)
        XCTAssertNil(engine.history.last?.timeToActionSeconds)
        XCTAssertEqual(engine.settings.dataRetention, .keepForever)
        XCTAssertEqual(try backupNames(), [], "a valid older file must not create a damaged-file backup")

        let ics = ICSExporter.export(reminders: engine.reminders, history: engine.history, now: clock.now, includeTitles: true)
        XCTAssertTrue(ics.contains("[Skipped] Water"))
        XCTAssertTrue(ics.contains("[Dismissed] Stretch"))

        let omitted = engine.exportActivityLogText(includeTitles: false)
        XCTAssertFalse(omitted.contains("Stretch slowly"))
    }

    // MARK: D. Retention feeding Insights and exports

    @MainActor
    func test_shorteningRetentionRemovesHistoryAndInsightsFollow() {
        let clock = MutableTestClock(date("2027-01-15T08:00:00Z"))
        let reference = clock.now
        // Days ago: 1, 11, 21, 31, ... 111. A 30-day limit keeps the first three.
        let history = (0..<12).map { index in
            historyEntry(daysBefore: reference, daysAgo: Double(index * 10 + 1))
        }
        let staleLog = ActivityLogEntry(
            timestamp: reference.addingTimeInterval(-45 * 86_400),
            kind: .created,
            reminderID: UUID(),
            reminderTitle: "Stale",
            details: "Created"
        )
        let engine = TimerEngine(
            clock: clock,
            store: InMemoryStateStore(initialState: PersistedState(history: history, activityLog: [staleLog]))
        )
        XCTAssertEqual(engine.history.count, 12)

        engine.updateSettings { $0.dataRetention = .days30 }

        XCTAssertEqual(engine.history.count, 3)
        XCTAssertEqual(engine.activityLog.count, 0, "the 45-day-old log event is removed with the same limit")

        let report = engine.adaptiveInsights(window: .last90Days, calendar: utc)
        XCTAssertEqual(report.coverage.effectiveDays, 30)
        XCTAssertTrue(report.coverage.limitedByRetention)
        XCTAssertEqual(report.coverage.entriesInWindow, 3, "insights never see entries retention has removed")
        XCTAssertNil(result(report, .outcomeDistribution), "three reminders is below the five-reminder sample")
    }

    // MARK: E. Completion, recorded time, and response wording

    @MainActor
    func test_completionTimeAgreesAcrossHistoryDailyStatsAndInsights() {
        let clock = MutableTestClock(date("2027-01-15T08:00:00Z"))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())

        for index in 0..<5 {
            let reminder = engine.createReminder(
                title: "Hour \(index)",
                durationSeconds: 3600,
                targetDate: clock.now.addingTimeInterval(3600)
            )
            clock.advance(by: 3600)
            _ = engine.evaluateDueReminders()
            engine.completeReminder(id: reminder.id)
        }

        XCTAssertEqual(engine.history.map(\.actualElapsedSeconds), [Int](repeating: 3600, count: 5))
        XCTAssertEqual(engine.dailyStats(for: clock.now, calendar: utc).totalElapsedMinutes, 300)
        let clockValue = result(engine.adaptiveInsights(calendar: utc), .recordedClockTime)?.value
        XCTAssertEqual(clockValue, "60m", "clock time is reported the same way everywhere, and never as focus")
    }

    @MainActor
    func test_snoozeCountsAsTheFirstResponseAndIsWordedAsSuch() {
        let clock = MutableTestClock(date("2027-01-15T08:00:00Z"))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Stretch", durationSeconds: 300)
        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        _ = engine.recordNotificationSubmission(for: reminder.id)

        clock.advance(by: 10)
        engine.snoozeReminder(id: reminder.id, addedSeconds: 300)
        engine.completeReminder(id: reminder.id)

        XCTAssertEqual(engine.history.first?.timeToActionSeconds, 10, "Not now is a recorded first response")
        XCTAssertEqual(engine.history.first?.snoozeCount, 1)

        let wording = AdaptiveInsights.report(
            history: (1...5).map { day in
                HistoryEntry(
                    title: "Synthetic",
                    plannedDurationSeconds: 900,
                    actualElapsedSeconds: 600,
                    createdAt: clock.now.addingTimeInterval(-Double(day) * 86_400 - 600),
                    finishedAt: clock.now.addingTimeInterval(-Double(day) * 86_400),
                    outcome: .completed,
                    snoozeCount: 0,
                    timeToActionSeconds: 30
                )
            },
            now: clock.now,
            window: .last30Days,
            retention: .keepForever,
            defaultDurationMinutes: 15,
            calendar: utc
        )
        let response = result(wording, .responseTiming)
        XCTAssertEqual(response?.title, "Time to first response")
        XCTAssertTrue(response?.explanation.contains("Not now") == true)
        XCTAssertTrue(response?.explanation.contains("not a start time") == true)
    }

    // MARK: F. Outcome labels across History, exports, and the activity log

    func test_outcomeLabelsAreTheSameInExportsAndTheActivityLog() {
        XCTAssertEqual(HistoryOutcome.allCases.map(\.label).sorted(), ["Completed", "Dismissed", "Skipped"])
        for outcome in HistoryOutcome.allCases {
            XCTAssertEqual(ICSExporter.statusTag(for: outcome), outcome.label)
        }
        XCTAssertEqual(ActivityEventKind.completed.label, HistoryOutcome.completed.label)
        XCTAssertEqual(ActivityEventKind.skipped.label, HistoryOutcome.skipped.label)
        XCTAssertEqual(ActivityEventKind.dismissed.label, HistoryOutcome.dismissed.label)
    }
}

/// Mutable clock value for store tests that need to advance the backup timestamp. Used only on one thread.
private final class TimeBox: @unchecked Sendable {
    var seconds: Double

    init(_ seconds: Double) {
        self.seconds = seconds
    }
}
