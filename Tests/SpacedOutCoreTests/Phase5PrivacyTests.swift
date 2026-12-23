import XCTest
@testable import SpacedOutCore

/// Phase 5 deterministic tests: export title policy, retention, deletion, migration, and metric definitions.
/// Source-level only. These have not been compiled or run in this session.
final class Phase5PrivacyTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func historyEntry(
        title: String,
        outcome: HistoryOutcome,
        actual: Int,
        finishedAt: Date,
        snoozes: Int = 0
    ) -> HistoryEntry {
        HistoryEntry(
            title: title,
            plannedDurationSeconds: max(1, actual),
            actualElapsedSeconds: actual,
            createdAt: finishedAt.addingTimeInterval(-TimeInterval(actual)),
            finishedAt: finishedAt,
            outcome: outcome,
            snoozeCount: snoozes
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    // MARK: Export title policy and ICS status (B, C)

    func test_icsLabelsSkippedEntriesAsSkippedNotDismissed() {
        let skipped = historyEntry(title: "Stretch", outcome: .skipped, actual: 120, finishedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let ics = ICSExporter.export(reminders: [], history: [skipped], now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertTrue(ics.contains("SUMMARY:[Skipped] Stretch"))
        XCTAssertFalse(ics.contains("[Dismissed]"))
        XCTAssertFalse(ics.contains("[Completed]"))
    }

    func test_icsLabelsEachOutcomeDistinctly() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let entries = [
            historyEntry(title: "A", outcome: .completed, actual: 60, finishedAt: now),
            historyEntry(title: "B", outcome: .skipped, actual: 60, finishedAt: now),
            historyEntry(title: "C", outcome: .dismissed, actual: 60, finishedAt: now)
        ]
        let ics = ICSExporter.export(reminders: [], history: entries, now: now)
        XCTAssertTrue(ics.contains("SUMMARY:[Completed] A"))
        XCTAssertTrue(ics.contains("SUMMARY:[Skipped] B"))
        XCTAssertTrue(ics.contains("SUMMARY:[Dismissed] C"))
    }

    @MainActor
    func test_icsWithoutTitlesContainsNoTitleText() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        _ = engine.createReminder(title: "Call Priya about salary", durationSeconds: 900)
        let history = [historyEntry(title: "Tax form", outcome: .completed, actual: 60, finishedAt: now)]

        let ics = ICSExporter.export(reminders: engine.reminders, history: history, now: now, includeTitles: false)

        XCTAssertFalse(ics.contains("Priya"))
        XCTAssertFalse(ics.contains("salary"))
        XCTAssertFalse(ics.contains("Tax form"))
        XCTAssertTrue(ics.contains("SUMMARY:SpacedOut reminder"))
        XCTAssertTrue(ics.contains("SUMMARY:[Completed] SpacedOut entry"))
    }

    func test_icsIncludesTitlesByDefault() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let history = [historyEntry(title: "Tax form", outcome: .completed, actual: 60, finishedAt: now)]
        let ics = ICSExporter.export(reminders: [], history: history, now: now)
        XCTAssertTrue(ics.contains("Tax form"))
    }

    @MainActor
    func test_activityLogCanOmitTitlesWithoutChangingLineCount() {
        let engine = TimerEngine(clock: MutableTestClock(), store: InMemoryStateStore())
        _ = engine.createReminder(title: "Private project name", durationSeconds: 300)

        let withTitles = engine.exportActivityLogText()
        let withoutTitles = engine.exportActivityLogText(includeTitles: false)

        XCTAssertTrue(withTitles.contains("Private project name"))
        XCTAssertFalse(withoutTitles.contains("Private project name"))
        XCTAssertTrue(withoutTitles.contains("[title omitted]"))
        XCTAssertEqual(
            withTitles.components(separatedBy: "\n").count,
            withoutTitles.components(separatedBy: "\n").count
        )
    }

    // MARK: Retention (D)

    func test_retentionPeriodDayCounts() {
        XCTAssertNil(DataRetentionPeriod.keepForever.dayCount)
        XCTAssertEqual(DataRetentionPeriod.days30.dayCount, 30)
        XCTAssertEqual(DataRetentionPeriod.days90.dayCount, 90)
        XCTAssertEqual(DataRetentionPeriod.days365.dayCount, 365)
    }

    func test_keepForeverRemovesNothing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = historyEntry(title: "Old", outcome: .completed, actual: 60, finishedAt: now.addingTimeInterval(-4000 * 86_400))
        let result = DataRetention.apply(history: [old], activityLog: [], period: .keepForever, now: now)
        XCTAssertEqual(result.history, [old])
        XCTAssertEqual(result.removedHistoryCount, 0)
    }

    func test_retentionRemovesOnlyEntriesOlderThanTheWindowAndKeepsTheBoundary() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day = { (offset: Int) in now.addingTimeInterval(TimeInterval(offset) * 86_400) }
        let tooOld = historyEntry(title: "Too old", outcome: .completed, actual: 60, finishedAt: day(-31))
        let boundary = historyEntry(title: "Boundary", outcome: .skipped, actual: 60, finishedAt: day(-30))
        let recent = historyEntry(title: "Recent", outcome: .dismissed, actual: 60, finishedAt: day(-1))
        let logOld = ActivityLogEntry(timestamp: day(-31), kind: .created, reminderID: nil, reminderTitle: "Old", details: "x")
        let logRecent = ActivityLogEntry(timestamp: day(-2), kind: .created, reminderID: nil, reminderTitle: "New", details: "y")

        let result = DataRetention.apply(
            history: [tooOld, boundary, recent],
            activityLog: [logOld, logRecent],
            period: .days30,
            now: now
        )

        XCTAssertEqual(result.history.map(\.title), ["Boundary", "Recent"])
        XCTAssertEqual(result.history.first?.outcome, .skipped)
        XCTAssertEqual(result.activityLog.map(\.reminderTitle), ["New"])
        XCTAssertEqual(result.removedHistoryCount, 1)
        XCTAssertEqual(result.removedActivityCount, 1)
    }

    @MainActor
    func test_retentionNeverRemovesOpenReminders() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        _ = engine.createReminder(title: "Still open", durationSeconds: 300)
        engine.updateSettings { $0.dataRetention = .days30 }

        clock.advance(by: 400 * 86_400)
        _ = engine.evaluateDueReminders()

        // The open reminder remains; its old activity-log event is eligible for retention.
        XCTAssertEqual(engine.applyRetention(), 1)
        XCTAssertEqual(engine.reminders.map(\.title), ["Still open"])
    }

    @MainActor
    func test_retentionAppliedAtLaunchKeepsRecentOutcomes() {
        let clock = MutableTestClock()
        let base = clock.now
        var settings = AppSettings()
        settings.dataRetention = .days30
        let state = PersistedState(
            history: [
                historyEntry(title: "Old", outcome: .completed, actual: 600, finishedAt: base.addingTimeInterval(-45 * 86_400)),
                historyEntry(title: "Recent", outcome: .skipped, actual: 60, finishedAt: base.addingTimeInterval(-3 * 86_400))
            ],
            settings: settings
        )

        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: state))

        XCTAssertEqual(engine.history.map(\.title), ["Recent"])
        XCTAssertEqual(engine.history.first?.outcome, .skipped)
        XCTAssertEqual(engine.settings.dataRetention, .days30)
    }

    @MainActor
    func test_keepForeverPreservesOldHistoryAcrossLaunch() {
        let clock = MutableTestClock()
        let old = historyEntry(title: "Old", outcome: .completed, actual: 600, finishedAt: clock.now.addingTimeInterval(-900 * 86_400))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: PersistedState(history: [old])))
        XCTAssertEqual(engine.history.map(\.title), ["Old"])
        XCTAssertEqual(engine.history.first?.outcome, .completed)
    }

    // MARK: Deletion (B, D)

    @MainActor
    func test_resetEverythingClearsLocalDataAndRestoresDefaults() {
        let clock = MutableTestClock()
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Clear me", durationSeconds: 300)
        clock.advance(by: 301)
        _ = engine.evaluateDueReminders()
        engine.completeReminder(id: reminder.id)
        engine.updateSettings { $0.widgetOpacity = 0.5; $0.dataRetention = .days90 }
        XCTAssertFalse(engine.history.isEmpty)
        XCTAssertFalse(engine.activityLog.isEmpty)

        engine.resetAllData()

        XCTAssertTrue(engine.reminders.isEmpty)
        XCTAssertTrue(engine.history.isEmpty)
        XCTAssertTrue(engine.activityLog.isEmpty)
        XCTAssertEqual(engine.settings, AppSettings())
        XCTAssertEqual(engine.settings.dataRetention, .keepForever)
    }

    @MainActor
    func test_resetEverythingRemovesDamagedFileBackups() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("state.json")
        try Data("{ not valid json".utf8).write(to: fileURL)

        let engine = TimerEngine(clock: MutableTestClock(), store: AtomicJSONStore(fileURL: fileURL))
        XCTAssertEqual(backupNames(in: directory).count, 1, "loading damaged data keeps one backup")

        engine.resetAllData()

        XCTAssertEqual(backupNames(in: directory), [])
    }

    private func backupNames(in directory: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { $0.hasPrefix("state.corrupt.") }
    }

    // MARK: Migration and partially populated records (D)

    func test_settingsWithoutRetentionKeyKeepEverythingAndOtherSettings() throws {
        var settings = AppSettings()
        settings.widgetOpacity = 0.5
        settings.quickPresetsMinutes = [7, 9]
        let data = try JSONEncoder().encode(settings)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return XCTFail("settings did not encode as an object")
        }
        object.removeValue(forKey: "dataRetention")

        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: object))

        XCTAssertEqual(decoded.dataRetention, .keepForever)
        XCTAssertEqual(decoded.widgetOpacity, 0.5, accuracy: 0.001)
        XCTAssertEqual(decoded.quickPresetsMinutes, [7, 9])
    }

    func test_unknownRetentionValueFallsBackToKeepEverything() throws {
        let data = try JSONEncoder().encode(AppSettings())
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return XCTFail("settings did not encode as an object")
        }
        object["dataRetention"] = "weekly"

        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: object))

        XCTAssertEqual(decoded.dataRetention, .keepForever)
    }

    func test_partiallyPopulatedHistoryEntryLoadsWithDerivedValues() throws {
        let entry = try decode(HistoryEntry.self, """
        {"title":"Water","createdAt":"2026-12-20T10:00:00Z","finishedAt":"2026-12-20T10:05:30Z","outcome":"completed"}
        """)

        XCTAssertEqual(entry.title, "Water")
        XCTAssertEqual(entry.outcome, .completed)
        XCTAssertEqual(entry.actualElapsedSeconds, 330)
        XCTAssertEqual(entry.plannedDurationSeconds, 330)
        XCTAssertEqual(entry.snoozeCount, 0)
        XCTAssertEqual(entry.accent, .mint)
        XCTAssertNil(entry.hadFirstStep)
        XCTAssertNil(entry.dueAt)
    }

    func test_historyEntryWithoutOutcomeIsNotGuessed() {
        XCTAssertThrowsError(try decode(HistoryEntry.self, """
        {"title":"Water","createdAt":"2026-12-20T10:00:00Z","finishedAt":"2026-12-20T10:05:30Z"}
        """))
    }

    func test_partiallyPopulatedActivityEntryLoadsWithDefaults() throws {
        let entry = try decode(ActivityLogEntry.self, """
        {"timestamp":"2026-12-20T10:00:00Z","kind":"created","reminderTitle":"Water"}
        """)

        XCTAssertEqual(entry.reminderTitle, "Water")
        XCTAssertEqual(entry.details, "")
        XCTAssertNil(entry.reminderID)
    }

    func test_legacyStateKeepsHistoricalOutcomesAndSettings() throws {
        let json = """
        {"schemaVersion":3,"reminders":[],"history":[
          {"title":"Old skip","createdAt":"2026-11-01T09:00:00Z","finishedAt":"2026-11-01T09:02:00Z","outcome":"skipped"},
          {"title":"Old done","createdAt":"2026-11-01T10:00:00Z","finishedAt":"2026-11-01T10:20:00Z","outcome":"completed","snoozeCount":1}
        ],"activityLog":[],"pendingSyncDeletions":[],"settings":{"widgetOpacity":0.6}}
        """

        let state = try decode(PersistedState.self, json)

        XCTAssertEqual(state.history.map(\.outcome), [.skipped, .completed])
        XCTAssertEqual(state.history.last?.snoozeCount, 1)
        XCTAssertEqual(state.settings.widgetOpacity, 0.6, accuracy: 0.001)
        XCTAssertEqual(state.settings.dataRetention, .keepForever)
    }

    // MARK: Metric definitions (C)

    @MainActor
    func test_recordedMinutesSumWholeSecondsInsteadOfRoundingEachEntryUp() {
        let clock = MutableTestClock()
        let state = PersistedState(history: [
            historyEntry(title: "Quick", outcome: .completed, actual: 10, finishedAt: clock.now),
            historyEntry(title: "Short", outcome: .completed, actual: 20, finishedAt: clock.now)
        ])
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: state))

        let stats = engine.dailyStats(for: clock.now, calendar: utc)

        XCTAssertEqual(stats.completedCount, 2)
        XCTAssertEqual(stats.totalElapsedMinutes, 0)
    }

    @MainActor
    func test_skippedAndDismissedEntriesNeverCountAsCompletedTime() {
        let clock = MutableTestClock()
        let state = PersistedState(history: [
            historyEntry(title: "Done", outcome: .completed, actual: 600, finishedAt: clock.now),
            historyEntry(title: "Skipped", outcome: .skipped, actual: 3600, finishedAt: clock.now),
            historyEntry(title: "Dismissed", outcome: .dismissed, actual: 3600, finishedAt: clock.now)
        ])
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: state))

        let stats = engine.dailyStats(for: clock.now, calendar: utc)

        XCTAssertEqual(stats.completedCount, 1)
        XCTAssertEqual(stats.skippedCount, 1)
        XCTAssertEqual(stats.dismissedCount, 1)
        XCTAssertEqual(stats.totalElapsedMinutes, 10)
    }

    @MainActor
    func test_entriesFromOtherDaysAreExcludedFromToday() {
        let clock = MutableTestClock()
        let state = PersistedState(history: [
            historyEntry(title: "Yesterday", outcome: .completed, actual: 600, finishedAt: clock.now.addingTimeInterval(-2 * 86_400))
        ])
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: state))

        let stats = engine.dailyStats(for: clock.now, calendar: utc)

        XCTAssertEqual(stats.completedCount, 0)
        XCTAssertEqual(stats.totalElapsedMinutes, 0)
    }

    func test_emptyDayShowsDashNotInventedMinutes() {
        let stats = DailyFocusStats(completedCount: 0, dismissedCount: 0, totalElapsedMinutes: 0, noSnoozeCount: 0)
        let metrics = InsightsMetrics.todayMetrics(stats)
        XCTAssertEqual(metrics.first { $0.title == "Recorded minutes" }?.value, "—")
        XCTAssertEqual(metrics.first { $0.title == "Completed without Not now" }?.value, "—")
    }

    func test_outcomeDefinitionsCoverEveryOutcomeTreatment() {
        let names = InsightsMetrics.outcomeDefinitions.map(\.name)
        XCTAssertEqual(names, ["Completed", "Skipped", "Not now", "Still open", "Dismissed"])
        let dismissed = InsightsMetrics.outcomeDefinitions.first { $0.name == "Dismissed" }
        XCTAssertTrue(dismissed?.meaning.contains("not completed and not skipped") == true)
    }

    func test_recordedTimeCaptionSaysItIsNotFocusTime() {
        XCTAssertTrue(InsightsMetrics.recordedTimeCaption.contains("not focus time"))
    }

    func test_insightsTileTitlesNeverImplyFocusTime() {
        let stats = DailyFocusStats(completedCount: 5, dismissedCount: 1, totalElapsedMinutes: 42, noSnoozeCount: 3, skippedCount: 2)
        XCTAssertFalse(InsightsMetrics.todayMetrics(stats).contains { $0.title.lowercased().contains("focus") })
    }

    @MainActor
    func test_omitTitlesAlsoRedactsTitleChangeNotesInActivityLogDetails() {
        let edit = ActivityLogEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            kind: .edited,
            reminderID: UUID(),
            reminderTitle: "Renewal paperwork",
            details: "title 'Secret legal matter' -> 'Renewal paperwork'; scheduled for tomorrow"
        )
        let engine = TimerEngine(
            clock: MutableTestClock(),
            store: InMemoryStateStore(initialState: PersistedState(activityLog: [edit]))
        )

        let withTitles = engine.exportActivityLogText()
        let withoutTitles = engine.exportActivityLogText(includeTitles: false)

        XCTAssertTrue(withTitles.contains("Secret legal matter"), "titles stay when the user keeps them")
        XCTAssertFalse(withoutTitles.contains("Secret legal matter"), "an old title must not leak through details")
        XCTAssertFalse(withoutTitles.contains("Renewal paperwork"))
        XCTAssertTrue(withoutTitles.contains("the title change is omitted"))
        XCTAssertEqual(engine.activityLog.first?.details, edit.details, "stored log is not rewritten")
    }

    func test_omitTitlesLeavesDetailsWithoutTitlesUnchanged() {
        XCTAssertEqual(
            ActivityLogRedaction.details("Snoozed +5m (#1)", includeTitles: false),
            "Snoozed +5m (#1)"
        )
        XCTAssertEqual(
            ActivityLogRedaction.details("title 'A' -> 'B'", includeTitles: true),
            "title 'A' -> 'B'"
        )
    }

}
