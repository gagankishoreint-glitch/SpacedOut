# Draft issues — staged rollout

Issue #15 remains the parent tracker. This file contains the first batch of eight issue bodies, followed by deferred topics. The existing `scripts/create-issues.sh` reads only the `Title:` fields below, so running it will create this batch only. No issues are created by this document.

The current source candidate is not the same thing as the GitHub `main` source snapshot. The successful CI runs listed below came from docs-only pull requests based on `main`; they do not verify the separate, uncommitted 1.0.4 candidate described in the release-readiness document.

## Recommended first batch

### Issue 01
Title: Build and test the exact 1.0.4 candidate on macOS CI
Labels: ci, tests, needs-mac-verify, severity:major
Milestone: P0 Safety net

### Summary
Run the repository's macOS build and test workflow against the exact 1.0.4 candidate source and record the result.

### Evidence
- `docs/RELEASE_READINESS.md:3,43-50` says the candidate source has not been built or tested and requires CI on its exact SHA.
- `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md:29-37` requires a GitHub-visible candidate ref and records that publishing requires authorization.
- `.github/workflows/test.yml:1-23` runs `swift build` and `swift test` on macOS 15.
- Runs [#93](https://github.com/gagankishoreint-glitch/SpacedOut/actions/runs/51644256572) and [#94](https://github.com/gagankishoreint-glitch/SpacedOut/actions/runs/51644264726) succeeded on docs-only PR heads. They are evidence for the source inherited from main, not the separate candidate.

### Repro steps
1. Identify the exact 1.0.4 candidate commit.
2. Make that candidate available on an authorized GitHub ref.
3. Run the existing Swift CI workflow and record its SHA and URL.

### Expected behavior
The exact candidate builds and its full test suite passes. A green run on another source snapshot does not close this gate.

### Proposed fix
Use the existing workflow without changing source. If a candidate ref cannot be published, keep the gate blocked and arrange a real Mac run on that exact checkout.

### Acceptance criteria
- [ ] Candidate SHA and workflow run URL are recorded in `docs/RELEASE_READINESS.md`.
- [ ] `swift build` passes on that SHA.
- [ ] `swift test` passes on that SHA, with expected-failure tests and failures described accurately.
- [ ] No source change is bundled into this evidence update.

### Tests required
Full macOS `swift build && swift test`.

### Needs-Mac-verify
Yes — macOS runner or a Mac on the exact candidate checkout.

### Dependencies
Maintainer must make the exact candidate available on an authorized ref or checkout.

### Risk of breaking existing behavior
No product behavior changes are expected. The main risk is recording a result against the wrong source SHA or overstating what the run proves.

### Issue 02
Title: Execute and record the consolidated manual Mac QA checklist for 1.0.4
Labels: tests, needs-mac-verify, severity:major
Milestone: P0 Safety net

### Summary
Run the existing end-to-end Mac checklist on the exact 1.0.4 candidate and record actual results.

### Evidence
- `docs/RELEASE_READINESS.md:43-50` lists final manual QA as a release blocker.
- `docs/PHASE2_MANUAL_QA.md:1-99` covers migrations, outcomes, notification actions, sync, lifecycle, displays, accessibility, privacy, and recovery.
- `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md:63-76` describes the consolidated final QA gate.

### Repro steps
Use a disposable test profile and the exact candidate build. Record pass, fail, or not-run for each checklist item, including macOS version, build SHA, display setup, and steps.

### Expected behavior
No item is reported as passed unless it was actually run. Defects link to focused follow-up issues.

### Proposed fix
Use `docs/PHASE2_MANUAL_QA.md` as the single checklist. Add only evidence and narrowly scoped defect references.

### Acceptance criteria
- [ ] Sleep/wake, clock/timezone changes, and long timers are recorded.
- [ ] Notifications, Focus/Do Not Disturb, Spaces, full-screen apps, and multi-display behavior are recorded.
- [ ] EventKit sync, Skip, external reschedule, and watchdog lifecycle are recorded with disposable data.
- [ ] Corrupt-state recovery, reset, export, and file permissions are recorded.
- [ ] VoiceOver, keyboard navigation, Reduce Motion, contrast, and text sizing are recorded.
- [ ] Every entry includes the exact build and environment; unrun entries remain pending.

### Tests required
Complete the consolidated manual checklist; link automation runs from Issue 01.

### Needs-Mac-verify
Yes — real Mac and the exact candidate build.

### Dependencies
Build and test the exact 1.0.4 candidate on macOS CI.

### Risk of breaking existing behavior
QA itself changes nothing. Any fixes discovered should be separate, focused changes because alert, sync, persistence, and accessibility behavior can affect existing users.

### Issue 03
Title: Verify external rescheduling through Apple Reminders and Calendar
Labels: bug, tests, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify that changing an Apple-synced due time while a reminder is in quiet start or in progress updates the local reminder and its due behavior.

### Evidence
- `docs/BACKLOG.md:20-24` records B3 and its future-date and already-due regression cases.
- `Tests/SpacedOutCoreTests/TimerEngineTests.swift:801-860` contains both B3 mock-provider regression tests.
- `Sources/SpacedOutCore/TimerEngine.swift:796-820,912-947` contains reconciliation and target-date application.
- The Core regressions are present on main; actual EventKit read-back remains unverified in the manual checklist.

### Repro steps
1. In a disposable profile, enable one Apple sync destination and create a synced reminder.
2. Start its quiet countdown.
3. Change its date in Apple Reminders or Calendar to a future date, then repeat with a past-due date.
4. Wait for reconciliation and inspect the local state and alert queue.

### Expected behavior
The new external date is applied, stale quiet-start state is cleared, and a past-due item becomes actionable without completing or deleting the Apple item.

### Proposed fix
First run the existing Core regressions and the EventKit manual steps. Change source only if the Mac run demonstrates a defect.

### Acceptance criteria
- [ ] Future reschedule changes the local target and later alerts at the new time.
- [ ] Already-due reschedule becomes actionable.
- [ ] Reminder identity and sync identifiers remain intact.
- [ ] No external item is completed or deleted as a side effect.

### Tests required
Existing B3 Core regressions, full `swift test`, and manual EventKit checks.

### Needs-Mac-verify
Yes — Apple Reminders/Calendar access with disposable items.

### Dependencies
Build and test the exact 1.0.4 candidate on macOS CI.

### Risk of breaking existing behavior
A reconciliation fix could overwrite a newer local edit or change a started reminder's state. Preserve local identity and test both future and already-due changes.

### Issue 04
Title: Verify quiet-start pause and resume in the macOS UI
Labels: bug, tests, ux, needs-mac-verify, severity:major
Milestone: P1 Correctness

### Summary
Verify the source-level pause/resume correction through the actual alert and floating-row controls.

### Evidence
- `docs/BACKLOG.md:26-33` records B4 and says UI reachability and manual verification remain open.
- `Tests/SpacedOutCoreTests/TimerEngineTests.swift:742-799` contains deterministic pause/resume and unrelated-due tests.
- `Sources/SpacedOutCore/TimerEngine.swift:490-522` handles resume timing.
- Core CI is green on main, but that does not establish AppKit interaction or real alert routing.

### Repro steps
1. Start a due reminder's two-minute quiet countdown.
2. Pause it from each available surface, wait, and resume it.
3. While paused, let another reminder become due; repeat after restarting the app.

### Expected behavior
The original item retains the quiet-start state and remaining time, does not immediately re-alert, and does not block an unrelated due reminder.

### Proposed fix
Record the UI result first. Make a focused fix only if the real Mac behavior disagrees with the passing Core regression.

### Acceptance criteria
- [ ] Pause/resume is reachable from every documented surface.
- [ ] Remaining time and state match between the alert and floating row.
- [ ] Resume does not trigger an immediate duplicate alert.
- [ ] Another due reminder remains actionable.
- [ ] Restart preserves the paused quiet-start state.

### Tests required
Existing B4 TimerEngine regressions, full `swift test`, and manual UI checks.

### Needs-Mac-verify
Yes — real alert, row, and restart interaction.

### Dependencies
Build and test the exact 1.0.4 candidate on macOS CI.

### Risk of breaking existing behavior
Changing pause timing may affect ordinary paused timers and due-queue ordering. Keep any fix scoped to Starting/quiet-start state and retain existing timer tests.

### Issue 05
Title: Make Core date preview formatting honor the supplied locale
Labels: bug, tests, severity:minor
Milestone: P1 Correctness

### Summary
Make quick-input preview and formatted target-date output deterministic when the caller supplies a locale with its calendar.

### Evidence
- `docs/BACKLOG.md:225-229` records BUG-105.
- `Sources/SpacedOutCore/QuickInputParser.swift:70-87` formats the preview with `Locale.current`.
- `Sources/SpacedOutCore/Models.swift:172-189` formats target dates with `Locale.current`.

### Repro steps
1. Call parsing with an injected calendar and two different locale identifiers while the process locale remains unchanged.
2. Compare `formatTarget` preview output and `formattedTargetDate`.

### Expected behavior
The displayed date and time use the locale selected for the parse/display context; output is deterministic for an injected locale and calendar.

### Proposed fix
Thread an explicit locale through the two formatting paths, defaulting to the current locale for existing callers.

### Acceptance criteria
- [ ] The injected locale controls month/day and time presentation.
- [ ] Existing callers retain the current system-locale default.
- [ ] Tests cover at least month-first and day-first locale examples.
- [ ] Persisted dates and parser date interpretation do not change.

### Tests required
Deterministic formatter tests plus the full Core suite.

### Needs-Mac-verify
No for formatter logic; yes if the UI preview changes visibly across system locales.

### Dependencies
None.

### Risk of breaking existing behavior
Date text may change for users whose system locale differs from the locale supplied by a caller. Keep default callers on `Locale.current` and test display output without changing stored target dates.

### Issue 06
Title: Verify Skip outcome and timing fields against real alert actions
Labels: bug, tests, privacy, needs-mac-verify, severity:major
Milestone: P2 Honest outcomes

### Summary
Verify that Skip remains distinct from Complete and that event timing fields reflect the recorded actions without claiming the OS displayed a notification.

### Evidence
- `docs/BACKLOG.md:35-40` describes Skip and timing semantics; it remains source-reviewed with manual QA pending.
- `Sources/SpacedOutCore/Models.swift:58-60,776-803` includes timing fields and schema version 4.
- `Tests/SpacedOutCoreTests/TimerEngineTests.swift:69-145,269-296` covers Skip persistence and schema-v3 migration.
- `docs/PHASE2_MANUAL_QA.md:5-15` gives the manual outcome and migration checks.

### Repro steps
1. Migrate a disposable schema-v3 state fixture.
2. Trigger a reminder, choose Skip from Due and Starting, and repeat with a linked Apple reminder.
3. Inspect History, completed stats, persisted timing fields, and the external Apple item after repeated sync.

### Expected behavior
Skip records a skipped outcome, does not count as completion, and does not complete or delete linked Apple data. `alertShownAt` is treated as the notification-request submission time, not confirmed display; first-action timing matches the recorded action.

### Proposed fix
Run existing tests and Mac QA. Fix only a demonstrated mismatch; preserve the schema-v4 migration contract and timing-field meanings.

### Acceptance criteria
- [ ] Skip from Due and Starting produces Skipped history.
- [ ] Skip does not increment completed counts.
- [ ] Linked Apple items remain open and are not deleted after repeated sync.
- [ ] Legacy v3 records still load; absent new optional fields remain absent/defaulted.
- [ ] Timing values match the action sequence and are described as submission-time proxies where applicable.

### Tests required
Existing Skip and schema migration regressions, full `swift test`, and manual EventKit checks.

### Needs-Mac-verify
Yes — notification actions, widget actions, and EventKit reconciliation.

### Dependencies
Build and test the exact 1.0.4 candidate on macOS CI.

### Risk of breaking existing behavior
Outcome and timestamp changes could alter History, metrics, exports, or old state decoding. Do not change schema or reinterpret saved timestamps without a migration test and explicit evidence.

### Issue 07
Title: Correct README wording for due alerts and current feature status
Labels: docs, ux, needs-mac-verify, severity:minor
Milestone: P2 Honest outcomes

### Summary
Align the README's description of due alerts and roadmap status with the current source and verified release evidence.

### Evidence
- `README.md:8,26,32-45` describes choosing a full-screen alert when due and marks later phases planned.
- `Sources/SpacedOutCore/Models.swift:458-462` says legacy full-screen selections now use native banners and the floating widget.
- `docs/BACKLOG.md:43-52` describes ordinary due presentation as notification/widget and flags interaction verification as pending.
- `docs/PHASE2_MANUAL_QA.md:17-27` describes the ordinary flow and preview keyboard guard.

### Repro steps
Compare README alert and roadmap claims with the current settings labels, source mappings, backlog, and release-readiness evidence.

### Expected behavior
A new user can tell which surfaces present ordinary due reminders, what the full-screen preview is for, and which phases are planned versus source-reviewed or verified.

### Proposed fix
Update only the inaccurate copy after confirming current labels and flows. Keep privacy and install claims unchanged unless separate evidence justifies a change.

### Acceptance criteria
- [ ] README does not promise an ordinary full-screen due alert if the selected setting maps to banners/widget.
- [ ] Preview behavior is described separately from ordinary alert behavior.
- [ ] Roadmap statuses match the execution plan and evidence level.
- [ ] Existing install, privacy, and compatibility claims are not broadened.

### Tests required
Review links and wording against source/docs; no automated tests.

### Needs-Mac-verify
Yes — confirm visible alert labels and flow on the current app build before changing user-facing claims.

### Dependencies
Run the exact candidate CI and the relevant alert portion of the manual Mac QA checklist.

### Risk of breaking existing behavior
Copy changes could mislead users if source mappings or UI labels differ from docs. Verify the live build before publishing the wording.

### Issue 08
Title: Reconcile backlog and release-readiness claims with current CI evidence
Labels: docs, ci, tests, needs-mac-verify, severity:major
Milestone: P0 Safety net

### Summary
Separate successful CI evidence for main from the unverified 1.0.4 candidate and remove stale environment-specific claims when evidence supports it.

### Evidence
- `docs/RELEASE_READINESS.md:3,22-50` says nothing has been compiled/run and CI has not run on the branch.
- `docs/BACKLOG.md:5,20-28,54-62,113-118,272-278,316` has status text that refers to no Swift toolchain or candidate CI still being outstanding.
- Swift CI runs [#93](https://github.com/gagankishoreint-glitch/SpacedOut/actions/runs/51644256572) and [#94](https://github.com/gagankishoreint-glitch/SpacedOut/actions/runs/51644264726) succeeded on docs-only PR heads based on main.
- PR #16 and #17 changed documentation/configuration only; they did not include the separate candidate source changes described as uncommitted in `docs/RELEASE_READINESS.md`.

### Repro steps
Compare the exact workflow-run SHAs and changed-file lists with the candidate status described in the execution plan and release-readiness document.

### Expected behavior
Docs distinguish main-source CI success from candidate-source verification and do not claim tests or manual QA that were not run.

### Proposed fix
Update only status/evidence statements, link the run URLs and SHAs, and keep candidate and manual Mac QA gates open until their exact evidence exists.

### Acceptance criteria
- [ ] Successful main-source CI runs are recorded with exact SHA and URL.
- [ ] No run is presented as validating the separate unpublished candidate.
- [ ] Stale “no toolchain” statements are revised only where new evidence supersedes them.
- [ ] Manual Mac QA remains pending until performed.

### Tests required
Documentation and evidence review; verify workflow run status and changed-file lists.

### Needs-Mac-verify
No for recording CI evidence; yes for any manual QA result added to release readiness.

### Dependencies
Build and test the exact 1.0.4 candidate on macOS CI.

### Risk of breaking existing behavior
Documentation only. The main risk is overstating evidence or accidentally closing a gate that remains open.

## Deferred topics

These stay in the broader backlog and are not included in the first-batch script:

- Adaptive model thresholds, actions, daily pressure limits, and reset controls: defer until current outcomes and real-use data are verified. Synthetic tests cannot establish usefulness.
- Signing, hardened runtime, and notarization: defer until correctness/QA gates are cleared and maintainer signing inputs are available.
- Visual redesign, first-run positioning, and five-user promise testing: defer until the current interaction flow is verified and a research script is approved.
- Shortcut conflicts and menu-bar crowding: defer to the UX validation batch; no repository evidence establishes prevalence.
- Encryption at rest, title redaction beyond the existing export flow, history/activity-log deletion semantics, and retention policy changes: defer until privacy and persisted-data decisions are approved.
- Explicit-year slash dates and other low-priority parser feature gaps: defer behind the locale display defect and the candidate verification gate.
- Concurrency warning cleanup and other minor maintenance items: defer until they affect the current supported Swift toolchain or a verified user scenario.

