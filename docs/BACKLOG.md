# Backlog

## Correctness bugs

### B1 — Locale-sensitive slash dates
- **Status:** open
- **Finding:** Slash-date parsing assumes month/day order, so day-first dates can be rejected or misinterpreted.
- **Fallback-duration clarification:** The parser default is **15 minutes** (`fallbackDurationSeconds: Int = 15 * 60`). The existing invalid-date test explicitly overrides this with 600 seconds (10 minutes), so its assertion does not establish the application default. Any audit reference to the default as 10 minutes is incorrect.
- **Phase:** 1

### B2 — Bare relative dates fall back to a short duration
- **Status:** open
- **Finding:** Inputs such as bare “today” or “tomorrow” are treated as date-like without a time and can fall back to the default 15-minute duration. Planned behavior is 09:00 on the stated day.
- **Phase:** 1

### B3 — External reschedule ignored during help start
- **Status:** open
- **Finding:** An external reschedule during quiet-start/in-progress can be ignored while `helpStartChosenAt` remains set.
- **Phase:** 1

### B4 — Pause/resume during quiet start can re-alert
- **Status:** open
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
- **Status:** open
- **Finding:** ISO date parsing may accept invalid calendar dates by allowing date-component rollover (for example, February 30).
- **Phase:** 1

### B9 — Duration clamp does not clamp target date
- **Status:** open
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

## Product and operational issues

### S1 — “Elapsed Minutes” does not measure focus time
- **Status:** open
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
