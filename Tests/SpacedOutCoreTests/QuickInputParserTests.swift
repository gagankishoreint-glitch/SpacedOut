import XCTest
@testable import SpacedOutCore

final class QuickInputParserTests: XCTestCase {
    private var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDate(year: Int = 2026, month: Int = 11, day: Int = 21, hour: Int, minute: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return fixedCalendar.date(from: comps)!
    }

    func testParsesDurationSuffixAndPrefix() {
        let now = makeDate(hour: 10, minute: 0)

        let suffix = QuickInputParser.parse("tea 4m", now: now, calendar: fixedCalendar)
        XCTAssertEqual(suffix.title, "tea")
        XCTAssertEqual(suffix.target, .duration(seconds: 240))
        XCTAssertTrue(suffix.matchedExplicitTime)

        let prefix = QuickInputParser.parse("15min stretch back", now: now, calendar: fixedCalendar)
        XCTAssertEqual(prefix.title, "stretch back")
        XCTAssertEqual(prefix.target, .duration(seconds: 900))
        XCTAssertTrue(prefix.matchedExplicitTime)
    }

    func testParsesCompoundHoursAndMinutes() {
        let now = makeDate(hour: 10, minute: 0)

        let compound = QuickInputParser.parse("1h30m deep work", now: now, calendar: fixedCalendar)
        XCTAssertEqual(compound.title, "deep work")
        XCTAssertEqual(compound.target, .duration(seconds: 5400))

        let spaced = QuickInputParser.parse("review architecture for 1h 15m", now: now, calendar: fixedCalendar)
        XCTAssertEqual(spaced.title, "review architecture")
        XCTAssertEqual(spaced.target, .duration(seconds: 4500))
    }

    func testParsesSecondsAndInPreposition() {
        let now = makeDate(hour: 10, minute: 0)

        let secs = QuickInputParser.parse("plank 45s", now: now, calendar: fixedCalendar)
        XCTAssertEqual(secs.title, "plank")
        XCTAssertEqual(secs.target, .duration(seconds: 45))

        let bareIn = QuickInputParser.parse("check oven in 12", now: now, calendar: fixedCalendar)
        XCTAssertEqual(bareIn.title, "check oven")
        XCTAssertEqual(bareIn.target, .duration(seconds: 720))
    }

    func testParsesLongRelativeAndCompactDurationsWithoutShortMatches() {
        let now = makeDate(hour: 10, minute: 0)

        let twoDays = QuickInputParser.parse("check in 2 days", now: now, calendar: fixedCalendar)
        XCTAssertEqual(twoDays.title, "check")
        XCTAssertEqual(twoDays.target, .duration(seconds: 2 * 86_400))

        let compact = QuickInputParser.parse("tea 1m30s", now: now, calendar: fixedCalendar)
        XCTAssertEqual(compact.title, "tea")
        XCTAssertEqual(compact.target, .duration(seconds: 90))

        let phrase = QuickInputParser.parse("stretch in 2 hours after lunch", now: now, calendar: fixedCalendar)
        XCTAssertEqual(phrase.title, "stretch after lunch")
        XCTAssertEqual(phrase.target, .duration(seconds: 2 * 3600))
    }

    func testInvalidCalendarDateDoesNotFallThroughToClockTime() {
        let now = makeDate(hour: 10, minute: 0)
        let parsed = QuickInputParser.parse(
            "31/11 09:00 pay rent",
            now: now,
            fallbackDurationSeconds: 600,
            calendar: fixedCalendar
        )

        XCTAssertEqual(parsed.title, "31/11 09:00 pay rent")
        XCTAssertEqual(parsed.target, .duration(seconds: 600))
        XCTAssertFalse(parsed.matchedExplicitTime)
    }

    func test_B1_slashDateParsesAsDayFirst() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let parsed = QuickInputParser.parse(
            "25/11 09:00 pay rent",
            now: now,
            fallbackDurationSeconds: 600,
            calendar: fixedCalendar
        )

        XCTAssertEqual(parsed.title, "pay rent")
        XCTAssertEqual(
            parsed.target,
            .clockTime(
                targetDate: makeDate(year: 2026, month: 11, day: 25, hour: 9, minute: 0),
                secondsFromNow: 342_000
            )
        )
        XCTAssertTrue(parsed.matchedExplicitTime)
    }

    func test_B2_bareTomorrowSchedulesAtNineAM() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let parsed = QuickInputParser.parse("dentist tomorrow", now: now, calendar: fixedCalendar)
        let expectedDate = makeDate(year: 2026, month: 11, day: 22, hour: 9, minute: 0)

        // Read the parser's configured default fallback through its public parse result;
        // do not duplicate the 15-minute default in this regression test.
        let parserDefaultFallback = QuickInputParser.parse("baseline", now: now, calendar: fixedCalendar).effectiveDurationSeconds

            XCTAssertEqual(
                parsed.target,
                .clockTime(targetDate: expectedDate, secondsFromNow: 23 * 3600)
            )
            XCTAssertNotEqual(parsed.effectiveDurationSeconds, parserDefaultFallback)
            XCTAssertEqual(parsed.title, "dentist")
            XCTAssertTrue(parsed.matchedExplicitTime)
    }
    func test_B8_invalidISODateDoesNotRollIntoFollowingMonth() {
        let now = makeDate(year: 2026, month: 1, day: 10, hour: 10, minute: 0)
        let input = "2026-02-30 09:00 pay rent"
        let parsed = QuickInputParser.parse(input, now: now, calendar: fixedCalendar)
        let fallback = QuickInputParser.parse("baseline", now: now, calendar: fixedCalendar).effectiveDurationSeconds

        XCTAssertEqual(parsed.title, input)
        XCTAssertEqual(parsed.target, .duration(seconds: fallback))
        XCTAssertFalse(parsed.matchedExplicitTime)
    }

    func test_B9_farFutureCalendarDateUsesConfiguredFallback() {
        let now = makeDate(year: 2026, month: 1, day: 1, hour: 9, minute: 0)
        let input = "2027-12-31 09:00 long-range plan"
        let parsed = QuickInputParser.parse(
            input,
            now: now,
            fallbackDurationSeconds: 600,
            calendar: fixedCalendar
        )

        XCTAssertEqual(parsed.title, input)
        XCTAssertEqual(parsed.target, .duration(seconds: 600))
        XCTAssertFalse(parsed.matchedExplicitTime)
    }

    func testISODateAcceptsLeapDayAndRejectsNonLeapDay() {
        let leapNow = makeDate(year: 2024, month: 2, day: 1, hour: 10, minute: 0)
        let leap = QuickInputParser.parse("2024-02-29 09:00 leap day", now: leapNow, calendar: fixedCalendar)
        XCTAssertEqual(
            leap.target,
            .clockTime(
                targetDate: makeDate(year: 2024, month: 2, day: 29, hour: 9, minute: 0),
                secondsFromNow: Int(makeDate(year: 2024, month: 2, day: 29, hour: 9, minute: 0).timeIntervalSince(leapNow))
            )
        )

        let nonLeapNow = makeDate(year: 2025, month: 2, day: 1, hour: 10, minute: 0)
        let invalidInput = "2025-02-29 09:00 invalid leap day"
        let invalid = QuickInputParser.parse(invalidInput, now: nonLeapNow, calendar: fixedCalendar)
        XCTAssertEqual(invalid.title, invalidInput)
        XCTAssertEqual(invalid.target, .duration(seconds: 15 * 60))
        XCTAssertFalse(invalid.matchedExplicitTime)
    }

    func testNearDeadlineClockTimeUsesShortDelayAndHugeDurationFallsBackSafely() {
        let now = makeDate(hour: 10, minute: 0)
        let near = QuickInputParser.parse("at 10:00", now: now, calendar: fixedCalendar)
        XCTAssertEqual(
            near.target,
            .clockTime(targetDate: now.addingTimeInterval(15), secondsFromNow: 15)
        )

        let huge = "999999999999999999999999999999999999h"
        let parsedHuge = QuickInputParser.parse(
            huge,
            now: now,
            fallbackDurationSeconds: 600,
            calendar: fixedCalendar
        )
        XCTAssertEqual(parsedHuge.title, huge)
        XCTAssertEqual(parsedHuge.target, .duration(seconds: 600))
    }

    func testParsesBareNumberBeyond99Minutes() {
        let now = makeDate(hour: 10, minute: 0)
        let parsed = QuickInputParser.parse("150", now: now, calendar: fixedCalendar)
        XCTAssertEqual(parsed.title, "")
        XCTAssertEqual(parsed.target, .duration(seconds: 9000))
    }

    func testDoesNotMisinterpretNumbersEmbeddedInTitle() {
        let now = makeDate(hour: 10, minute: 0)
        let parsed = QuickInputParser.parse("Review PR 42", now: now, fallbackDurationSeconds: 600, calendar: fixedCalendar)
        XCTAssertEqual(parsed.title, "Review PR 42")
        XCTAssertEqual(parsed.target, .duration(seconds: 600))
        XCTAssertFalse(parsed.matchedExplicitTime)
    }

    func testParses12HourClockTimeSameDayAndRollover() {
        let morning = makeDate(hour: 10, minute: 0)
        let afternoonCall = QuickInputParser.parse("call Sam at 4:30pm", now: morning, calendar: fixedCalendar)
        XCTAssertEqual(afternoonCall.title, "call Sam")
        XCTAssertEqual(
            afternoonCall.target,
            .clockTime(targetDate: makeDate(hour: 16, minute: 30), secondsFromNow: 6 * 3600 + 30 * 60)
        )

        let evening = makeDate(hour: 18, minute: 0)
        let rollover = QuickInputParser.parse("5pm wrap up", now: evening, calendar: fixedCalendar)
        XCTAssertEqual(rollover.title, "wrap up")
        XCTAssertEqual(
            rollover.target,
            .clockTime(targetDate: makeDate(day: 22, hour: 17, minute: 0), secondsFromNow: 23 * 3600)
        )
    }

    func testParses24HourClockTime() {
        let morning = makeDate(hour: 9, minute: 0)
        let standup = QuickInputParser.parse("at 16:45 standup", now: morning, calendar: fixedCalendar)
        XCTAssertEqual(standup.title, "standup")
        XCTAssertEqual(
            standup.target,
            .clockTime(targetDate: makeDate(hour: 16, minute: 45), secondsFromNow: 7 * 3600 + 45 * 60)
        )
    }

    func testParsesCalendarDateExpressions() {
        // 2026-11-21 10:00 UTC is a Saturday
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)

        let tomorrow = QuickInputParser.parse("dentist tomorrow 9am", now: now, calendar: fixedCalendar)
        XCTAssertEqual(tomorrow.title, "dentist")
        XCTAssertEqual(
            tomorrow.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 22, hour: 9, minute: 0), secondsFromNow: 23 * 3600)
        )

        let monthDay = QuickInputParser.parse("demo nov 25 at 2:30pm", now: now, calendar: fixedCalendar)
        XCTAssertEqual(monthDay.title, "demo")
        XCTAssertEqual(
            monthDay.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 25, hour: 14, minute: 30), secondsFromNow: 4 * 86400 + 4 * 3600 + 1800)
        )

        let weekday = QuickInputParser.parse("mon 8:15am sync", now: now, calendar: fixedCalendar)
        XCTAssertEqual(weekday.title, "sync")
        XCTAssertEqual(
            weekday.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 23, hour: 8, minute: 15), secondsFromNow: 2 * 86400 - 3600 - 2700)
        )

        let slashDate = QuickInputParser.parse("12/01 14:00 pay rent", now: now, calendar: fixedCalendar)
        XCTAssertEqual(slashDate.title, "pay rent")
        XCTAssertEqual(
            slashDate.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 12, day: 1, hour: 14, minute: 0), secondsFromNow: 10 * 86400 + 4 * 3600)
        )
    }

    func testPreviewAndTargetDateUseSuppliedLocale() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 14)))
        let target = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14)))
        let item = ReminderItem(title: "task", durationSeconds: 4 * 86400, createdAt: now, targetDate: target)

        for (identifier, day) in [("en_US", "Nov 25"), ("en_GB", "25 Nov")] {
            let locale = Locale(identifier: identifier)
            let parsed = QuickInputParser.parse("25/11 14:00 task", now: now, calendar: calendar, locale: locale)
            let time = target.formatted(.dateTime.locale(locale).hour().minute())

            XCTAssertEqual(parsed.target, .clockTime(targetDate: target, secondsFromNow: 4 * 86400))
            XCTAssertEqual(parsed.previewBadge(at: now, calendar: calendar, locale: locale), "\(day) \(time) · in 4d")
            XCTAssertEqual(item.formattedTargetDate(relativeTo: now, calendar: calendar, locale: locale), "\(day), \(time)")
        }
    }

    func testSlashDateAmbiguousOrderFollowsExplicitLocale() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let cases: [(identifier: String, year: Int, month: Int, day: Int)] = [
            ("en_US", 2026, 12, 1),
            ("en_GB", 2027, 1, 12),
            ("en_IN", 2027, 1, 12),
            ("ja_JP", 2026, 12, 1),
            ("de_DE", 2027, 1, 12)
        ]

        for testCase in cases {
            let parsed = QuickInputParser.parse(
                "12/01 14:00 task",
                now: now,
                fallbackDurationSeconds: 600,
                calendar: fixedCalendar,
                locale: Locale(identifier: testCase.identifier)
            )

            XCTAssertEqual(parsed.title, "task", testCase.identifier)
            guard case .clockTime(let targetDate, _) = parsed.target else {
                XCTFail("Expected a calendar target for \\(testCase.identifier)")
                continue
            }
            XCTAssertEqual(
                targetDate,
                makeDate(year: testCase.year, month: testCase.month, day: testCase.day, hour: 14, minute: 0),
                testCase.identifier
            )
        }
    }

    func testSlashDateUnambiguousOrdersOverrideLocale() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        for identifier in ["en_US", "en_GB"] {
            let locale = Locale(identifier: identifier)
            for input in ["25/11 14:00 task", "11/25 14:00 task"] {
                let parsed = QuickInputParser.parse(
                    input,
                    now: now,
                    fallbackDurationSeconds: 600,
                    calendar: fixedCalendar,
                    locale: locale
                )
                XCTAssertEqual(parsed.title, "task", "\\(identifier): \\(input)")
                guard case .clockTime(let targetDate, _) = parsed.target else {
                    XCTFail("Expected a calendar target for \\(identifier): \\(input)")
                    continue
                }
                XCTAssertEqual(
                    targetDate,
                    makeDate(year: 2026, month: 11, day: 25, hour: 14, minute: 0),
                    "\\(identifier): \\(input)"
                )
            }
        }
    }

    func testSlashDateWithBothNumbersOverTwelveIsUnreadable() {
        let now = makeDate(hour: 10, minute: 0)
        for identifier in ["en_US", "en_GB"] {
            let input = "13/13 09:00 task"
            let parsed = QuickInputParser.parse(
                input,
                now: now,
                fallbackDurationSeconds: 600,
                calendar: fixedCalendar,
                locale: Locale(identifier: identifier)
            )
            XCTAssertEqual(parsed.title, input, identifier)
            XCTAssertEqual(parsed.target, .duration(seconds: 600), identifier)
            XCTAssertFalse(parsed.matchedExplicitTime, identifier)
        }
    }

    func testSlashDateWithInvalidDayDoesNotRollIntoAnotherMonth() {
        let now = makeDate(hour: 10, minute: 0)
        for identifier in ["en_US", "en_GB"] {
            let input = "31/11 09:00 task"
            let parsed = QuickInputParser.parse(
                input,
                now: now,
                fallbackDurationSeconds: 600,
                calendar: fixedCalendar,
                locale: Locale(identifier: identifier)
            )
            XCTAssertEqual(parsed.title, input, identifier)
            XCTAssertEqual(parsed.target, .duration(seconds: 600), identifier)
            XCTAssertFalse(parsed.matchedExplicitTime, identifier)
        }
    }


    func testCharacterizesWholeInputNumbersAndRelativeWordInputs() {
        let now = makeDate(hour: 10, minute: 0)
        let cases: [(input: String, title: String, target: ParsedTarget, matchedExplicitTime: Bool)] = [
            ("at 9", "at 9", .duration(seconds: 900), false),
            ("9", "", .duration(seconds: 540), false),
            ("at 9 pm", "", .clockTime(targetDate: makeDate(hour: 21, minute: 0), secondsFromNow: 39_600), true),
            ("tomorrow at 9", "tomorrow at 9", .duration(seconds: 900), false),
            ("tomorrow 9", "tomorrow 9", .duration(seconds: 900), false),
            ("tomorrow 15", "tomorrow 15", .duration(seconds: 900), false),
            ("today", "", .duration(seconds: 900), false),
            ("tomorrow", "", .clockTime(targetDate: makeDate(day: 22, hour: 9, minute: 0), secondsFromNow: 23 * 3600), true),
            ("tmrw", "", .clockTime(targetDate: makeDate(day: 22, hour: 9, minute: 0), secondsFromNow: 23 * 3600), true),
            ("monday", "monday", .duration(seconds: 900), false),
            ("today's", "today's", .duration(seconds: 900), false),
            ("tomorrow's", "tomorrow's", .duration(seconds: 900), false),
            ("tomorrow’s", "tomorrow’s", .duration(seconds: 900), false),
            ("tomorrowland", "tomorrowland", .duration(seconds: 900), false),
            ("tomorrow morning", "tomorrow morning", .duration(seconds: 900), false),
            ("call tomorrow about the invoice", "call tomorrow about the invoice", .duration(seconds: 900), false),
            ("15", "", .duration(seconds: 900), false),
            ("1440", "", .duration(seconds: 86_400), false),
            ("1441", "1441", .duration(seconds: 900), false),
            ("0", "0", .duration(seconds: 900), false),
            ("9 call mom", "9 call mom", .duration(seconds: 900), false)
        ]

        for testCase in cases {
            let parsed = QuickInputParser.parse(testCase.input, now: now, calendar: fixedCalendar)
            XCTAssertEqual(parsed.title, testCase.title, "title for: \\(testCase.input)")
            XCTAssertEqual(parsed.target, testCase.target, "target for: \\(testCase.input)")
            XCTAssertEqual(
                parsed.matchedExplicitTime,
                testCase.matchedExplicitTime,
                "matchedExplicitTime for: \\(testCase.input)"
            )
        }
    }

    func test_B2_bareRelativeDatesAtStartOrEndScheduleAtNineAM() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let tomorrowAtNine = makeDate(year: 2026, month: 11, day: 22, hour: 9, minute: 0)
        let cases: [(input: String, title: String, targetDate: Date)] = [
            ("tomorrow", "", tomorrowAtNine),
            ("dentist tomorrow", "dentist", tomorrowAtNine),
            ("tomorrow dentist", "dentist", tomorrowAtNine)
        ]

        for testCase in cases {
            let parsed = QuickInputParser.parse(testCase.input, now: now, calendar: fixedCalendar)
            XCTAssertEqual(parsed.title, testCase.title, "title for: \\(testCase.input)")
            XCTAssertEqual(
                parsed.target,
                .clockTime(
                    targetDate: testCase.targetDate,
                    secondsFromNow: max(10, Int(testCase.targetDate.timeIntervalSince(now).rounded()))
                ),
                "target for: \\(testCase.input)"
            )
            XCTAssertTrue(parsed.matchedExplicitTime, "explicit date for: \\(testCase.input)")
        }
    }

    func test_B2_bareRelativeDateRejectsDanglingFragmentsAtEitherEdge() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let fallback = QuickInputParser.parse("baseline", now: now, calendar: fixedCalendar).effectiveDurationSeconds
        let inputs = [
            "tomorrow 9",
            "tomorrow 15",
            "tomorrow at 9",
            "tomorrow morning",
            "tomorrow afternoon",
            "tomorrow evening",
            "tomorrow night",
            "tomorrow tonight",
            "9 tomorrow",
            "15 tomorrow",
            "at 9 tomorrow",
            "morning tomorrow",
            "afternoon tomorrow",
            "evening tomorrow",
            "night tomorrow",
            "tonight tomorrow"
        ]

        for input in inputs {
            let parsed = QuickInputParser.parse(input, now: now, calendar: fixedCalendar)
            XCTAssertEqual(parsed.title, input, "title for: \\(input)")
            XCTAssertEqual(parsed.target, .duration(seconds: fallback), "target for: \\(input)")
            XCTAssertFalse(parsed.matchedExplicitTime, "explicit time for: \\(input)")
        }
    }

    func test_B2_explicitTimesStillWinForBareRelativeDates() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let nineAM = QuickInputParser.parse("tomorrow 9am", now: now, calendar: fixedCalendar)
        XCTAssertEqual(nineAM.title, "")
        XCTAssertEqual(
            nineAM.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 22, hour: 9, minute: 0), secondsFromNow: 23 * 3600)
        )
        XCTAssertTrue(nineAM.matchedExplicitTime)

        let twoPM = QuickInputParser.parse("tomorrow 14:00", now: now, calendar: fixedCalendar)
        XCTAssertEqual(twoPM.title, "")
        XCTAssertEqual(
            twoPM.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 22, hour: 14, minute: 0), secondsFromNow: 28 * 3600)
        )
        XCTAssertTrue(twoPM.matchedExplicitTime)
    }

    func test_D1_bareTodayAfterNineUsesFallbackAndShowsPreviewNotice() {
        let afterNine = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let parsed = QuickInputParser.parse(
            "today",
            now: afterNine,
            fallbackDurationSeconds: 1_800,
            calendar: fixedCalendar
        )

        XCTAssertEqual(parsed.title, "")
        XCTAssertEqual(parsed.target, .duration(seconds: 1_800))
        XCTAssertFalse(parsed.matchedExplicitTime)
        XCTAssertEqual(parsed.previewNotice, "9:00 AM has passed")
        XCTAssertEqual(parsed.previewBadge(at: afterNine, calendar: fixedCalendar), "9:00 AM has passed · 30m")
    }

    func test_D1_bareTodayBeforeNineStillSchedulesAtNine() {
        let beforeNine = makeDate(year: 2026, month: 11, day: 21, hour: 8, minute: 30)
        let parsed = QuickInputParser.parse("today", now: beforeNine, calendar: fixedCalendar)

        XCTAssertEqual(parsed.title, "")
        XCTAssertEqual(
            parsed.target,
            .clockTime(targetDate: makeDate(year: 2026, month: 11, day: 21, hour: 9, minute: 0), secondsFromNow: 1_800)
        )
        XCTAssertTrue(parsed.matchedExplicitTime)
        XCTAssertNil(parsed.previewNotice)
    }

    func test_D2_bareNumbersNeverBecomeClockTimesButExplicitFormsDo() {
        let now = makeDate(year: 2026, month: 11, day: 21, hour: 10, minute: 0)
        let fallback = QuickInputParser.parse("baseline", now: now, calendar: fixedCalendar).effectiveDurationSeconds

        for input in ["tomorrow 9", "tomorrow 12", "tomorrow 15"] {
            let parsed = QuickInputParser.parse(input, now: now, calendar: fixedCalendar)
            XCTAssertEqual(parsed.title, input, "title for: \\(input)")
            XCTAssertEqual(parsed.target, .duration(seconds: fallback), "target for: \\(input)")
            XCTAssertFalse(parsed.matchedExplicitTime, "explicit time for: \\(input)")
        }

        for input in ["tomorrow 9:00", "tomorrow 9am"] {
            let parsed = QuickInputParser.parse(input, now: now, calendar: fixedCalendar)
            XCTAssertEqual(parsed.title, "")
            XCTAssertEqual(
                parsed.target,
                .clockTime(
                    targetDate: makeDate(year: 2026, month: 11, day: 22, hour: 9, minute: 0),
                    secondsFromNow: 23 * 3600
                ),
                "target for: \\(input)"
            )
            XCTAssertTrue(parsed.matchedExplicitTime, "explicit time for: \\(input)")
        }
    }
}
