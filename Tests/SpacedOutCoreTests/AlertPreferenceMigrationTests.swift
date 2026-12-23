import XCTest
@testable import SpacedOutCore

@MainActor
final class AlertPreferenceMigrationTests: XCTestCase {
    private func decodeSettings(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    func test_legacyStylesMigrateToProminentNonblockingAndKeepTheirStyle() throws {
        for legacy in ["fullScreen", "fullScreenWithPreAlert", "bannerOnly"] {
            let settings = try decodeSettings("{\"notificationStyle\":\"\(legacy)\"}")
            XCTAssertEqual(settings.alertIntensity, .prominent, legacy)
            XCTAssertEqual(settings.quietStartMode, .nonblocking, legacy)
            XCTAssertEqual(settings.notificationStyle.rawValue, legacy)
        }
    }

    func test_existingPreferencesSurviveMigrationUnchanged() throws {
        let json = """
        {
          "notificationStyle": "bannerOnly",
          "preAlertSeconds": 45,
          "presentationSafeMode": true,
          "widgetOpacity": 0.5,
          "appleRemindersSyncEnabled": false,
          "appleCalendarSyncEnabled": false,
          "accountabilityWatchdogEnabled": false,
          "launchAtLogin": true,
          "quickPresetsMinutes": [7, 12]
        }
        """
        let settings = try decodeSettings(json)
        XCTAssertEqual(settings.notificationStyle, .bannerOnly)
        XCTAssertEqual(settings.preAlertSeconds, 45)
        XCTAssertTrue(settings.presentationSafeMode)
        XCTAssertEqual(settings.widgetOpacity, 0.5, accuracy: 0.0001)
        XCTAssertFalse(settings.appleRemindersSyncEnabled)
        XCTAssertFalse(settings.appleCalendarSyncEnabled)
        XCTAssertFalse(settings.accountabilityWatchdogEnabled)
        XCTAssertTrue(settings.launchAtLogin)
        XCTAssertEqual(settings.quickPresetsMinutes, [7, 12])
    }

    func test_storedNewPreferencesOverrideLegacyStyle() throws {
        let settings = try decodeSettings(
            "{\"notificationStyle\":\"bannerOnly\",\"alertIntensity\":\"gentle\",\"quietStartMode\":\"disabled\"}"
        )
        XCTAssertEqual(settings.alertIntensity, .gentle)
        XCTAssertEqual(settings.quietStartMode, .disabled)
    }

    func test_unknownNewValuesFallBackWithoutRejectingTheWholeFile() throws {
        let settings = try decodeSettings(
            "{\"notificationStyle\":\"fullScreen\",\"alertIntensity\":\"nuclear\",\"quietStartMode\":\"ultra\",\"preAlertSeconds\":30}"
        )
        XCTAssertEqual(settings.alertIntensity, .prominent)
        XCTAssertEqual(settings.quietStartMode, .nonblocking)
        XCTAssertEqual(settings.preAlertSeconds, 30)
    }

    func test_newInstallDefaultsPreserveCurrentBehaviorAndLeaveIntegrationDefaultsUnchanged() {
        let defaults = AppSettings()
        XCTAssertEqual(defaults.alertIntensity, .prominent)
        XCTAssertEqual(defaults.quietStartMode, .nonblocking)
        // Watchdog and integration defaults are open product decisions (U6). They must not change silently.
        XCTAssertTrue(defaults.accountabilityWatchdogEnabled)
        XCTAssertTrue(defaults.appleRemindersSyncEnabled)
        XCTAssertTrue(defaults.appleCalendarSyncEnabled)
    }

    func test_newFieldsRoundTripThroughEncoding() throws {
        var settings = AppSettings()
        settings.alertIntensity = .gentle
        settings.quietStartMode = .disabled
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func test_fullAttentionIsUnavailableAndAppliesAsProminent() {
        XCTAssertFalse(AlertIntensity.fullAttention.isAvailableInCurrentBuild)
        XCTAssertEqual(AlertIntensity.fullAttention.effectiveInBuild, .prominent)
        XCTAssertTrue(AlertIntensity.fullAttention.opensWidgetWhenDue)
        XCTAssertFalse(AlertIntensity.gentle.opensWidgetWhenDue)
        XCTAssertTrue(AlertIntensity.prominent.opensWidgetWhenDue)
    }

    func test_focusedQuietStartIsUnavailableAndAppliesAsNonblocking() {
        XCTAssertFalse(QuietStartMode.focused.isAvailableInCurrentBuild)
        XCTAssertEqual(QuietStartMode.focused.effectiveInBuild, .nonblocking)
        XCTAssertTrue(QuietStartMode.focused.allowsStartAction)
        XCTAssertFalse(QuietStartMode.disabled.allowsStartAction)
        XCTAssertTrue(QuietStartMode.nonblocking.allowsStartAction)
    }

    func test_changingIntensityNeverChangesQuietStartAndViceVersa() {
        let engine = TimerEngine(clock: MutableTestClock(), store: InMemoryStateStore())
        engine.updateSettings { $0.quietStartMode = .disabled }
        engine.updateSettings { $0.alertIntensity = .gentle }
        XCTAssertEqual(engine.settings.quietStartMode, .disabled)
        XCTAssertEqual(engine.settings.alertIntensity, .gentle)

        engine.updateSettings { $0.quietStartMode = .nonblocking }
        XCTAssertEqual(engine.settings.alertIntensity, .gentle)
    }

    func test_disabledQuietStartBlocksStartActionAndRestoringItAllowsIt() {
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let engine = TimerEngine(clock: clock, store: InMemoryStateStore())
        let reminder = engine.createReminder(title: "Draft", durationSeconds: 60)
        engine.updateReminder(id: reminder.id, firstStep: "Open the document")
        clock.advance(by: 60)
        XCTAssertEqual(engine.evaluateDueReminders().map(\.id), [reminder.id])

        engine.updateSettings { $0.quietStartMode = .disabled }
        XCTAssertFalse(engine.startHelpTimer(id: reminder.id))
        XCTAssertEqual(engine.reminders.first?.status, .triggered)
        XCTAssertNil(engine.reminders.first?.helpStartChosenAt)

        engine.updateSettings { $0.quietStartMode = .nonblocking }
        XCTAssertTrue(engine.startHelpTimer(id: reminder.id))
        XCTAssertEqual(engine.reminders.first?.status, .active)
        XCTAssertNotNil(engine.reminders.first?.helpStartChosenAt)
    }
}
