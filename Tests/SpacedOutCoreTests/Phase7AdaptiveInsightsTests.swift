import XCTest
@testable import SpacedOutCore

/// Phase 7 deterministic tests. Every dataset is synthetic and fixed (no randomness, no real user data).
/// They establish logic, suppression, and edge handling only. They say nothing about real-world usefulness.
/// Source-level only: not compiled or run in this session.
final class Phase7AdaptiveInsightsTests: XCTestCase {
    /// Fixed reference instant: 2027-01-15T08:00:00Z.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private var utc: Calendar { calendar("UTC") }

    private func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    private func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// A synthetic reminder finished `daysAgo` days before `now`, unless `finishedAt` is given.
    private func entry(
        daysAgo: Int = 1,
        finishedAt: Date? = nil,
        outcome: HistoryOutcome = .completed,
        plannedMinutes: Int = 15,
        elapsedSeconds: Int = 600,
        snoozes: Int = 0,
        firstActionSeconds: Int? = nil,
        title: String = "Synthetic reminder"
    ) -> HistoryEntry {
        makeEntry(
            title: title,
            finishedAt: finishedAt ?? now.addingTimeInterval(-Double(daysAgo) * 86_400),
            outcome: outcome,
            plannedMinutes: plannedMinutes,
            elapsedSeconds: elapsedSeconds,
            snoozes: snoozes,
            firstActionSeconds: firstActionSeconds
        )
    }

    /// `count` completed reminders spread over `days` distinct days at one planned duration.
    private func spread(count: Int, days: Int, plannedMinutes: Int = 15, elapsedSeconds: Int = 600) -> [HistoryEntry] {
        (0..<count).map { index in
            entry(daysAgo: index % days + 1, plannedMinutes: plannedMinutes, elapsedSeconds: elapsedSeconds)
        }
    }

    private func report(
        _ history: [HistoryEntry],
        window: InsightWindow = .last30Days,
        retention: DataRetentionPeriod = .keepForever,
        defaultMinutes: Int = 15,
        calendar: Calendar? = nil,
        at reference: Date? = nil
    ) -> AdaptiveInsightsReport {
        AdaptiveInsights.report(
            history: history,
            now: reference ?? now,
            window: window,
            retention: retention,
            defaultDurationMinutes: defaultMinutes,
            calendar: calendar ?? utc
        )
    }

    private func suppression(_ report: AdaptiveInsightsReport, _ category: InsightCategory) -> InsightSuppression? {
        for evaluation in report.evaluations {
            if case let .suppressed(suppressedCategory, reason) = evaluation, suppressedCategory == category {
                return reason
            }
        }
        return nil
    }

    private func shown(_ report: AdaptiveInsightsReport, _ category: InsightCategory) -> InsightResult? {
        for evaluation in report.evaluations {
            if case let .shown(result) = evaluation, result.category == category {
                return result
            }
        }
        return nil
    }

    private func shownResults(_ report: AdaptiveInsightsReport) -> [InsightResult] {
        report.evaluations.compactMap { evaluation in
            if case let .shown(result) = evaluation { return result }
            return nil
        }
    }

    /// A mixed, realistic-looking but entirely synthetic dataset used by the copy and role tests.
    private func richDataset() -> [HistoryEntry] {
        var history: [HistoryEntry] = []
        for index in 0..<40 {
            let outcome: HistoryOutcome = index % 7 == 0 ? .skipped : (index % 11 == 0 ? .dismissed : .completed)
            history.append(entry(
                daysAgo: index % 9 + 1,
                outcome: outcome,
                plannedMinutes: index % 3 == 0 ? 25 : 15,
                elapsedSeconds: 300 + (index % 5) * 120,
                snoozes: index % 4 == 0 ? 1 : 0,
                firstActionSeconds: index % 2 == 0 ? 30 + index : nil,
                title: "Quarterly tax filing"
            ))
        }
        return history
    }

    // MARK: Empty and insufficient data

    func test_emptyHistoryProducesNoResultsAndNoSuggestions() {
        let result = report([])

        XCTAssertEqual(result.coverage.entriesInWindow, 0)
        XCTAssertEqual(result.coverage.summary, "No reminders recorded in the last 30 days.")
        XCTAssertTrue(shownResults(result).isEmpty)
        for category in InsightCategory.allCases {
            XCTAssertEqual(suppression(result, category), .noRecordedHistory, "\(category)")
        }
        XCTAssertTrue(result.suggestions.allSatisfy { if case .suppressed = $0 { return true }; return false })
    }

    func test_fourRemindersAreBelowEveryThreshold() {
        let history = spread(count: 4, days: 4)
        let result = report(history)

        XCTAssertEqual(suppression(result, .outcomeDistribution), .insufficientSample(have: 4, need: 5, unit: "reminders"))
        XCTAssertEqual(suppression(result, .recordedClockTime), .insufficientSample(have: 4, need: 5, unit: "completed reminders"))
        XCTAssertEqual(suppression(result, .plannedDurationPattern), .insufficientSample(have: 4, need: 10, unit: "reminders"))
        XCTAssertTrue(shownResults(result).isEmpty, "nothing is shown from four reminders")
    }

    // MARK: Adequate samples and outcome mix

    func test_mixedOutcomesAreCountedByHowTheyClosed() {
        let history = [
            entry(daysAgo: 1),
            entry(daysAgo: 2),
            entry(daysAgo: 3),
            entry(daysAgo: 4, outcome: .skipped),
            entry(daysAgo: 5, outcome: .dismissed)
        ]

        let result = shown(report(history), .outcomeDistribution)

        XCTAssertEqual(result?.value, "3 completed · 1 skipped · 1 dismissed")
        XCTAssertEqual(result?.role, .observed)
        XCTAssertEqual(result?.sampleSize, 5)
    }

    func test_clockTimeMedianExcludesLongOutlierAndDiscloses() {
        var history = (1...5).map { entry(daysAgo: $0, elapsedSeconds: 600) }
        history.append(entry(daysAgo: 6, elapsedSeconds: 3 * 86_400))

        let result = report(history)
        let clock = shown(result, .recordedClockTime)

        XCTAssertEqual(clock?.value, "10m")
        XCTAssertEqual(clock?.sampleSize, 5)
        XCTAssertEqual(result.coverage.excludedLongElapsed, 1)
        XCTAssertTrue(clock?.explanation.contains("not focus time") == true)
        XCTAssertTrue(clock?.explanation.contains("1 completion longer than 24 hours") == true)
    }

    func test_evenCountMedianAveragesTheTwoMiddleValues() {
        let elapsed = [600, 600, 600, 720, 720, 720]
        let history = elapsed.enumerated().map { entry(daysAgo: $0.offset + 1, elapsedSeconds: $0.element) }

        XCTAssertEqual(shown(report(history), .recordedClockTime)?.value, "11m")
    }

    // MARK: Partial and missing historical fields

    func test_responseTimingIsSuppressedWhenFirstActionTimesArePartial() {
        var history = (1...7).map { entry(daysAgo: $0) }
        history += (8...10).map { entry(daysAgo: $0, firstActionSeconds: 60) }

        let result = report(history)

        XCTAssertEqual(
            suppression(result, .responseTiming),
            .insufficientSample(have: 3, need: 5, unit: "reminders with a recorded first action")
        )
        XCTAssertEqual(result.coverage.missingFirstActionTime, 7, "missing times are counted, never assumed")
    }

    func test_responseTimingMedianUsesOnlyRecordedValues() {
        let values = [30, 60, 90, 120, 150]
        let history = values.enumerated().map { entry(daysAgo: $0.offset + 1, firstActionSeconds: $0.element) }
            + [entry(daysAgo: 9)]

        let result = shown(report(history), .responseTiming)

        XCTAssertEqual(result?.value, "90s")
        XCTAssertEqual(result?.sampleSize, 5)
        XCTAssertTrue(result?.explanation.contains("Not now") == true, "Not now can be a first action")
        XCTAssertTrue(result?.explanation.contains("not a start time") == true)
    }

    func test_responseOutlierIsExcludedAndCounted() {
        let values = [30, 60, 90, 120, 150, 3 * 86_400]
        let history = values.enumerated().map { entry(daysAgo: $0.offset + 1, firstActionSeconds: $0.element) }

        let result = report(history)

        XCTAssertEqual(shown(result, .responseTiming)?.value, "90s")
        XCTAssertEqual(result.coverage.excludedLongResponse, 1)
    }

    // MARK: Time of day

    func test_timeOfDayNeedsTenCompletionsOnThreeDays() {
        let utc = self.utc
        let twoDays = (0..<10).map { entry(finishedAt: local(2027, 1, 10 + $0 % 2, 9, in: utc)) }
        let nine = (0..<9).map { entry(finishedAt: local(2027, 1, 10 + $0 % 3, 9, in: utc)) }

        XCTAssertEqual(suppression(report(twoDays), .completionTimeOfDay), .insufficientDays(have: 2, need: 3))
        XCTAssertEqual(
            suppression(report(nine), .completionTimeOfDay),
            .insufficientSample(have: 9, need: 10, unit: "completed reminders")
        )
    }

    func test_timeOfDayShowsTheDominantBandWhenItClearlyLeads() {
        let utc = self.utc
        var history = (0..<6).map { entry(finishedAt: local(2027, 1, 10 + $0 % 3, 9, in: utc)) }
        history += (0..<4).map { entry(finishedAt: local(2027, 1, 10 + $0 % 3, 15, in: utc)) }

        XCTAssertEqual(shown(report(history), .completionTimeOfDay)?.value, "Morning: 60% of completions")
    }

    func test_timeOfDaySpreadAcrossBandsIsNotPresentedAsAPattern() {
        let utc = self.utc
        let hours = [2, 8, 14, 20]
        let history = (0..<12).map { entry(finishedAt: local(2027, 1, 10 + $0 % 3, hours[$0 % 4], in: utc)) }

        guard case let .noClearPattern(text)? = suppression(report(history), .completionTimeOfDay) else {
            return XCTFail("an even spread must be suppressed as having no clear pattern")
        }
        XCTAssertTrue(text.contains("no pattern is shown"))
    }

    func test_timeOfDayUsesTheCalendarTimeZoneNotUTC() {
        let kolkata = calendar("Asia/Kolkata")
        // 02:30 in India Standard Time is 21:00 UTC on the previous day.
        let history = (0..<10).map { entry(finishedAt: local(2027, 1, 10 + $0 % 3, 2, 30, in: kolkata)) }

        XCTAssertTrue(shown(report(history, calendar: kolkata), .completionTimeOfDay)?.value.hasPrefix("Night") == true)
        XCTAssertTrue(shown(report(history, calendar: utc), .completionTimeOfDay)?.value.hasPrefix("Evening") == true)
    }

    // MARK: Calendar boundaries

    func test_dayCountingUsesLocalMidnight() {
        let kolkata = calendar("Asia/Kolkata")
        let history = [
            entry(finishedAt: local(2027, 1, 10, 23, 50, in: kolkata)),
            entry(finishedAt: local(2027, 1, 11, 0, 10, in: kolkata))
        ]

        XCTAssertEqual(report(history, calendar: kolkata).coverage.observedDays, 2)
        XCTAssertEqual(report(history, calendar: utc).coverage.observedDays, 1, "the same instants share one UTC day")
    }

    func test_dayCountingAcrossTheSpringForwardChange() {
        let newYork = calendar("America/New_York")
        // 2027-03-14 is the US spring-forward date. Reference time is 2027-03-20 so every entry is in the past.
        let history = [
            entry(finishedAt: local(2027, 3, 13, 23, 30, in: newYork)),
            entry(finishedAt: local(2027, 3, 14, 0, 30, in: newYork)),
            entry(finishedAt: local(2027, 3, 14, 3, 30, in: newYork))
        ]
        let reference = local(2027, 3, 20, 12, in: newYork)

        XCTAssertEqual(report(history, calendar: newYork, at: reference).coverage.observedDays, 2)
        XCTAssertEqual(report(history, calendar: utc, at: reference).coverage.observedDays, 1)
    }

    // MARK: Default-duration suggestion

    func test_defaultDurationSuggestionAppearsForAClearPatternThatDiffersFromTheDefault() {
        let history = (0..<12).map { entry(daysAgo: $0 % 4 + 1, plannedMinutes: $0 < 9 ? 25 : 15) }

        let result = report(history, defaultMinutes: 15)
        let suggestion = shown(result, .plannedDurationPattern)

        XCTAssertEqual(suggestion?.role, .suggestion)
        XCTAssertEqual(suggestion?.value, "25 minutes most often")
        XCTAssertTrue(suggestion?.explanation.contains("9 of the 12 reminders") == true)
        XCTAssertTrue(suggestion?.explanation.contains("changes nothing") == true)
        XCTAssertEqual(result.suggestions.count, 1)
    }

    func test_defaultDurationSuggestionIsSuppressedWhenItMatchesTheDefault() {
        let history = (0..<12).map { entry(daysAgo: $0 % 4 + 1, plannedMinutes: $0 < 9 ? 25 : 15) }

        let result = report(history, defaultMinutes: 25)

        XCTAssertEqual(suppression(result, .plannedDurationPattern), .matchesCurrentDefault(minutes: 25))
        XCTAssertNil(shown(result, .plannedDurationPattern))
    }

    func test_defaultDurationSuggestionNeedsTenRemindersAndThreeDays() {
        let nine = (0..<9).map { entry(daysAgo: $0 % 4 + 1, plannedMinutes: 25) }
        let oneDay = (0..<12).map { _ in entry(daysAgo: 1, plannedMinutes: 25) }

        XCTAssertEqual(
            suppression(report(nine), .plannedDurationPattern),
            .insufficientSample(have: 9, need: 10, unit: "reminders")
        )
        XCTAssertEqual(suppression(report(oneDay), .plannedDurationPattern), .insufficientDays(have: 1, need: 3))
    }

    // MARK: Contradictory and noisy patterns

    func test_tiedDurationsProduceNoSuggestion() {
        let history = (0..<10).map { entry(daysAgo: $0 % 4 + 1, plannedMinutes: $0 < 5 ? 25 : 15) }

        guard case .noClearPattern? = suppression(report(history), .plannedDurationPattern) else {
            return XCTFail("a tie between two durations must not become a suggestion")
        }
        XCTAssertTrue(shownResults(report(history)).allSatisfy { $0.role == .observed })
    }

    func test_evenlySpreadDurationsProduceNoSuggestion() {
        let durations = [10, 15, 20, 25, 30]
        let history = (0..<10).map { entry(daysAgo: $0 % 4 + 1, plannedMinutes: durations[$0 % 5]) }

        guard case .noClearPattern? = suppression(report(history), .plannedDurationPattern) else {
            return XCTFail("five equal shares must not become a suggestion")
        }
    }

    func test_outcomesStayDescriptiveWhenTheyAreMixed() {
        let history = (0..<10).map { index -> HistoryEntry in
            let outcome: HistoryOutcome = [.completed, .skipped, .dismissed][index % 3]
            return entry(daysAgo: index % 4 + 1, outcome: outcome)
        }

        let result = report(history)

        XCTAssertEqual(shown(result, .outcomeDistribution)?.role, .observed)
        XCTAssertTrue(result.suggestions.allSatisfy { if case .suppressed = $0 { return true }; return false })
    }

    // MARK: Invalid timestamps and the window

    func test_futureDatedAndImpossibleTimestampsAreExcludedAndCounted() {
        var history = spread(count: 5, days: 5)
        history.append(entry(finishedAt: now.addingTimeInterval(3_600)))
        history.append(HistoryEntry(
            title: "Impossible",
            plannedDurationSeconds: 900,
            actualElapsedSeconds: 60,
            createdAt: now.addingTimeInterval(-60),
            finishedAt: now.addingTimeInterval(-3_600),
            outcome: .completed,
            snoozeCount: 0
        ))

        let result = report(history)

        XCTAssertEqual(result.coverage.excludedFutureDated, 1)
        XCTAssertEqual(result.coverage.excludedInvalidTimestamps, 1)
        XCTAssertEqual(result.coverage.entriesInWindow, 5)
        XCTAssertTrue(result.coverage.summary.contains("2 entries were left out"))
    }

    func test_sevenDayWindowExcludesOlderReminders() {
        let history = spread(count: 5, days: 5) + [entry(daysAgo: 10)]

        let result = report(history, window: .last7Days)

        XCTAssertEqual(result.coverage.entriesInWindow, 5)
        XCTAssertEqual(result.coverage.outsideWindow, 1)
    }

    // MARK: Retention interaction

    func test_retentionShortensTheWindowAndTheReportSaysSo() {
        let old = (0..<5).map { entry(daysAgo: 60 + $0) }
        let recent = spread(count: 5, days: 5)

        let result = report(old + recent, window: .last90Days, retention: .days30)

        XCTAssertEqual(result.coverage.effectiveDays, 30)
        XCTAssertTrue(result.coverage.limitedByRetention)
        XCTAssertEqual(result.coverage.entriesInWindow, 5)
        XCTAssertEqual(result.coverage.outsideWindow, 5)
        XCTAssertTrue(result.coverage.summary.contains("keeps only 30 days"))
    }

    func test_keepForeverUsesTheRequestedWindow() {
        let old = (0..<5).map { entry(daysAgo: 60 + $0) }

        let result = report(old + spread(count: 5, days: 5), window: .last90Days, retention: .keepForever)

        XCTAssertEqual(result.coverage.effectiveDays, 90)
        XCTAssertFalse(result.coverage.limitedByRetention)
        XCTAssertEqual(result.coverage.entriesInWindow, 10)
    }

    // MARK: Engine integration: settings, reset, deletion, read-only

    @MainActor
    func test_engineReportReadsRetentionAndDefaultFromSettings() {
        let clock = MutableTestClock()
        let base = clock.now
        var settings = AppSettings()
        settings.dataRetention = .days30
        settings.defaultDurationMinutes = 15
        let history = (0..<12).map { index in
            makeEntry(
                title: "Synthetic",
                finishedAt: base.addingTimeInterval(-Double(index % 4 + 1) * 86_400),
                outcome: .completed,
                plannedMinutes: index < 9 ? 25 : 15,
                elapsedSeconds: 600,
                snoozes: 0,
                firstActionSeconds: nil
            )
        }
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: PersistedState(history: history, settings: settings)))
        let before = engine.history

        let result = engine.adaptiveInsights(window: .last90Days, calendar: utc)

        XCTAssertEqual(result.coverage.effectiveDays, 30)
        XCTAssertEqual(shown(result, .plannedDurationPattern)?.value, "25 minutes most often")
        XCTAssertEqual(engine.history, before, "insights are read-only")
        XCTAssertEqual(engine.settings.defaultDurationMinutes, 15)
    }

    @MainActor
    func test_resetReturnsInsightsToTheEmptyState() {
        let clock = MutableTestClock()
        let base = clock.now
        let history = (0..<6).map { index in
            makeEntry(
                title: "Synthetic",
                finishedAt: base.addingTimeInterval(-Double(index + 1) * 86_400),
                outcome: .completed,
                plannedMinutes: 15,
                elapsedSeconds: 600,
                snoozes: 0,
                firstActionSeconds: nil
            )
        }
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: PersistedState(history: history)))
        XCTAssertNotNil(shown(engine.adaptiveInsights(calendar: utc), .outcomeDistribution))

        engine.resetAllData()

        let result = engine.adaptiveInsights(calendar: utc)
        XCTAssertEqual(result.coverage.entriesInWindow, 0)
        XCTAssertTrue(shownResults(result).isEmpty)
    }

    @MainActor
    func test_deletingAHistoryEntryChangesTheSampleAndSuppressesResults() {
        let clock = MutableTestClock()
        let base = clock.now
        let history = (0..<5).map { index in
            makeEntry(
                title: "Synthetic",
                finishedAt: base.addingTimeInterval(-Double(index + 1) * 86_400),
                outcome: .completed,
                plannedMinutes: 15,
                elapsedSeconds: 600,
                snoozes: 0,
                firstActionSeconds: nil
            )
        }
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: PersistedState(history: history)))
        XCTAssertNotNil(shown(engine.adaptiveInsights(calendar: utc), .outcomeDistribution))

        engine.deleteHistoryEntry(id: engine.history[0].id)

        XCTAssertEqual(
            suppression(engine.adaptiveInsights(calendar: utc), .outcomeDistribution),
            .insufficientSample(have: 4, need: 5, unit: "reminders")
        )
    }

    @MainActor
    func test_changingRetentionRecomputesTheWindow() {
        let clock = MutableTestClock()
        let base = clock.now
        let history = (0..<5).map { index in
            makeEntry(
                title: "Synthetic",
                finishedAt: base.addingTimeInterval(-Double(index + 1) * 86_400),
                outcome: .completed,
                plannedMinutes: 15,
                elapsedSeconds: 600,
                snoozes: 0,
                firstActionSeconds: nil
            )
        }
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore(initialState: PersistedState(history: history)))
        XCTAssertEqual(engine.adaptiveInsights(window: .last90Days, calendar: utc).coverage.effectiveDays, 90)

        engine.updateSettings { $0.dataRetention = .days30 }

        let limited = engine.adaptiveInsights(window: .last90Days, calendar: utc)
        XCTAssertEqual(limited.coverage.effectiveDays, 30)
        XCTAssertTrue(limited.coverage.limitedByRetention)
    }

    // MARK: Determinism, roles, privacy, and copy

    func test_sameSyntheticInputsProduceIdenticalReports() {
        let history = richDataset()

        XCTAssertEqual(report(history), report(history))
    }

    func test_onlyThePlannedDurationPatternIsASuggestion() {
        let result = report(richDataset())

        XCTAssertEqual(InsightCategory.allCases.filter { $0.role == .suggestion }, [.plannedDurationPattern])
        XCTAssertTrue(result.observations.allSatisfy { $0.category.role == .observed })
        XCTAssertTrue(result.suggestions.allSatisfy { $0.category.role == .suggestion })
        for shownResult in shownResults(result) {
            XCTAssertEqual(shownResult.role, shownResult.category.role)
        }
    }

    func test_reportCopyNeverContainsReminderTitles() {
        let copy = report(richDataset()).allCopy.joined(separator: "\n")

        XCTAssertFalse(copy.contains("Quarterly tax filing"))
    }

    func test_copyAvoidsPerformanceGuiltAndFocusClaims() {
        let banned = ["streak", "should", "must", "productiv", "lazy", "fail", "score", "behind", "overdue", "missed", "goal", "late"]

        for copy in report(richDataset()).allCopy {
            let lower = copy.lowercased().replacingOccurrences(of: "not focus time", with: "")
            XCTAssertFalse(lower.contains("focus"), "focus claim in: \(copy)")
            for word in banned {
                let containsBannedWord: Bool
                if word == "missed" {
                    containsBannedWord = lower.range(of: #"\bmissed\b"#, options: .regularExpression) != nil
                } else {
                    containsBannedWord = lower.contains(word)
                }
                XCTAssertFalse(containsBannedWord, "\(word) in: \(copy)")
            }
        }
    }

    func test_everySuppressionHasAHeadlineAndAMessage() {
        let reasons: [InsightSuppression] = [
            .noRecordedHistory,
            .insufficientSample(have: 1, need: 5, unit: "reminders"),
            .insufficientDays(have: 1, need: 3),
            .noClearPattern("No single pattern."),
            .matchesCurrentDefault(minutes: 15)
        ]
        for reason in reasons {
            XCTAssertFalse(reason.headline.isEmpty)
            XCTAssertFalse(reason.message.isEmpty)
        }
    }

    func test_windowOptionsMatchTheirDayCounts() {
        XCTAssertEqual(InsightWindow.allCases.map(\.days), [7, 30, 90])
    }
}

/// File-level synthetic entry builder used by the engine tests, which cannot call the test-class helper.
private func makeEntry(
    title: String,
    finishedAt: Date,
    outcome: HistoryOutcome,
    plannedMinutes: Int,
    elapsedSeconds: Int,
    snoozes: Int,
    firstActionSeconds: Int?
) -> HistoryEntry {
    HistoryEntry(
        title: title,
        plannedDurationSeconds: plannedMinutes * 60,
        actualElapsedSeconds: elapsedSeconds,
        createdAt: finishedAt.addingTimeInterval(-Double(elapsedSeconds)),
        finishedAt: finishedAt,
        outcome: outcome,
        snoozeCount: snoozes,
        timeToActionSeconds: firstActionSeconds
    )
}
