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
- **Status:** confirmed, test exists: `test_B3_externalRescheduleDuringHelpStartIsApplied`
- **Finding:** An external reschedule during quiet-start/in-progress can be ignored while `helpStartChosenAt` remains set.
- **Phase:** 1

### B4 — Pause/resume during quiet start can re-alert
- **Status:** confirmed, test exists: `test_B4_resumingDuringHelpStartDoesNotImmediatelyAlert`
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
- **Status:** confirmed, test exists: `test_B8_invalidISODateDoesNotRollIntoFollowingMonth`
- **Finding:** ISO date parsing may accept invalid calendar dates by allowing date-component rollover (for example, February 30).
- **Phase:** 1

### B9 — Duration clamp does not clamp target date
- **Status:** confirmed, test exists: `test_B9_farFutureISODateClampsScheduledTarget`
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

## Parser decisions needed for Phase 1

### D1 — Bare “today” after the 09:00 default has passed
- **Status:** decision needed (Phase 1)
- **Question:** If the user enters a bare “today” after 09:00, the default target time is already in the past. What should the preview and scheduling behavior be?
- **Options:**
  - **A (recommended):** Flag “09:00 has passed” in the preview and use the default fallback duration.
  - **B:** Roll the target to 09:00 tomorrow.
  - **C:** Fire immediately.
- **Decision:** Awaiting owner decision. Do not implement in Phase 0.

### D2 — Bare numeric hour in “tomorrow 9”
- **Status:** decision needed (Phase 1)
- **Question:** How should “tomorrow 9” be interpreted when the number has no am/pm marker or colon?
- **Options:**
  - **A:** Treat it as 09:00.
  - **B:** Flag it as unreadable and use the default fallback duration.
- **Decision:** Awaiting owner decision. Do not implement in Phase 0.

## Product and operational issues

### S1 — “Elapsed Minutes” does not measure focus time
- **Status:** confirmed, test exists: `test_S1_elapsedMinutesExcludeScheduledWaitingTime`
- **Metric assumption to confirm in Phase 3:** The regression assumes the replacement metric measures active focus/engagement time and excludes scheduled waiting. Completing at the due instant therefore contributes zero focus minutes. The current `dailyStats(for:calendar:).totalElapsedMinutes` reports 60 minutes in that scenario.
- **Finding:** The current value measures time from reminder creation to completion, including time before a scheduled reminder becomes due. Planned replacement metrics are defined in Phase 3.
- **Phase:** 0 regression test; Phase 3 replacement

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
