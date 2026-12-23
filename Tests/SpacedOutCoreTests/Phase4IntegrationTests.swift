import XCTest
@testable import SpacedOutCore

/// Phase 4 completion pass: fallback routing, the pre-alert overlap, and parser fallback feedback.
@MainActor
final class Phase4IntegrationTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 21 Nov 2026, 10:00 UTC: after the 09:00 default, so bare "today" takes the past-9 path.
    private var now: Date {
        utc.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 10, minute: 0))!
    }

    private func settings(
        intensity: AlertIntensity = .gentle,
        displayMode: DisplayMode = .widgetAndMenuBar,
        safeMode: Bool = false
    ) -> AppSettings {
        var value = AppSettings()
        value.alertIntensity = intensity
        value.displayMode = displayMode
        value.presentationSafeMode = safeMode
        return value
    }

    // MARK: Alert fallback routing (U1 integration)

    func test_gentleWithDeliveredBannerKeepsWidgetClosed() {
        XCTAssertFalse(AlertPresentationPolicy.opensWidgetWhenDue(settings: settings(intensity: .gentle), banner: .available))
    }

    func test_gentleWithUndeliverableBannerOpensWidgetAsFallback() {
        XCTAssertTrue(AlertPresentationPolicy.opensWidgetWhenDue(settings: settings(intensity: .gentle), banner: .unavailable))
    }

    func test_prominentOpensWidgetWhetherOrNotBannerDelivers() {
        XCTAssertTrue(AlertPresentationPolicy.opensWidgetWhenDue(settings: settings(intensity: .prominent), banner: .available))
        XCTAssertTrue(AlertPresentationPolicy.opensWidgetWhenDue(settings: settings(intensity: .prominent), banner: .unavailable))
    }

    func test_menuBarOnlyNeverOpensWidgetEvenWhenBannerFails() {
        XCTAssertFalse(AlertPresentationPolicy.opensWidgetWhenDue(
            settings: settings(intensity: .gentle, displayMode: .menuBarOnly), banner: .unavailable
        ))
    }

    func test_safeModeSuppressesWidgetEvenWhenBannerFails() {
        XCTAssertFalse(AlertPresentationPolicy.opensWidgetWhenDue(
            settings: settings(intensity: .prominent, safeMode: true), banner: .unavailable
        ))
    }

    func test_fullAttentionAppliesAsProminentForRouting() {
        XCTAssertTrue(AlertPresentationPolicy.opensWidgetWhenDue(
            settings: settings(intensity: .fullAttention), banner: .available
        ))
    }

    // MARK: Pre-alert overlap with notificationStyle

    func test_preAlertIsDerivedFromLegacyStyles() {
        var value = AppSettings()
        value.notificationStyle = .fullScreenWithPreAlert
        XCTAssertTrue(value.preAlertCountdownEnabled)
        value.notificationStyle = .bannerOnly
        XCTAssertFalse(value.preAlertCountdownEnabled)
        value.notificationStyle = .fullScreen
        XCTAssertFalse(value.preAlertCountdownEnabled)
    }

    func test_turningPreAlertOnAndOffWritesOnlyCountdownMeaning() {
        var value = AppSettings()
        value.notificationStyle = .bannerOnly
        value.setPreAlertCountdownEnabled(true)
        XCTAssertEqual(value.notificationStyle, .fullScreenWithPreAlert)
        value.setPreAlertCountdownEnabled(false)
        XCTAssertEqual(value.notificationStyle, .bannerOnly)
    }

    func test_turningOffLegacyFullScreenLeavesItUnchanged() {
        var value = AppSettings()
        value.notificationStyle = .fullScreen
        value.setPreAlertCountdownEnabled(false)
        XCTAssertEqual(value.notificationStyle, .fullScreen, "Legacy value must not be rewritten without an explicit change")
    }

    func test_preAlertToggleDoesNotChangeIntensityOrQuietStart() {
        var value = AppSettings()
        value.alertIntensity = .gentle
        value.quietStartMode = .disabled
        value.setPreAlertCountdownEnabled(true)
        value.setPreAlertCountdownEnabled(false)
        XCTAssertEqual(value.alertIntensity, .gentle)
        XCTAssertEqual(value.quietStartMode, .disabled)
    }

    // MARK: Parser fallback feedback (U4 correction)

    func test_sentenceWithTodayIsNotBlockedAndIsNoticed() {
        let parsed = QuickInputParser.parse("Send report today to Sam", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertNil(parsed.invalidDateReason, "A bare day word in a title must not block submission")
        XCTAssertEqual(parsed.previewNotice, "No time was read from \"today\"")
        XCTAssertEqual(parsed.target, .duration(seconds: 900), "Outcome unchanged: default timer")
        XCTAssertFalse(parsed.matchedExplicitTime)
        XCTAssertEqual(CaptureFeedback.make(for: parsed, rawInput: "Send report today to Sam").level, .notice)
    }

    func test_danglingTomorrowFragmentKeepsFallbackAndIsNoticed() {
        let parsed = QuickInputParser.parse("tomorrow morning", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertNil(parsed.invalidDateReason)
        XCTAssertEqual(parsed.target, .duration(seconds: 900))
        XCTAssertNotNil(parsed.previewNotice)
    }

    func test_possessiveTodayIsNotNoticed() {
        let parsed = QuickInputParser.parse("today's plan", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertNil(parsed.previewNotice)
        XCTAssertNil(parsed.invalidDateReason)
    }

    func test_strictInvalidISODateStillBlocksWithoutNotice() {
        let parsed = QuickInputParser.parse("Ship 2026-02-30", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertEqual(parsed.invalidDateReason, ParsedReminderInput.unreadableDateReason)
        XCTAssertNil(parsed.previewNotice)
        XCTAssertEqual(CaptureFeedback.make(for: parsed, rawInput: "Ship 2026-02-30").level, .invalid)
    }

    func test_outOfRangeMinutesAreNoticedWithSameOutcome() {
        let parsed = QuickInputParser.parse("1441", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertEqual(parsed.title, "1441")
        XCTAssertEqual(parsed.target, .duration(seconds: 900))
        XCTAssertFalse(parsed.matchedExplicitTime)
        XCTAssertEqual(parsed.previewNotice, "Minutes must be from 1 to 1440")
        XCTAssertNil(parsed.invalidDateReason)
    }

    func test_inRangeMinutesHaveNoNotice() {
        let parsed = QuickInputParser.parse("1440", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertEqual(parsed.target, .duration(seconds: 86_400))
        XCTAssertNil(parsed.previewNotice)
    }

    func test_plainTitleHasNoNotice() {
        let parsed = QuickInputParser.parse("Stretch", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertNil(parsed.previewNotice)
        XCTAssertNil(parsed.invalidDateReason)
    }

    func test_dayWordWithExplicitTimeStillResolvesWithoutNotice() {
        let parsed = QuickInputParser.parse("dentist tomorrow 9am", now: now, fallbackDurationSeconds: 900, calendar: utc)
        XCTAssertTrue(parsed.matchedExplicitTime)
        XCTAssertNil(parsed.previewNotice)
    }
}
