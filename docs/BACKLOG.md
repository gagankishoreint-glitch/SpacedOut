# Backlog

## Correctness bugs

### B1 — Locale-sensitive slash dates
- **Status:** confirmed, test exists: `test_B1_slashDateParsesAsDayFirst`
- **Finding:** Slash-date parsing assumes month/day order, so day-first dates can be rejected or misinterpreted.
- **Fallback-duration clarification:** The parser default is **15 minutes** (`fallbackDurationSeconds: Int = 15 * 60`). The existing invalid-date test explicitly overrides this with 600 seconds (10 minutes), so its assertion does not establish the application default. Any audit reference to the default as 10 minutes is incorrect.
- **Phase:** 1

### B2 — Bare relative dates fall back to a short duration
- **Status:** confirmed, test exists: `test_B2_bareTomorrowSchedulesAtNineAM`
- **Finding:** Inputs such as bare “today” or “tomorrow” are treated as date-like without a time and can fall back to the default 15-minute duration. Planned behavior is 09:00 on the stated day.
- **Phase:** 1

### B3 — External reschedule ignored during help start
- **Status:** local correction implemented; verification blocked because this environment has no Swift toolchain. Keep `XCTExpectFailure` until the regression passes on macOS.
- **Regressions:** `test_B3_externalRescheduleDuringHelpStartIsApplied` and `test_B3_externalDueRescheduleClearsHelpStartAndTriggers` (future and already-due reschedules).
- **Finding:** An external reschedule during quiet-start/in-progress can be ignored while `helpStartChosenAt` remains set.
- **Phase:** 1

### B4 — Pause/resume during quiet start can re-alert
- **Status:** local engine correction, remaining-time/queue assertions, and Pause/Resume controls in the full-screen alert and floating row implemented; verification blocked because this environment has no Swift toolchain. Keep `XCTExpectFailure` until the regression passes on macOS.
- **Regressions:** `test_B4_resumingDuringHelpStartDoesNotImmediatelyAlert`; `testPausedQuietStartDoesNotBlockUnrelatedDueReminder`.
- **Queue behavior:** paused Starting entries are tracked separately from active quiet-start blockers; an unrelated due reminder remains eligible for its alert.
- **Manual verification:** confirm the full-screen alert remains available for the paused item when no other due alert is active, that a newly due item takes priority, and both surfaces show the same paused/resumed state.
- **[VERIFY]** Confirm the user-facing UI can reach this pause/resume sequence during help-start.
- **Finding:** Pausing during quiet-start/in-progress may persist an incorrect remaining duration; resuming can cause an alert to re-trigger almost immediately.
- **Phase:** 1

### B5 — Full-screen alert has no honest skip outcome
- **Status:** open
- **Finding:** The alert flow lacks a distinct skip/dismiss outcome; using completion as an escape hatch can record false completion.
- **Phase:** 2

### B6 — Quiet start is not quiet
- **Status:** open
- **Finding:** Quiet start currently uses a screen-saver-level full-screen panel across displays and can block clicks and keyboard input.
- **Phase:** 2

### B7 — Alert accepts primary-action keys immediately
- **Status:** open
- **Finding:** Space/Return can trigger the primary action immediately after the alert opens. Planned behavior includes a one-second input guard and Return-only activation.
- **Phase:** 2

### B8 — ISO date parser does not validate round-trip dates
- **Status:** local calendar-component round-trip validation implemented; verification blocked because this environment has no Swift toolchain. Keep `XCTExpectFailure` until the invalid-date regression passes on macOS.
- **Regression:** `test_B8_invalidISODateDoesNotRollIntoFollowingMonth`; added leap-day/non-leap-day coverage.
- **Finding:** ISO date parsing may accept invalid calendar dates by allowing date-component rollover (for example, February 30).
- **Phase:** 1

### B9 — Duration clamp does not clamp target date
- **Status:** parser fallback for dates more than 365 days ahead and the TimerEngine target clamp are implemented locally. Verification blocked because this environment has no Swift toolchain; keep the direct-engine `XCTExpectFailure` until it passes on macOS.
- **Regressions:** `test_B9_farFutureCalendarDateUsesConfiguredFallback` covers parser policy; `test_B9_farFutureTargetClampsScheduledTarget` covers the engine backstop with an absolute `Date` target.
- **Finding:** Parsed duration is capped at 365 days, but the corresponding target date is not consistently capped.
- **Phase:** 1

### B10 — Adjust-remaining baseline during started state
- **Status:** open
- **Finding:** Adjusting remaining time after a reminder has started uses a two-minute remainder baseline. Intended semantics need to be documented and tested.
- **Phase:** 1

### B11 — Snooze does not validate reminder status
- **Status:** open
- **Finding:** `snoozeReminder` does not verify the reminder's current status before applying snooze behavior.
- **Phase:** 1

## Phase 1 parser decisions

### D1 — Bare “today” after the 09:00 default has passed
- **Decision:** A.
- **Behavior:** Flag “9:00 AM has passed” in the preview and use the configured fallback duration. Do not roll the target to tomorrow or fire immediately.

### D2 — Bare numeric input is never a clock time
- **Decision:** A bare number is never a clock time. When it is the entire input, it is a duration in minutes (existing behavior, 0 < n <= 1440). Otherwise it is title text.
- **Clock-time forms:** Only colon forms and explicit am/pm forms are clock times. Do not interpret bare 13–23 as 24-hour times.
- **Compatibility:** Keep the existing behavior for “at 9”; do not silently change it.
- **Phase 1 verification:** Whole-input numbers in the accepted range remain minute durations; bare numbers in other inputs are not clock times and remain part of the title. Only colon and explicit am/pm forms are recognized as clock times. No bare 13–23 interpretation is added.

### D3 — Dates more than 365 days ahead
- **Decision:** The parser treats dates more than 365 days ahead as unreadable and uses the configured fallback duration.
- **Implementation status:** parser policy implemented locally; regression added but not yet run on macOS.
- **Backstop:** Keep the engine's target-date clamp as a defensive backstop, tested independently using an absolute `Date` target.

### D4 — Default time for bare relative dates
- **Decision:** Use a named 09:00 constant.
- **Deferred:** Making the default time user-configurable is deferred; do not add a setting in Phase 1.

### D5 — Slash-date disambiguation
- **Decision:** Unambiguous slash dates take precedence: if the first number is greater than 12, parse day-first; if the second number is greater than 12, parse month-first. When both numbers are 12 or less, use the injected locale to decide.
- **Preview:** Display the resolved date with a month name (for example, “Sat, 12 Nov”).

## Product and operational issues

### S1 — “Elapsed Minutes” does not measure focus time
- **Status:** confirmed, expected-failure test exists: `test_S1_elapsedMinutesExcludeScheduledWaitingTime`
- **Phase 1 disposition:** Keep the expected-failure test unchanged through Phase 1.
- **Phase 3 disposition:** Rewrite the test in Phase 3. Its current focus-time assumption conflicts with the planned replacement metrics: Planned minutes, Started-within-10-min rate, and Median time-to-start. Do not treat the current assertion as the final metric specification.
- **Finding:** The current `dailyStats(for:calendar:).totalElapsedMinutes` reports 60 minutes for a reminder completed at its scheduled due instant. The planned replacement metrics are defined in Phase 3.
- **Phase:** Phase 0 regression test; Phase 3 metric replacement and test rewrite

### S2 — CI runner availability and workflow verification
- **Status:** in progress
- **Finding:** `macos-14` runner jobs were cancelled before scheduling in three observed runs; the cause is unknown. `macos-15` and `macos-latest` scheduled and completed diagnostic probe jobs normally.
- **Current configuration:** CI uses `macos-15` for the Swift build and test job.
- **Verification status:** baseline `swift build` and `swift test` passed on macOS 15.8.3 / Xcode 16.4 / Swift 6.1.2. The CI runner uses Swift 5 language mode as configured by the package; macOS 14 runtime behavior still requires Mac QA.
- **Follow-up:** retain the `macos-14` cancellation as an open question. Do not infer whether it is capacity, policy, or an intermittent runner issue from the available evidence.

### S3 — Aggressive defaults and permission timing
- **Status:** open
- **Finding:** Current defaults include watchdog enabled, sync enabled, permission prompts at launch, multiple alerts, and blocked Command-Q behavior. Planned default changes apply only to new installs and must preserve existing users' settings.
- **Phase:** 6a

### S4 — Signing and notarization
- **Status:** open
- **Finding:** Current distribution uses ad-hoc signing and does not yet establish hardened-runtime Developer ID signing and notarization.
- **Phase:** 6b

### S5 — Plaintext local state and activity titles
- **Status:** open
- **Finding:** Local state and activity-log titles are stored in plaintext. Add optional title redaction and clearly disclose local storage behavior.
- **Phase:** 3

## Compiler and concurrency warnings

### BUG-101 — BrandLogo static NSImage Sendable warnings
- **Status:** open
- **Severity:** minor
- **Location:** `Sources/SpacedOutApp/Design/BrandLogo.swift`
- **Finding:** Static `NSImage?` properties `cachedSourceImage` and `cachedAppIconImage` produce concurrency-safety warnings because `NSImage` is non-Sendable.
- **Note:** Harmless in the current Swift 5 language mode; these warnings would become errors under Swift 6 language mode. Log only; do not fix as part of Phase 0.

### BUG-102 — EventKit store actor-isolation warnings
- **Status:** open
- **Severity:** minor
- **Location:** `Sources/SpacedOutApp/Services/AppleRemindersService.swift`
- **Finding:** `requestFullAccessToReminders()` and `requestFullAccessToEvents()` warn that sending the main-actor-isolated `EKEventStore` across actor boundaries risks data races.
- **Note:** Harmless in the current Swift 5 language mode; these warnings would become errors under Swift 6 language mode. Log only; do not fix as part of Phase 0.

### BUG-103 — Slash dates with an explicit year are unreadable
- **Status:** open; feature gap, not part of Phase 1 implementation
- **Severity:** minor
- **Location:** `Sources/SpacedOutCore/QuickInputParser.swift`
- **Finding:** Slash-date inputs that include an explicit year (for example, `25/11/2026 09:00`) are not supported by the current slash-date grammar and fall back to the reminder title plus fallback duration.
- **Disposition:** Log only. Do not implement explicit-year slash-date parsing as part of B2 or Phase 1.

### BUG-104 — B9 test depends on machine time zone
- **Status:** open; minor; report-only, do not fix now
- **Location:** `Tests/SpacedOutCoreTests/TimerEngineTests.swift` (`test_B9_farFutureTargetClampsScheduledTarget`)
- **Finding:** The former quick-input-based regression depended on host time-zone interpretation of its ISO target.
- **Disposition:** The local B9 regression now tests TimerEngine with an absolute `Date` target, avoiding host time-zone parsing. This test has not run because Swift is unavailable in the current environment.

### BUG-105 — Core date formatters use the process locale
- **Status:** open; minor; report-only
- **Location:** `Sources/SpacedOutCore/QuickInputParser.swift` (`ParsedReminderInput.formatTarget`) and `Sources/SpacedOutCore/Models.swift` (`ReminderItem.formattedTargetDate`)
- **Finding:** Both display-formatting paths use `Locale.current` for short time and localized month formatting. Their output can vary with the host's locale even when the calendar is injected.
- **Disposition:** Do not change during B2. Pass an explicit locale through the parse-preview and date-display formatting path in the parse-preview step, with deterministic locale coverage.
