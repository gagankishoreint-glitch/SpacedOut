# Draft issue set

These are draft issue bodies, not created GitHub issues. Issue #15 remains the parent tracker. All implementation and runtime claims that have not passed candidate-SHA macOS CI are marked unverified.

## Issue 01
Title: Run the full Swift build and test suite on the current candidate
Labels: ci, tests, needs-mac-verify, severity:major
Milestone: P0 Safety net

### Summary
Establish CI evidence for the candidate before treating source-reviewed changes as verified.

### Evidence
- `docs/RELEASE_READINESS.md:3` says source work has not been compiled or run.
- `docs/RELEASE_READINESS.md:43-49` lists compilation, test execution, and CI on the exact SHA as release blockers.
- `.github/workflows/test.yml:1-26` runs `swift build` and `swift test` on macOS 15.

### Repro steps
1. Publish an authorized candidate ref.
2. Run the workflow and record the SHA and run URL.

### Expected behavior
Both commands pass on the exact candidate SHA; failures are fixed in focused changes.

### Proposed fix
Use the existing macOS 15 Swift CI workflow. Keep this issue open until a successful run is linked.

### Acceptance criteria
- [ ] Exact candidate SHA and workflow URL are recorded.
- [ ] `swift build` and `swift test` both pass.
- [ ] Existing expected-failure wrappers are not removed without passing underlying tests.

### Tests required
Full `swift build && swift test`.

### Needs-Mac-verify
Yes — macOS CI and final Mac runtime QA.

### Dependencies
None.

## Issue 02
Title: Make slash-date parsing locale-aware and validate calendar dates
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Confirm locale-sensitive slash-date interpretation and invalid-date rejection on the candidate.

### Evidence
- `docs/BACKLOG.md:9-13` records B1 and its intended locale behavior.
- `docs/BACKLOG.md:54-58` records B8 and the round-trip validation source change.
- `Sources/SpacedOutCore/QuickInputParser.swift:135-158` contains date-range fallback handling.
- `Tests/SpacedOutCoreTests/QuickInputParserTests.swift` contains B1/B8 regressions (line range not independently retrieved).

### Repro steps
1. Parse ambiguous `12/01 14:00` with en_US and en_GB locales.
2. Parse unambiguous `25/11 14:00`.
3. Parse `2026-02-30 09:00 task`.

### Expected behavior
Ambiguous order follows the supplied locale, unambiguous order resolves consistently, and invalid calendar dates do not roll into another month.

### Proposed fix
Keep locale and calendar inputs injectable; reject dates that fail component round-trip validation.

### Acceptance criteria
- [ ] Locale fixtures cover month-first and day-first locales.
- [ ] Leap-day and invalid-date regressions pass.
- [ ] No existing parser tests are weakened.

### Tests required
Focused QuickInputParser tests and full `swift test`.

### Needs-Mac-verify
Yes — run the suite on macOS.

### Dependencies
Run the full candidate verification issue.

## Issue 03
Title: Define and verify quick-input fallback behavior for relative dates
Labels: bug, ux, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify the documented 09:00 behavior for bare today/tomorrow and make fallback interpretations clear.

### Evidence
- `docs/BACKLOG.md:15-18` records B2.
- `docs/BACKLOG.md:77-100` records the accepted relative-date and numeric-input decisions.
- `docs/BACKLOG.md:154-157` records the capture correction and fallback announcement work.
- `Sources/SpacedOutCore/QuickInputParser.swift:351-366` handles bare relative-date targets.

### Repro steps
1. Try `tomorrow`, `dentist tomorrow`, `tomorrow 9`, and `today` after 09:00.
2. Inspect the preview and resulting target.

### Expected behavior
Bare relative dates use the documented default; ambiguous fragments remain title text or use the configured fallback with a visible notice.

### Proposed fix
Preserve the decisions in BACKLOG D1–D5 and ensure the preview communicates fallback without silently changing the user's text.

### Acceptance criteria
- [ ] Regressions cover relative dates at both input edges.
- [ ] Past-09:00 today shows the documented fallback notice.
- [ ] Preview and created reminder agree.

### Tests required
Parser and capture presentation tests; full `swift test`.

### Needs-Mac-verify
Yes — verify capture and announcements with keyboard and VoiceOver.

### Dependencies
Make slash-date parsing locale-aware and validate calendar dates.

## Issue 04
Title: Apply external reschedules during quiet start and in-progress states
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify external Apple Reminders/Calendar reschedules reconcile while a reminder is starting or in progress.

### Evidence
- `docs/BACKLOG.md:20-24` records B3.
- `Sources/SpacedOutCore/TimerEngine.swift:796-820` reconciles existing provider items.
- `Sources/SpacedOutCore/TimerEngine.swift:912-947` applies external target dates and clears help-start state.

### Repro steps
1. Enable one Apple sync destination.
2. Start a reminder, then change its external due time to a future time and separately to an already-due time.
3. Reconcile.

### Expected behavior
The external target is applied, stale start state is cleared, and due handling follows the new target.

### Proposed fix
Retain the targeted reconciliation behavior and add regression coverage for both future and already-due updates.

### Acceptance criteria
- [ ] Both reschedule cases pass.
- [ ] Sync IDs and local reminder identity remain intact.
- [ ] No external item is completed or deleted by rescheduling.

### Tests required
Focused TimerEngine sync regressions and full `swift test`.

### Needs-Mac-verify
Yes — verify EventKit read-back and permission behavior with disposable items.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 05
Title: Preserve quiet-start state across pause and resume
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify pause/resume does not immediately re-alert or lose remaining quiet-start time.

### Evidence
- `docs/BACKLOG.md:26-33` records B4 and its manual verification needs.
- `Sources/SpacedOutCore/TimerEngine.swift:380-396` adjusts active quiet-start timing.
- `Sources/SpacedOutCore/TimerEngine.swift:490-522` handles resume state.

### Repro steps
1. Start a due reminder's quiet countdown.
2. Pause, wait, then resume.
3. Observe countdown, alert queue, and another reminder becoming due.

### Expected behavior
The quiet countdown resumes with the correct remainder; unrelated due reminders remain eligible.

### Proposed fix
Keep pause/resume state transitions explicit and cover the queue interaction with deterministic clock tests.

### Acceptance criteria
- [ ] Resume does not immediately re-alert the same reminder.
- [ ] Remaining countdown is preserved after restart.
- [ ] An unrelated due reminder can be presented.

### Tests required
B4 TimerEngine regressions and full `swift test`.

### Needs-Mac-verify
Yes — verify the actual alert UI can reach the sequence.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 06
Title: Clamp scheduled target dates and define adjustment and snooze eligibility
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify B9–B11 safeguards: target-date clamping, Starting adjustments, and snooze status checks.

### Evidence
- `docs/BACKLOG.md:60-75` records B9, B10, and B11.
- `Sources/SpacedOutCore/TimerEngine.swift:207-229` clamps creation targets.
- `Sources/SpacedOutCore/TimerEngine.swift:380-396` adjusts Starting state.
- `Sources/SpacedOutCore/TimerEngine.swift:626-639` limits snooze eligibility.

### Repro steps
1. Create and edit a target more than 365 days away.
2. Adjust remaining time during Starting.
3. Attempt snooze while Scheduled, Paused, Due, and Starting.

### Expected behavior
Targets respect the documented bound; Starting remains Starting after adjustment; only eligible states snooze.

### Proposed fix
Keep the defensive bounds and explicit state guard; document exact edge behavior in tests.

### Acceptance criteria
- [ ] Creation and editing clamp absolute targets.
- [ ] Starting adjustment preserves its state and outcome baseline.
- [ ] Snooze rejects ineligible states and accepts Due/active Starting.
- [ ] Existing tests remain intact.

### Tests required
B9–B11 deterministic TimerEngine regressions and full `swift test`.

### Needs-Mac-verify
Yes — full macOS CI.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 07
Title: Complete alert interaction QA across displays, Spaces, and focus modes
Labels: bug, ux, accessibility, needs-mac-verify, severity:major
Milestone: P2 Honest outcomes

### Summary
Verify the current alert and widget flow on real macOS desktops, including multi-display behavior and interruption settings.

### Evidence
- `docs/BACKLOG.md:35-52` describes Skip, non-blocking alerts, and keyboard guard work as source-reviewed/unverified.
- `docs/BACKLOG.md:186-194` records multi-display and key-window concerns.
- `docs/PHASE2_MANUAL_QA.md:17-27` lists presentation, Spaces, multiple-display, and keyboard checks.
- `Sources/SpacedOutApp/Windows/FullScreenAlertController.swift` builds alert windows per connected display (source reviewed; runtime unverified).

### Repro steps
1. Use two displays, multiple Spaces, and a full-screen app.
2. Repeat with Focus/Do Not Disturb enabled and notifications denied.
3. Trigger simultaneous reminders and use keyboard and mouse actions.

### Expected behavior
Alerts remain actionable, do not unexpectedly steal focus or cover unrelated work, and respect macOS notification behavior.

### Proposed fix
Use the manual QA checklist to record observed behavior and file narrowly scoped follow-ups for each reproducible defect.

### Acceptance criteria
- [ ] Multi-display, Spaces, full-screen app, Focus/DND, and denied-permission cases are recorded.
- [ ] Queue behavior is consistent with the manual checklist.
- [ ] Keyboard guard and mouse actions are verified.

### Tests required
Existing alert policy tests plus manual Mac QA.

### Needs-Mac-verify
Yes — real Mac, preferably two displays.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 08
Title: Add an always-reachable emergency exit for blocking alert surfaces
Labels: enhancement, ux, accessibility, needs-mac-verify, severity:major
Milestone: P2 Honest outcomes

### Summary
Review the blocking preview and any remaining full-attention surfaces for an obvious escape route.

### Evidence
- `docs/BACKLOG.md:192-194` notes the key-panel/focus decision is open.
- `docs/PHASE2_MANUAL_QA.md:17-27` distinguishes ordinary non-blocking alerts from the preview path.
- `Sources/SpacedOutApp/AppCoordinator.swift:633-650` contains quit/watchdog behavior (source reference; interaction implications unverified).

### Repro steps
1. Open the explicit alert preview and test Escape, app switching, and Command-Q.
2. Repeat while a watchdog-eligible active reminder exists.

### Expected behavior
Users can always get out without marking a reminder complete or losing it.

### Proposed fix
Define and implement an explicit escape action that preserves reminder state; verify watchdog and quit semantics.

### Acceptance criteria
- [ ] Escape/close/quit behavior is documented and tested.
- [ ] Leaving the alert does not complete or skip the reminder.
- [ ] Watchdog behavior is clear and reversible.

### Tests required
Policy tests where possible and manual Mac QA.

### Needs-Mac-verify
Yes — actual keyboard, focus, and watchdog behavior.

### Dependencies
Complete alert interaction QA across displays, Spaces, and focus modes.

## Issue 09
Title: Verify timer behavior across DST, timezone changes, clock changes, and sleep
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Characterize absolute target-date behavior under system time changes and sleep/wake.

### Evidence
- `Sources/SpacedOutCore/TimerEngine.swift:198-229` stores scheduled targets as dates.
- `Sources/SpacedOutApp/AppCoordinator.swift:96-115` re-evaluates after sleep/wake.
- `docs/PHASE2_MANUAL_QA.md:63-73` includes lifecycle and sleep/wake verification.
- No checked-in evidence found that DST, timezone changes, or manual clock changes were exercised; these remain unverified.

### Repro steps
1. Schedule reminders across a DST boundary and change timezone before due.
2. Change the system clock forward and backward.
3. Sleep through a due time and wake the Mac.

### Expected behavior
The app's interpretation of an absolute target and wake recovery is consistent and documented.

### Proposed fix
Specify whether scheduled reminders represent a wall-clock local time or an absolute instant, then align parser, persisted target, and tests.

### Acceptance criteria
- [ ] DST and timezone expectations are explicit.
- [ ] Manual clock change cases are covered with deterministic tests or marked manual-only.
- [ ] Sleep/wake results are recorded.

### Tests required
Deterministic date tests and manual Mac checks.

### Needs-Mac-verify
Yes — clock and sleep/wake runtime checks.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 10
Title: Document watchdog uninstall and app-removal cleanup
Labels: enhancement, docs, privacy, needs-mac-verify, severity:major
Milestone: P6 Trust and distribution

### Summary
Make lifecycle cleanup behavior explicit for LaunchAgent state, app deletion, and user disablement.

### Evidence
- `Sources/SpacedOutApp/Services/WatchdogService.swift:8-48` defines a LaunchAgent label and plist path.
- `Sources/SpacedOutApp/Services/WatchdogService.swift:147-199` checks watchdog settings and pending reminders.
- `docs/RELEASE_READINESS.md:63-70` lists local runtime limitations and disclosures.

### Repro steps
1. Enable the watchdog, then disable it.
2. Quit and remove the app bundle while the LaunchAgent is armed.
3. Inspect LaunchAgents and state files.

### Expected behavior
The user can remove app-owned background registration and understands what deleting the app does not remove.

### Proposed fix
Document cleanup steps and verify whether uninstall cleanup can be made automatic without assuming app-deletion hooks.

### Acceptance criteria
- [ ] Disable path removes the owned LaunchAgent.
- [ ] App deletion behavior and residual files are documented.
- [ ] No unrelated LaunchAgent or user data is removed.

### Tests required
Existing watchdog policy tests and manual Mac uninstall/cleanup checks.

### Needs-Mac-verify
Yes — launchd and app-removal behavior.

### Dependencies
None.

## Issue 11
Title: Verify corrupt-state recovery and backup/export/import paths
Labels: bug, enhancement, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Complete runtime verification for damaged state recovery and document a safe backup and restore path.

### Evidence
- `docs/RELEASE_READINESS.md:93-97` specifies bundle and corrupt-file runtime checks.
- `docs/PHASE2_MANUAL_QA.md:90-99` includes damaged-file and storage checks.
- `Sources/SpacedOutCore/Persistence.swift` implements the JSON store (source reviewed; runtime behavior unverified).

### Repro steps
1. Back up state.json.
2. Replace it with invalid JSON and launch.
3. Repeat launch, then Reset Everything; inspect only app-owned backups.

### Expected behavior
Recovery is non-destructive, bounded, and does not remove unrelated files. Restore steps are clear.

### Proposed fix
Run and document the existing recovery checklist; add a user-facing export/import path only after requirements are specified.

### Acceptance criteria
- [ ] Corrupt input is preserved in an owned backup.
- [ ] Repeated identical failures do not grow backup count without bound.
- [ ] Reset removes only documented app-owned data.
- [ ] Backup/restore instructions are written.

### Tests required
Persistence and recovery suite plus manual file-system checks.

### Needs-Mac-verify
Yes — verify file permissions, backups, reset, and restore.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 12
Title: Review shortcut conflicts and menu-bar crowding
Labels: ux, enhancement, needs-mac-verify, severity:minor
Milestone: UX and growth

### Summary
Assess discoverability and conflicts for the default Option-Space shortcut and the menu-bar surface.

### Evidence
- `README.md:19-21` documents Option-Space quick capture.
- `Sources/SpacedOutCore/Models.swift:645-689` contains shortcut and widget defaults.
- No repo evidence found for a conflict audit with other launchers; this remains unverified.

### Repro steps
1. Run with common launcher utilities enabled and test Option-Space.
2. Use the app with a crowded menu bar and a hidden menu-bar item.

### Expected behavior
The shortcut conflict is discoverable and recoverable; users can reach the app even when the menu bar is crowded.

### Proposed fix
Test common configurations; improve shortcut reassignment and alternate access only when justified by findings.

### Acceptance criteria
- [ ] Conflicts and recovery are documented.
- [ ] Menu-bar access is verified at common display scales.
- [ ] Any new defaults preserve existing settings.

### Tests required
Manual Mac usability checks.

### Needs-Mac-verify
Yes — shortcut and menu-bar interaction.

### Dependencies
Product validation with five Mac users.

## Issue 13
Title: Make privacy disclosures and title redaction consistent
Labels: privacy, enhancement, docs, needs-mac-verify, severity:major
Milestone: P3 Honest stats

### Summary
Review local plaintext storage, activity-log title exposure, and export redaction end to end.

### Evidence
- `docs/PHASE5_PRIVACY_RETENTION.md:1-8` documents plaintext state and open encryption decision.
- `docs/PHASE5_PRIVACY_RETENTION.md:31-50` documents export title choices and title-bearing activity-log details.
- `docs/RELEASE_READINESS.md:63-70` lists local data limitations.
- `docs/BACKLOG.md:130-132` records S5.

### Repro steps
1. Create a reminder with a title, first step, and private reason.
2. Inspect state.json and activity log.
3. Export ICS and activity log with and without titles.

### Expected behavior
Disclosures match actual storage; Omit Titles removes titles from exports; private fields are not implied to be encrypted.

### Proposed fix
Verify existing redaction and decide whether in-app activity log should hide title-bearing details. Keep encryption as a separate decision.

### Acceptance criteria
- [ ] Storage disclosure matches source and runtime permissions.
- [ ] Omit Titles output contains no reminder title text.
- [ ] In-app title retention decision is recorded.
- [ ] No encryption claim is made unless implemented and verified.

### Tests required
Privacy/export tests plus manual export inspection.

### Needs-Mac-verify
Yes — inspect actual state and exports.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 14
Title: Publish precise definitions for every History and Insights number
Labels: enhancement, docs, tests, severity:major
Milestone: P3 Honest stats

### Summary
Make every displayed statistic traceable to recorded fields, with honest missing-data and sample-threshold wording.

### Evidence
- `docs/PHASE5_METRICS.md:1-18` defines inputs and status.
- `docs/PHASE5_METRICS.md:20-54` defines outcomes and metrics.
- `docs/PHASE5_METRICS.md:58-81` describes alternatives and current tests.

### Repro steps
Review each History/Insights tile and compare it with the formula and source fields.

### Expected behavior
Labels distinguish wall-clock recorded time from focus time; skips and missing values are not represented as completions or observed zeros.

### Proposed fix
Resolve the open metric-definition decisions and keep copy, calculation, and tests aligned.

### Acceptance criteria
- [ ] Every visible number has a formula, source, sample threshold, and missing-data rule.
- [ ] Provisional definitions are approved or marked provisional in UI/docs.
- [ ] Tests cover each outcome and rounding rule.

### Tests required
Phase5PrivacyTests, metric definition tests, and full suite.

### Needs-Mac-verify
Yes — confirm visible wording and VoiceOver output.

### Dependencies
None.

## Issue 15
Title: Add staged adaptive learning instrumentation with a cold-start guarantee
Labels: adaptive, tests, privacy, needs-mac-verify, severity:major
Milestone: P4 Adaptive model

### Summary
Define a minimal, privacy-reviewed event record before any adaptive model uses history.

### Evidence
- `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md:47-52` separates outcomes, privacy, adaptive insights, and actions.
- `Sources/SpacedOutCore/Models.swift:58-60` contains event timing fields.
- `docs/PHASE7_ADAPTIVE_INSIGHTS.md` (line range not independently retrieved) describes read-only insights and provisional thresholds.

### Repro steps
Review which fields are recorded at alert submission, first action, start, snooze, skip, and completion.

### Expected behavior
Cold start behaves exactly like current standard mode; data collection is limited to local app behavior and clearly documented.

### Proposed fix
Approve instrumentation semantics and migration tests first; then build a pure read-only model against synthetic fixtures; only later propose optional actions.

### Acceptance criteria
- [ ] Event meanings and nullability are documented.
- [ ] Backward-compatible decode defaults and migration tests exist for any persisted additions.
- [ ] Cold-start output is identical to standard behavior.
- [ ] No telemetry or network collection is introduced.

### Tests required
Migration fixtures, hand-computed model cases, and property tests for thresholds/budgets.

### Needs-Mac-verify
Yes — persistence migration and UI disclosure.

### Dependencies
Publish precise definitions for every History and Insights number.

## Issue 16
Title: Gate adaptive actions behind explicit controls and a daily pressure budget
Labels: adaptive, enhancement, ux, privacy, tests, severity:major
Milestone: P5 Adaptive actions

### Summary
Keep any future adaptive suggestions optional, explainable, bounded, and resettable.

### Evidence
- `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md:47-52` places read-only insights before actions.
- `docs/PHASE7_ADAPTIVE_INSIGHTS.md` (line range not independently retrieved) contains provisional model thresholds.
- `docs/BACKLOG.md:270-278` notes adaptive insight implementation is source-reviewed, not verified.

### Repro steps
Exercise cold-start, sparse-data, declining-data, reset, and daily-limit cases in a future action prototype.

### Expected behavior
No action changes occur without an enabled setting and user-visible reason; reset restores cold-start behavior.

### Proposed fix
Separate actions from model calculation; require a master switch, per-action reason, daily budget, and Reset Learning.

### Acceptance criteria
- [ ] Actions are off by default.
- [ ] Every suggestion shows its reason and evidence window.
- [ ] Daily budget prevents repeated pressure.
- [ ] Reset Learning clears only adaptive state and is reversible only through new observation.
- [ ] Cold start matches standard behavior.

### Tests required
Pure policy tests for switch, reason, budget, reset, and cold-start equivalence.

### Needs-Mac-verify
Yes — settings and interaction behavior.

### Dependencies
Add staged adaptive learning instrumentation with a cold-start guarantee.

## Issue 17
Title: Complete accessibility verification for VoiceOver, keyboard, motion, text, and contrast
Labels: accessibility, ux, tests, needs-mac-verify, severity:major
Milestone: UX and growth

### Summary
Verify assistive technology and display preferences across the app's six surfaces.

### Evidence
- `docs/BACKLOG.md:159-174` lists accessibility and interaction review items.
- `docs/PHASE2_MANUAL_QA.md:28-59` specifies VoiceOver, keyboard, contrast, and Reduce Motion checks.
- Current docs mark runtime accessibility traversal as unverified.

### Repro steps
Check Today, Capture, Timer, Alerts, Insights, and Settings using VoiceOver, Full Keyboard Access, Reduce Motion, Increase Contrast, and larger text settings.

### Expected behavior
All actions are labelled and reachable; state changes remain understandable without motion or color alone; text remains usable at supported sizes.

### Proposed fix
Record failures per surface and fix in small, testable UI changes.

### Acceptance criteria
- [ ] VoiceOver traversal and labels are recorded.
- [ ] Keyboard order is complete.
- [ ] Reduce Motion and contrast behavior are verified.
- [ ] Text scaling and clipping are reviewed at compact and regular sizes.

### Tests required
Automated accessibility-value tests where available plus manual checks.

### Needs-Mac-verify
Yes — all listed accessibility checks.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 18
Title: Validate first-run flow, visual system, and low-pressure copy with Mac users
Labels: ux, docs, accessibility, severity:minor
Milestone: UX and growth

### Summary
Test whether the first quick capture succeeds without setup friction and whether wording feels supportive rather than guilt-inducing.

### Evidence
- `README.md:17-25` documents quick capture and first-step behavior.
- `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md:48-50` describes design and interface work.
- `docs/BACKLOG.md:231-268` lists design-system and UX gaps.

### Repro steps
Show the current app to five Mac users without coaching. Ask them to create a timer, schedule a reminder, and find the due action.

### Expected behavior
Users understand the core promise and complete the first capture; feedback is recorded without collecting personal task content.

### Proposed fix
Write 2–3 promise variants and a short observation script; summarize findings and revise the roadmap based on evidence.

### Acceptance criteria
- [ ] Five sessions are completed or clearly marked pending.
- [ ] Findings include observed friction, not inferred preferences.
- [ ] Copy avoids scoring, guilt, or pressure language.
- [ ] No code change is bundled into research.

### Tests required
No automated tests; attach the user-research notes.

### Needs-Mac-verify
No — user sessions require a Mac but are research, not platform QA.

### Dependencies
None.

## Issue 19
Title: Prepare signed and notarized distribution and align website claims
Labels: distribution, docs, privacy, needs-mac-verify, severity:major
Milestone: P6 Trust and distribution

### Summary
Reduce install friction and ensure download-page claims match the shipped behavior.

### Evidence
- `README.md:7-15` says releases are not notarized and describes the install override.
- `project.yml:20-37` sets ad-hoc signing and disables hardened runtime.
- `docs/BACKLOG.md:125-128` records S4.
- `docs/RELEASE_READINESS.md:43-59` lists signing and notarization as a blocker.

### Repro steps
Review release packaging settings and compare the website download/install text with current in-app behavior.

### Expected behavior
A release is signed/notarized only with maintainer credentials; website compatibility and privacy statements match the exact release.

### Proposed fix
Prepare a documented signing/notarization plan and website copy review. Do not add credentials or claim notarization before verification.

### Acceptance criteria
- [ ] Maintainer-provided signing requirements are documented.
- [ ] Hardened-runtime and notarization output is verified on a release candidate.
- [ ] Website and README claims are checked against current build.
- [ ] Install steps are tested on a clean Mac.

### Tests required
Build/package checks and clean-machine install QA.

### Needs-Mac-verify
Yes — signing, notarization, Gatekeeper, and install flow.

### Dependencies
Run the full Swift build and test suite on the current candidate.

## Issue 20
Title: Expand test coverage for lifecycle, notifications, sync conflicts, and release QA
Labels: tests, ci, needs-mac-verify, severity:major
Milestone: P0 Safety net

### Summary
Close gaps that cannot be established by Core unit tests alone.

### Evidence
- `docs/PHASE2_MANUAL_QA.md:5-27` covers outcomes, recovery, notifications, and multiple displays.
- `docs/PHASE2_MANUAL_QA.md:90-99` covers recovery and storage.
- `docs/RELEASE_READINESS.md:22-41` records current test and runtime evidence as absent.
- `.github/workflows/test.yml:1-26` runs package build and unit tests but no UI test target.

### Repro steps
Compare the current test target with the consolidated manual QA checklist and identify each item with no automated or manual evidence.

### Expected behavior
Lifecycle and system integration risks have explicit test ownership and recorded evidence.

### Proposed fix
Keep deterministic Core tests in CI; maintain and execute a single Mac QA checklist for EventKit, notifications, watchdog, sleep/wake, display, and accessibility.

### Acceptance criteria
- [ ] Each checklist item is pass/fail/not-run with macOS and candidate SHA.
- [ ] UI/system tests are added only if they can run reliably in CI.
- [ ] No manual check is reported as passed unless performed.

### Tests required
Full CI suite plus consolidated manual checklist.

### Needs-Mac-verify
Yes — system integration and desktop UI.

### Dependencies
Run the full Swift build and test suite on the current candidate.
