# Backlog

## SpacedOut 1.0 execution

Use [SPACEDOUT_1.0_EXECUTION_PLAN.md](SPACEDOUT_1.0_EXECUTION_PLAN.md) for the phase sequence, completion evidence package, macOS CI strategy, consolidated deferred QA gate, and release-readiness criteria. The current Phase 2 work remains an unverified local candidate until macOS CI passes on the exact candidate commit.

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
- **Status:** source-reviewed implementation; automated verification pending
- **Finding:** The alert flow lacked a distinct skip outcome. A persisted `skipped` history outcome, explicit Skip controls, and v4 event timing fields are implemented in the local candidate without treating Skip as completion or sync deletion. Linked Apple items are intentionally left untouched; current reconciliation only walks local pending reminders and does not import an absent skipped record.
- **Timing semantics:** `alertShownAt` records the first native notification-request submission time, not confirmed OS display. `timeToActionSeconds` is measured from that submission timestamp to the first recorded user action. Request failure clears the proxy timestamp before a retry.
- **Phase:** 2
- **Manual QA:** Run through Skip from due and Starting alerts; verify it disappears from the active queue, appears as Skipped in history, does not increment completed stats, and repeated Apple sync does not complete or delete the external task.

### B6 — Quiet start is not quiet
- **Status:** source-reviewed non-blocking notification/widget implementation; macOS CI and interaction verification pending
- **Finding:** Ordinary due and Starting reminders use native notification banners and the floating widget/menu-bar surface; the blocking panel is retained only for the explicit keyboard-guard preview. Legacy notification-style raw values remain decodable, but labels now explain the non-blocking behavior.
- **Delivery bookkeeping:** `submittedAlertReminderIDs` deduplicates in-flight/successful request submissions within one app process; it is not confirmation of display or exactly-once delivery. Outstanding triggered reminders are submitted again after restart. An asynchronous request error removes the ID and clears the submission-time proxy timestamp only if its per-attempt token is still current; stale callbacks cannot clear a newer attempt. There is no automatic retry in the same process.
- **Manual verification:** Use `docs/PHASE2_MANUAL_QA.md` to verify notification ordering, widget actions, Spaces, app focus, and multiple due items on macOS.
- **Phase:** 2

### B7 — Alert accepts primary-action keys immediately
- **Status:** source-reviewed keyboard policy with regression added; tests and macOS preview verification pending
- **Finding:** Ordinary reminders now use native notification actions and the nonactivating widget, so the app installs no local keyboard monitor for ordinary alerts. The explicit keyboard-guard preview retains a deterministic one-second guard for unmodified, non-repeating Return/Enter; Space never activates, and switching preview IDs resets it.
- **Phase:** 2

### B8 — ISO date parser does not validate round-trip dates
- **Status:** local calendar-component round-trip validation implemented; verification blocked because this environment has no Swift toolchain. Keep `XCTExpectFailure` until the invalid-date regression passes on macOS.
- **Regression:** `test_B8_invalidISODateDoesNotRollIntoFollowingMonth`; added leap-day/non-leap-day coverage.
- **Finding:** ISO date parsing may accept invalid calendar dates by allowing date-component rollover (for example, February 30).
- **Phase:** 1

### B9 — Duration clamp does not clamp target date
- **Status:** parser fallback and target clamps on creation and edit are implemented locally. Verification blocked because this environment has no Swift toolchain.
- **Regressions:** `test_B9_farFutureCalendarDateUsesConfiguredFallback` covers parser policy; `test_B9_farFutureTargetClampsScheduledTarget` now covers both creation and editing with an absolute `Date` target.
- **Finding/root cause:** Parsed duration is capped at 365 days, but target-date edits previously only had a lower bound and could leave the target years in the future while `durationSeconds` said 365 days.
- **Phase:** 1

### B10 — Adjust-remaining baseline during started state
- **Status:** locally fixed; regression added; execution blocked pending macOS Swift tests.
- **Finding/root cause:** Active Starting adjustment calculated the quiet countdown remainder, then discarded `helpStartChosenAt` and rewrote the scheduled target, silently changing the timer into an ordinary scheduled reminder.
- **Fix:** Shift the quiet-start origin by the requested delta, preserving the original target and planned duration. Regression asserts the adjusted countdown, state, and unchanged outcome baseline.
- **Phase:** 1

### B11 — Snooze does not validate reminder status
- **Status:** locally fixed; regression added; execution blocked pending macOS Swift tests.
- **Finding/root cause:** `snoozeReminder` accepted any extant reminder, including scheduled or paused ones; it now permits only Due (`triggered`) and Starting (active with `helpStartChosenAt`) states, matching the proposed eligibility rule. Snooze returns both eligible states to Scheduled active state; scheduled/due/Starting tests cover transitions.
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
- **Status:** definition implemented in source (Phase 5, C). The definitional test `test_S1_recordedMinutesAreClockTimeAndFocusIsNotRecorded` (unwrapped) asserts 60 recorded minutes. The original wrapped test `test_S1_elapsedMinutesExcludeScheduledWaitingTime` is restored verbatim, because a passing assertion cannot sit inside `XCTExpectFailure`. The wrapped test is removed only after the definitional test passes on macOS CI. Not compiled or run. The metric definition awaits approval (`docs/PHASE5_METRICS.md`).
- **Original status:** confirmed, expected-failure test existed as `test_S1_elapsedMinutesExcludeScheduledWaitingTime`
- **Phase 1 disposition:** Keep the expected-failure test unchanged through Phase 1.
- **Phase 3 disposition:** Rewrite the test in Phase 3. Its current focus-time assumption conflicts with the planned replacement metrics: Planned minutes, Started-within-10-min rate, and Median time-to-start. Do not treat the current assertion as the final metric specification.
- **Finding:** The current `dailyStats(for:calendar:).totalElapsedMinutes` reports 60 minutes for a reminder completed at its scheduled due instant. The planned replacement metrics are defined in Phase 3.
- **Phase 5 disposition:** Recorded minutes is labelled as clock time from creation to Complete. Focus time is not recorded, and no focus value is shown. Minutes are summed in whole seconds, so short reminders are no longer rounded up to one minute each.
- **Phase:** Phase 0 regression test; Phase 3 metric replacement and test rewrite; Phase 5 resolution (source-reviewed)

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

## Phase 4 interface items (U1–U7)

Source-reviewed, not compiled or run (no Swift toolchain in this environment). Details: `DESIGN_SYSTEM.md` §6 and §10.

### U1 — Alert intensity separated from quiet-start mode
- **Status:** implemented (source-reviewed). New `AlertIntensity` and `QuietStartMode` settings; legacy `notificationStyle` migrates to Prominent and Nonblocking, preserving current behavior. Defaults unchanged in code.
- **Open:** default proposals (Gentle; Nonblocking) need a decision. `notificationStyle` overlap resolved in the completion pass: it now means only the pre-alert countdown.
- **Tests:** `AlertPreferenceMigrationTests` (10, not run).

### U2 — Today Next and Upcoming sections
- **Status:** implemented (source-reviewed). `TodayLayout` groups the engine's existing order.
- **Open:** visual review at widget and popover sizes.
- **Tests:** two order tests in `Phase4PresentationTests` (not run).

### U3 — Insights terminology and definitions
- **Status:** implemented (source-reviewed). Tiles renamed; "Recorded minutes" is explicitly not focus time; the rate is withheld below three completed reminders; a visible definitions disclosure is added.
- **Phase 5 update:** definitions are visible in Insights, with a caption above the tiles. The S1 wrapper is kept (see S1); a definitional test is added alongside it (source-reviewed, not compiled). Open: approval of `docs/PHASE5_METRICS.md`.
- **Tests:** five definition tests in `Phase4PresentationTests` (not run).

### U4 — Capture correction and fallback announcements
- **Status:** implemented (source-reviewed). Invalid dates block submission with a message and keep the text; the past-9 AM fallback is announced; nothing is created on a blocked submit.
- **Open:** other silent parser fallbacks are not yet audited. Announcement delivery is unverified.
- **Tests:** five tests in `Phase4PresentationTests` (not run). B8 and B9 assertions unchanged.

### U5 — Timer accessibility value and adjustment undo
- **Status:** implemented (source-reviewed). Row value combines state and spoken time; pause control labels corrected; one-step Undo for ten seconds, rejected on any other change.
- **Open:** ten-second window is a proposal.
- **Tests:** `TimerAdjustmentUndoTests` (9) and three accessible-value tests (not run).

### U6 — Interaction and visual consistency audit
- **Status:** source-reviewed complete for the audit scope (Phase 4 completion pass). Hover-only controls removed: Today quick-adjust pills, History Run Again and Remove, and the row pause icon dimming. The widget's “Done” is now “Complete”. Undo sits beside the adjustments that create it.
- **Open:** visual review of row heights (adjustment controls are always visible), History row width, and Insights truncation at widget and popover sizes. No runtime or screenshot check was done.
- **Decisions left open:** alert intensity default (Gentle proposed), watchdog default, Apple Reminders and Calendar defaults, quiet-start duration. No defaults were changed.
- **Detail:** `DESIGN_SYSTEM.md` §11.

### U7 — Terminology, VoiceOver, keyboard
- **Status:** source-reviewed complete for labels, terminology, and Settings states. Static scan of every button in the app: two icon-only gaps fixed (History “Remove from history”; row “Cancel and remove timer”). Settings now shows notifications-off from current system authorization; permission, sync, and persistence errors are shown in place.
- **Open:** runtime VoiceOver traversal and Full Keyboard Access order on macOS; “Still open” semantics; Settings focus order.
- **Tests:** none can cover VoiceOver output. Static scan only.
- **Detail:** `DESIGN_SYSTEM.md` §11.

### Integration review (Phase 4 completion pass)
- **Fixed:** under Gentle, a banner that cannot be delivered now opens the widget as the fallback (`AlertPresentationPolicy`; 6 tests).
- **Fixed:** the denied-permission copy and a stale authorization state. Authorization is refreshed from the system.
- **Fixed (U4 regression):** a title containing today or tomorrow was blocked. Now a non-blocking notice, with the same outcome as before.
- **Resolved:** the `notificationStyle` and `alertIntensity` overlap. `notificationStyle` now means only the pre-alert countdown; legacy values are kept (4 tests).
- **Parser:** out-of-range minutes and day-word fallbacks now get notices; strict invalid dates still block (`Phase4IntegrationTests`, 8 parser tests).
- **Residual:** a notification Dismiss leaves the reminder queued, visible only in the menu-bar bell or the widget. Safe Mode suppresses the widget even when a banner fails, by design.

## Phase 2 candidate regressions

### MD-1 — Due alert shown on the first display only (fixed in source; unverified)
- **Finding:** the Phase 2 candidate built the alert with `NSScreen.screens.prefix(1)`, so a reminder appeared on one display only. HEAD built one panel per screen. Protected spec: multi-display is supported, and screen-edge behaviour must be validated on multi-display.
- **Fix (source):** `AlertPlacementPolicy.cardFrames(for:)` in Core returns one card per connected display, centred in that display's visible area. `FullScreenAlertController` now builds one panel per returned card. The `prefix(1)` restriction is removed. Card sizing, the floating level, and the keyboard guard from the candidate are unchanged.
- **Tests (not run):** `AlertPlacementTests` (8): single display, secondary display, negative-origin displays left and above, three displays with order preserved, size clamping, empty layout, and determinism.
- **Open:** AppKit wiring (`NSScreen`, panel creation, screen-change rebuild) is source-reviewed only. Verify on a real multi-display Mac.

### MD-2 — Alert panel is no longer made key (Phase 2 candidate; decision needed)
- **Finding:** HEAD called `makeKey()` on the first panel. The candidate removed that call. The keyboard guard relies on an app-local key monitor, which receives key events only when the app's windows are key. Return/Enter may therefore go to another app while the alert is open.
- **Status:** open, not changed in this pass. Restoring `makeKey()` on the primary-display panel is a focus-behaviour change and needs a decision and manual QA.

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

## Design system and UX (Phase 3–4)

Tracked in [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md). Items below are open unless stated otherwise. None is verified by compilation or macOS testing yet.

### U1 — Alert intensity and quiet-start mode are coupled
- **Status:** open; decision required before code
- **Finding:** `AppSettings.notificationStyle` mixes presentation intensity with the pre-alert choice. The spec requires alert intensity (Gentle / Prominent / Full attention) and quiet-start mode (Nonblocking / Focused / Disabled) to be independent.
- **Disposition:** needs a Core setting, schema handling, migration of the legacy style, and default decisions. Do not change until those are approved.

### U2 — Today lacks a Next section and an Upcoming list
- **Status:** open; layout change
- **Finding:** the widget shows one combined active list with the Still-open group. The spec asks for Next, Active, and Upcoming.
- **Disposition:** implement after visual review and macOS compilation.

### U3 — Insights and footer metric wording
- **Status:** implemented in source (Phase 5, C). Insights wording uses recorded clock time; definitions and the not-focus caption are visible in Insights. Not compiled or run.
- **Finding:** “Elapsed Minutes” and the footer “elapsed” value lack definitions and sample sizes. “No-Snooze Rate” with a sparkles icon can read as a score.
- **Disposition:** plain-language definitions added in source (Phase 5). No focus claim. Footer "recorded" wording is unverified at runtime.

### U4 — Capture correction path and parser fallback feedback
- **Status:** open
- **Finding:** ambiguous or fallback-dated input is previewed, but there is no explicit announcement and no one-step correction.
- **Disposition:** announce fallback interpretations and offer a correction path. Parser behavior stays as defined in D1–D5.

### U5 — Timer accessibility value and accidental-adjustment undo
- **Status:** open
- **Finding:** remaining time is visible text but is not exposed as an accessibility value with state. Adjustments have no undo.
- **Disposition:** expose state and remaining time as one value; consider a brief undo for adjustments.

### U6 — Default values need review
- **Status:** open; product decision
- **Finding:** code defaults conflict with the spec: watchdog on (spec: off unless enabled), Apple Reminders and Calendar sync on (spec: contextual opt-in), and alert style `fullScreenWithPreAlert` (spec: explicit review).
- **Disposition:** list in DESIGN_SYSTEM.md §8. No defaults changed.

### U7 — Notification and alert vocabulary aligned (implemented, unverified)
- **Status:** implemented; source-reviewed; not compiled or CI-verified
- **Change:** “Later” is now “Not now” and “Already done” is now “Complete” in the widget, row, alert, and notification action titles. Action identifiers are unchanged.
- **Regression coverage:** none for copy; behavior tests depend on existing notification routing.

## Privacy, data governance, and metrics (Phase 5)

Evidence: source-reviewed and static checks only. Not compiled or run. macOS CI is a separate gate.

### P5-1 — Data inventory and data flow
- **Status:** documented (source-reviewed). `docs/PHASE5_DATA_INVENTORY.md`.
- **Finding:** plaintext `state.json`; history and activity log have no age limit; titles repeat across five surfaces; no network or diagnostic logging found (provisional).

### P5-2 — Export title review
- **Status:** implemented in source. ICS and activity-log export ask **Include Titles / Omit Titles / Cancel** each time. Omitting titles writes placeholders. Test: `Phase5PrivacyTests`.

### P5-3 — ICS skipped entries exported as Dismissed
- **Status:** fixed in source. `ICSExporter.statusTag(for:)` labels Completed, Skipped, and Dismissed separately. Tests: `test_icsLabelsSkippedEntriesAsSkippedNotDismissed`, `test_icsLabelsEachOutcomeDistinctly`.

### P5-4 — Retention controls
- **Status:** implemented in source. Setting `dataRetention`: Keep forever (default), 30 days, 90 days, 1 year. Applies to history and the activity log. Open reminders are never removed. Spec: `docs/PHASE5_PRIVACY_RETENTION.md`.
- **Open:** skipped retention window; history default is a proposal.

### P5-5 — Reset Everything removes damaged-file backups
- **Status:** implemented in source. The confirmation states that Apple Reminders and Calendar items are not removed. Test: `test_resetEverythingRemovesDamagedFileBackups`.
- **Open:** whether reset should also remove Apple items. The automatic cap on backups was implemented in Phase 8 (P8-1).

### P5-6 — Lenient decode and migration
- **Status:** implemented in source. `HistoryEntry` and `ActivityLogEntry` decode partial records; `AppSettings.dataRetention` is optional. A missing outcome is never guessed. Tests: `Phase5PrivacyTests` migration section.

### P5-7 — Metric definitions and S1
- **Status:** definitions implemented in source; S1 definition in source, with wrapper removal awaiting macOS CI. Recorded minutes are wall-clock time, summed in whole seconds. Focus time is not recorded. Skips, dismissals, and still-open reminders are never completion. Rate threshold 3 (provisional). `docs/PHASE5_METRICS.md`.
- **Open:** approval of definitions; Phase 3 alternative metrics not implemented.

### P5-8 — Dismiss outcome: latent archive path versus the protected spec
- **Status (corrected in Phase 8, source-verified):** the notification Dismiss action returns early in `AppCoordinator.handleNotificationAction` and leaves the reminder queued. That matches the spec ("dismissal leaves the item open"). The `resolveAlert(.dismiss)` branch calls `dismissReminder`, which archives as `.dismissed`, but a grep of `Sources/SpacedOutApp` finds no UI control that calls it. Earlier notes that said the notification Dismiss archives were wrong.
- **Behavior:** unchanged. The latent path remains in source.
- **Open (release decision):** remove the latent archive path, or keep it and document it as unreachable. Also decide whether historical `dismissed` entries should be labeled as such in Insights. No behavior was changed in Phase 8.

### P5-9 — Integration data flow and defaults
- **Status:** disclosed in Settings (source-reviewed). Apple sync defaults are unchanged. Contextual opt-in is a proposal, not implemented. Private reasons and first steps are not written to EventKit (source review; not testable without EventKit).
- **Open:** verify EventKit read-back persistence at runtime; approve integration defaults.

### P5-10 — Encryption at rest
- **Status:** open decision. Not implemented.

---
### P7 — Phase 7 adaptive insights (implemented and source-reviewed; unverified)

### P7-1 — Read-only insight calculation
- **Status:** implemented and source-reviewed. `AdaptiveInsights.swift` (pure; no I/O or clock access) computes outcomes, recorded clock time, time to first action, completion time of day, and default duration from retained history. Each category states its source, sample, suppression, and role. Tests: `Phase7AdaptiveInsightsTests` (34 synthetic; **not compiled or run**).
- **Open:** compile and test execution; macOS CI on the candidate SHA.

### P7-2 — Provisional thresholds
- **Status:** proposals in `PHASE7_ADAPTIVE_INSIGHTS.md` §5 (5 for outcomes, clock time, and response time; 10 reminders on 3 days for time of day and default duration; 40% share; 24-hour outlier cut). Not validated.
- **Open:** approval of each threshold.

### P7-3 — Insights surface
- **Status:** implemented and source-reviewed. A collapsed "Adaptive insights" disclosure on the Task History Insights area, with a 7/30/90-day window, a coverage line that discloses omissions, separate Recorded facts and Suggestions groups, explanations in the panel, and a 280 pt scroll cap.
- **Open:** layout, VoiceOver, keyboard, and reduced-motion review (manual QA; `PHASE2_MANUAL_QA.md`).

### P7-4 — "Time to first response" includes Not now
- **Status:** wording addressed in Phase 8 (category renamed to "Time to first response"; the explanation names Not now and snooze). The semantics remain an open product decision. Source-verified: Not now sends `.snooze(seconds: 300)`, and `snoozeReminder` sets `firstActionAt`, so `timeToActionSeconds` counts a snooze as a first action. The insight is labeled as a response time, not a start time.
- **Open:** whether to keep this semantics, split snooze from the first action, or rename the metric. Changing the stored field would need a migration decision (Phase 5 rules).

### P7-5 — Default-duration suggestion
- **Status:** implemented as the only suggestion category. It changes nothing and is suppressed when it matches the current default.
- **Open:** whether it should exist at all. Phase 7 proposes it only because the data supports it. Its explanation says it reflects planned length, not effectiveness.

### P5-11 — Titles inside activity-log details
- **Status:** corrected in source (not run). Edit entries store `title '<old>' -> '<new>'` in `details`. An earlier draft of the privacy doc said details never held titles; that was wrong. Export with Omit Titles now replaces that note. The stored log is not changed, so the app still shows titles in the log.
- **Open:** whether new edits should stop writing titles into `details` (would change future log text only); whether the in-app log should hide them.

---
### P8 — Phase 8 integration (implemented and source-reviewed; unverified; not release-ready)

### P8-1 — Bounded damaged-file backups
- **Status:** implemented in source (authored, not run). `RecoveryBackupPolicy` keeps the newest 5 (provisional); identical damaged payloads are stored once; names are unique within a second; only owned names are pruned. Tests: 9 in `Phase8IntegrationTests`.
- **Open:** the cap value; approval.

### P8-2 — Activity-log title notes
- **Status:** implemented in source (authored, not run). Edits record `title changed`. Historical `title '<old>' -> '<new>'` notes are redacted on export with Omit Titles. Stored text is not rewritten. Tests: `Phase8IntegrationTests`, `Phase5PrivacyTests`.
- **Open:** none for new entries. Historical entries keep their text in the app's log view.

### P8-3 — Outcome labels
- **Status:** implemented in source. `HistoryOutcome.label` is the single source for History, ICS, and tests. Test: `test_outcomeLabelsAreTheSameInExportsAndTheActivityLog`.

### P8-4 — Response-time wording (Phase 7)
- **Status:** implemented in source. The category is "Time to first response"; the explanation names Not now and says it is not a start time. Test: `test_snoozeCountsAsTheFirstResponseAndIsWordedAsSuch`.
- **Open:** whether Not now should count as a response at all (P7-4).

### P8-5 — Planned duration for legacy records
- **Status:** known limitation, source-verified. The `HistoryEntry` decoder sets `plannedDurationSeconds` to the elapsed time when the key is missing, and that value is persisted. It can bias the Phase 7 default-duration suggestion for older data.
- **Open (decision):** disclose, add a recorded-flag in a new schema version, or exclude. No change made.

### P8-6 — History deletion leaves activity-log events
- **Status:** known limitation, source-verified. `deleteHistoryEntry` and `clearHistory` remove only history. Activity-log events (which carry `reminderTitle`) remain. History has no reminder ID, so they cannot be linked safely.
- **Open (decision):** whether to store a reminder ID on history (schema change) and whether deleting history should also remove its log events. Not changed.

### P8-7 — Storage and permissions documented
- **Status:** documented from source (`PHASE5_PRIVACY_RETENTION.md` §2, `PHASE8_INTEGRATION_AUDIT.md` §8). The app is not sandboxed. No file protection or permissions are set in code.
- **Open (decision):** whether to set owner-only permissions (0600) on `state.json` and backups. Not changed, because the instruction was to document actual behavior. Runtime check pending.

### P8-8 — Dismiss path (correction of P5-8)
- **Status:** corrected. The notification Dismiss leaves the reminder queued (matches spec). The archive branch is latent (no current control calls it). See P5-8.

### P8-9 — Second load path (WatchdogService)
- **Status:** source-reviewed. `WatchdogService` loads the store with its own `AtomicJSONStore()`. A failed load there also writes a backup, so P8-1 limits apply. No change.

### P8-10 — Missing reminder duration decodes as 900 seconds
- **Status:** recorded. `ReminderItem` falls back to 900 seconds when the key is missing. This is a fallback value, not a recorded one. No change.

### P8-11 — Integration and regression tests
- **Status:** authored, not run. 17 methods in `Phase8IntegrationTests.swift`. Core test methods total 214 in source.
- **Open:** compile and execution (macOS).

### P8-12 — Release readiness
- **Status:** not release-ready. See `RELEASE_READINESS.md` §3 for the blockers.
