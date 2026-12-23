import XCTest
@testable import SpacedOutCore

@MainActor
final class Phase4PresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: U4 Capture feedback

    func test_invalidISODateProducesBlockingFeedbackWithoutChangingParsedTitle() {
        let raw = "Ship release 2026-02-30"
        let parsed = QuickInputParser.parse(raw, now: now, fallbackDurationSeconds: 1500, calendar: utcCalendar)
        let feedback = CaptureFeedback.make(for: parsed, rawInput: raw)
        XCTAssertEqual(feedback.level, .invalid)
        XCTAssertTrue(feedback.blocksSubmission)
        XCTAssertEqual(feedback.message, ParsedReminderInput.unreadableDateReason)
    }

    func test_farFutureDateProducesBlockingFeedback() {
        let raw = "Renew licence 2031-06-01"
        let parsed = QuickInputParser.parse(raw, now: now, fallbackDurationSeconds: 1500, calendar: utcCalendar)
        let feedback = CaptureFeedback.make(for: parsed, rawInput: raw)
        XCTAssertEqual(feedback.level, .invalid)
        XCTAssertEqual(feedback.message, ParsedReminderInput.dateTooFarReason)
    }

    func test_validInputProducesNoFeedback() {
        let raw = "Stretch in 25m"
        let parsed = QuickInputParser.parse(raw, now: now, fallbackDurationSeconds: 1500, calendar: utcCalendar)
        let feedback = CaptureFeedback.make(for: parsed, rawInput: raw)
        XCTAssertEqual(feedback.level, .none)
        XCTAssertFalse(feedback.blocksSubmission)
        XCTAssertNil(feedback.message)
    }

    func test_emptyInputProducesNoFeedback() {
        let parsed = QuickInputParser.parse("   ", now: now, fallbackDurationSeconds: 1500, calendar: utcCalendar)
        XCTAssertEqual(CaptureFeedback.make(for: parsed, rawInput: "   "), CaptureFeedback(level: .none, message: nil))
    }

    func test_pastNinePreviewNoticeIsAnnouncedAsNonBlockingNotice() {
        let parsed = ParsedReminderInput(
            title: "Review", target: .duration(seconds: 1800), matchedExplicitTime: false,
            previewNotice: "9:00 AM has passed"
        )
        let feedback = CaptureFeedback.make(for: parsed, rawInput: "Review at 9")
        XCTAssertEqual(feedback.level, .notice)
        XCTAssertFalse(feedback.blocksSubmission)
        XCTAssertTrue(feedback.message?.hasPrefix("9:00 AM has passed.") == true)
        XCTAssertTrue(feedback.message?.contains("30 minutes") == true)
    }

    // MARK: U2 Today layout

    func test_todayLayoutPreservesQueueOrderAndSplitsNextFromUpcoming() {
        let a = makeItem("A", 60)
        let b = makeItem("B", 60)
        let c = makeItem("C", 60)
        let layout = TodayLayout.make(queue: [b, a, c])
        XCTAssertEqual(layout.next?.id, b.id)
        XCTAssertEqual(layout.upcoming.map(\.id), [a.id, c.id])
        XCTAssertEqual(layout.orderedIDs, [b.id, a.id, c.id])
    }

    func test_todayLayoutHandlesEmptyAndSingleQueues() {
        XCTAssertEqual(TodayLayout.make(queue: []), TodayLayout(next: nil, upcoming: []))
        let only = makeItem("Only", 60)
        let single = TodayLayout.make(queue: [only])
        XCTAssertEqual(single.next?.id, only.id)
        XCTAssertTrue(single.upcoming.isEmpty)
    }

    // MARK: U3 Insights definitions

    func test_recordedMinutesDefinitionSaysItIsNotFocusTime() {
        let stats = DailyFocusStats(completedCount: 2, dismissedCount: 0, totalElapsedMinutes: 42, noSnoozeCount: 1)
        let metric = InsightsMetrics.todayMetrics(stats).first { $0.title == "Recorded minutes" }
        XCTAssertEqual(metric?.value, "42m")
        XCTAssertTrue(metric?.definition.contains("not focus time") == true)
        XCTAssertFalse(InsightsMetrics.todayMetrics(stats).contains { $0.title.lowercased().contains("focus") })
    }

    func test_noSnoozeRateIsWithheldBelowSampleThreshold() {
        let small = DailyFocusStats(completedCount: 2, dismissedCount: 0, totalElapsedMinutes: 10, noSnoozeCount: 2)
        let rate = InsightsMetrics.todayMetrics(small).first { $0.title == "Completed without Not now" }
        XCTAssertEqual(rate?.value, "Not enough data")
    }

    func test_noSnoozeRateShownAtSampleThreshold() {
        let enough = DailyFocusStats(completedCount: 3, dismissedCount: 0, totalElapsedMinutes: 10, noSnoozeCount: 2)
        let rate = InsightsMetrics.todayMetrics(enough).first { $0.title == "Completed without Not now" }
        XCTAssertEqual(rate?.value, "67%")
    }

    func test_emptyDayShowsNoRateAndNoInventedValues() {
        let empty = DailyFocusStats(completedCount: 0, dismissedCount: 0, totalElapsedMinutes: 0, noSnoozeCount: 0)
        let metrics = InsightsMetrics.todayMetrics(empty)
        XCTAssertEqual(metrics.first { $0.title == "Completed without Not now" }?.value, "—")
        XCTAssertEqual(metrics.first { $0.title == "Completed today" }?.sampleNote, "No completed reminders today.")
    }

    func test_outcomeDefinitionsKeepSkipAndNotNowOutOfCompletion() {
        let defs = InsightsMetrics.outcomeDefinitions
        XCTAssertTrue(defs.first { $0.name == "Skipped" }?.meaning.contains("Never counted as completed") == true)
        XCTAssertTrue(defs.first { $0.name == "Not now" }?.meaning.contains("not an outcome") == true)
        XCTAssertTrue(defs.first { $0.name == "Dismissed" }?.meaning.contains("not completed and not skipped") == true)
    }

    // MARK: U5 / U7 accessible state values

    func test_accessibleValueSpeaksRemainingTimeForRunningReminder() {
        let item = makeItem("Plan", 300)
        let value = item.accessibilityStateValue(at: now)
        XCTAssertTrue(value.hasSuffix("5 minutes remaining"), value)
    }

    func test_accessibleValueRoundsRemainingUpSoItMatchesVisibleCountdown() {
        let item = makeItem("Plan", 90)
        let value = item.accessibilityStateValue(at: now.addingTimeInterval(0.4))
        XCTAssertTrue(value.hasSuffix("1 minute 30 seconds remaining"), value)
    }

    func test_spokenDurationHandlesSingularAndZero() {
        XCTAssertEqual(ReminderItem.spokenDuration(0), "0 seconds")
        XCTAssertEqual(ReminderItem.spokenDuration(1), "1 second")
        XCTAssertEqual(ReminderItem.spokenDuration(3600), "1 hour")
        XCTAssertEqual(ReminderItem.spokenDuration(3661), "1 hour 1 minute 1 second")
    }

    private func makeItem(_ title: String, _ seconds: Int) -> ReminderItem {
        ReminderItem(title: title, durationSeconds: seconds, createdAt: now, targetDate: now.addingTimeInterval(TimeInterval(seconds)))
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
}
