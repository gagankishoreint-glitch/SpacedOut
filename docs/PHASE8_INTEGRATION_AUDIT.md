# Phase 8 — Integration audit

**Status:** implementation and documentation work complete in Arena. Source-reviewed. **Not compiled, not run.** This audit cannot establish that the code builds or that any test passes. Release readiness is a separate assessment and is not claimed here. See `RELEASE_READINESS.md`.

Branch `arena/2fe128d1-spacedout`, base commit `8777ee3`. Changes are uncommitted.

## 1. Method

- Read the execution plan, backlog, design system, and each phase's handoff record.
- Traced each cross-phase boundary in source with targeted reads and greps. Greps are not exhaustive.
- Checked each test's expectation against the source it exercises. Three test expectations written earlier in this phase were wrong and were corrected before this audit (see §6).
- Added deterministic integration tests for the boundaries that no existing per-phase test crossed.

Evidence labels: **source-reviewed** (read in source, not run), **static checks passed** (heuristic or grep-level only), **authored, not run** (test exists, has not executed), **verified** (executed successfully). Nothing in this document is verified.

## 2. Integration matrix

Test counts are `func test` occurrences in each file (source count, not executed).

| Phase | Implemented | Main source files | Tests (count, not run) | Static checks | Depends on | Known defects and open decisions | Verification still required |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **0 Foundation** | Swift package and test layout (pre-existing) | `Package.swift`, `Tests/` | Not re-audited this phase | None this phase | — | None recorded | `swift build`, `swift test`, CI |
| **1 Correctness** | B9 clamp of target date to 365 days; B10 adjust during Starting preserves quiet countdown; B11 snooze only for due or Starting reminders | `TimerEngine.swift` | In `TimerEngineTests` (B9–B11 cases) | `bash -n` on build scripts | 0 | B9–B11 implemented; verification blocked. Phase 1 accepted as source-reviewed | Test execution; CI run cited in baseline doc is for `main`, not this branch |
| **2 Honest outcomes and alerts** | Frozen candidate: distinct Completed, Skipped, Dismissed; alert actions | Phase 2 files (pre-existing dirty work) | Pre-existing suite | None | 1 | Source-reviewed candidate, unverified | Manual QA entries (consolidated, deferred) |
| **3 Design system** | `ReminderPresentation.swift`; label-only changes in row, widget, alert, notifications; `DESIGN_SYSTEM.md` | `ReminderPresentation.swift`, `DESIGN_SYSTEM.md` | `ReminderPresentationTests` (9) | Grep only | 2 | Visual Directions A, B, C open; A provisional | Visual, VoiceOver, keyboard review |
| **4 Interface redesign** | U1 alert intensity split from quiet-start (with migration); U2 Today layout; U3 Insights terms; U4 capture correction and fallback notices; U5 timer value and undo; U6–U7 consistency and VoiceOver | `AlertPreferences.swift`, `CaptureFeedback.swift`, `TodayLayout.swift`, `QuickInputParser.swift`, `AppCoordinator.swift`, `SettingsView.swift`, `HistoryView.swift`, `ReminderRowView.swift`, `FullScreenAlertView.swift`, `FloatingWidgetView.swift`, `NotificationService.swift` | `AlertPreferenceMigrationTests` (10), `TimerAdjustmentUndoTests` (9), `Phase4PresentationTests` (15), `Phase4IntegrationTests` (18) | Grep; bracket balance; `git diff --check` | 2, 3 | Gentle and undeliverable banner opens the widget as fallback (fixed). Two items from the Phase 4 handoff remain open (defects 7 and 8; the backlog does not number them, which is a documentation gap). Open source-review gaps: "Still open" empty state, Settings states, `FullScreenAlertView` line 191 wording, permission refresh on activation. Notification Dismiss leaves the reminder queued (residual, by design) | Build, tests, VoiceOver, keyboard, visual review; default decisions (alert intensity, quiet-start, integration defaults) |
| **5 Privacy and honest metrics** | `DataRetention.swift` (age-based history and activity-log retention, default keep forever); ICS title omission and outcome labels; `InsightsMetrics.swift` rewrite (wall-clock wording, outcome definitions); lenient decoding; Reset removes damaged-file backups; S1 definitional test added with the wrapped test kept | `DataRetention.swift`, `ICSExporter.swift`, `InsightsMetrics.swift`, `Persistence.swift`, `TimerEngine.swift`, `Models.swift`, `SettingsView.swift`, `HistoryView.swift` | `Phase5PrivacyTests` (28, including 2 added in Phase 8) and the S1 rewrite in `TimerEngineTests` | Grep; bracket balance; `git diff --check` | 4 | See §4 for closed and open items | Build, tests, EventKit runtime, ICS in Calendar, manual QA |
| **6 Real-world validation** | Not started (final gate; cannot be simulated) | — | — | — | 7, 8 | Pending | Consolidated gate after Phases 7 and 8 |
| **7 Adaptive insights** | Read-only, deterministic calculation; collapsed History disclosure; Recorded facts and Suggestions separated; response-time wording now names Not now | `AdaptiveInsights.swift`, `AdaptiveInsightsView.swift`, `HistoryView.swift`, `TimerEngine.swift` (`adaptiveInsights` wrapper) | `Phase7AdaptiveInsightsTests` (34) | Grep; bracket balance | 5 (metric definitions), 1–4 | Thresholds provisional. Planned-duration fallback for legacy records (§5). Default-duration suggestion kept as a documented decision (§5) | Build, tests, approval of thresholds, manual QA |
| **8 Integration** | Bounded damaged-file backups; no new titles in edit log text; one outcome label source; corrected wording and docs | `Persistence.swift`, `TimerEngine.swift`, `Models.swift`, `ICSExporter.swift`, `HistoryView.swift`, `AdaptiveInsights.swift`, `Phase8IntegrationTests.swift` | `Phase8IntegrationTests` (17) | Grep; bracket balance; `git diff --check` | 1–5, 7 | §6 and §7 | Build, tests, CI on candidate SHA |

Totals (source count): 214 `func test` occurrences across `Tests/SpacedOutCoreTests`. Core-layer tests cover the logic. SwiftUI surfaces (`SpacedOutApp`) have no unit tests in this repository. Their accessibility and layout claims rest on source review and pending manual QA.

## 3. Cross-phase consistency

| Area | Check | Result | Action |
| --- | --- | --- | --- |
| Reminder state and outcomes | Complete, Skip, and Dismiss archive a history entry. Not now calls `snoozeReminder`, which reschedules and writes no history. | Consistent. Existing test `testSnoozeAndCompleteRecordsHistoryAndStats` covers the snooze path. | None |
| Dismiss | Notification Dismiss returns early in `handleNotificationAction`. The `.dismiss` branch of `resolveAlert` archives as `.dismissed`, but no current UI control calls it (source grep). | The notification path matches the spec. The archive path is latent. | Corrected the docs (P5-8). Behavior unchanged. Release decision recorded. |
| Not now and the response metric | `.snooze(seconds: 300)` calls `snoozeReminder`, which sets `firstActionAt` if the reminder is due or starting. `timeToActionSeconds` is `firstActionAt` minus `alertShownAt`. | Not now counts as a response. The Phase 7 label previously said "first action" without saying so. | Renamed to "Time to first response" and named Not now. Test added. |
| Alert and notification routing | Phase 4 `AlertPresentationPolicy` decides widget opening; Gentle with undeliverable banner opens the widget. | Consistent with Phase 4 tests (not run). | Authored tests cover it (not re-run) |
| Persistence and migration | Lenient decoders; schema version 4; no rewrite at launch except when retention removes entries. | Consistent. Verified only in source. | Added a whole-file fixture test (§7) |
| Retention at launch | `loadInitialState` applies `DataRetention.apply`. Settings changes apply it in `updateSettings`. Archive applies it. | Consistent. Open reminders are never passed to the retention function. | Integration test added (§7) |
| Reset and deletion | Reset clears reminders, history, activity log, pending sync deletions, settings, and damaged-file backups. Deleting a history entry or clearing history does **not** remove activity-log events, because history does not store the reminder ID. | Reset is complete for local data. Deletion is partial. | Recorded as P8-6 (open). Not changed, because linking requires a schema decision. |
| Export privacy: titles | ICS replaces titles with placeholders when titles are omitted. Activity-log `reminderTitle` is replaced. Legacy edit notes in `details` are now redacted on export. | Consistent after the Phase 8 fix (§6). | Tests added (§7) |
| Export privacy: excluded content | `privateReason` and `firstStep` are not in ICS or activity-log output. Edit-log notes say "private note updated" and "first step updated" with no content. | Consistent (tested for ICS and activity log). Apple sync not testable here. | Test added (§7) |
| Apple integration | `AppleRemindersService` writes title, notes (`Created with SpacedOut [<UUID>]`), and due date. Grep finds no `privateReason` or `firstStep` in the write path. | Source-reviewed. EventKit not testable here. The UUID in notes is a disclosed identifier. | Documented in the privacy spec. Runtime check pending. |
| Insights calculation | Every category uses fields that exist on `HistoryEntry`. Recorded clock time is wall time. | Consistent. Planned-duration fallback issue recorded (§5). | Documented |
| Insights and retention | Insights read retained history only. A shorter retention limit reduces the effective window and is disclosed. | Consistent. | Test added (§7) |
| Recorded time and completion | `actualElapsedSeconds` equals creation to completion. Daily total and Insights clock time agree. | Consistent. | Test added (§7) |
| Outcome labels | History shows Skipped or Dismissed under non-completed rows. ICS shows Completed, Skipped, or Dismissed. The activity log uses the same words. | Consistent. Labels were duplicated as string literals. | Moved to `HistoryOutcome.label` (§6). Test added. |
| Accessibility and keyboard | Phase 3–4 label and keyboard changes; Phase 7 rows are single VoiceOver elements with explicit labels. | Source-reviewed only. No unit-testable surface. | Manual QA entries in `PHASE2_MANUAL_QA.md` |
| Settings defaults and legacy compatibility | `AppSettings` decodes leniently. Missing retention means keep forever. Legacy notification style migrates. Alert defaults remain provisional (`.prominent`, `.nonblocking`). | Consistent. Defaults unchanged. | Tests exist (Phase 4 and 5) |

## 4. Phase 5 items: closed and still open

**Closed in source (authored, not run):**

- **Bounded damaged-file backups.** The newest 5 are kept (provisional). Identical damaged payloads are stored once. Names are unique within a second. Only files matching `state.corrupt.<epoch>[.<suffix>].json` are ever pruned. Tests: 9 in `Phase8IntegrationTests` (4 pure policy, 5 store).
- **No new raw titles in edit-log text.** Edits now record `title changed`. Historical entries still contain `title '<old>' -> '<new>'`, and export with Omit Titles redacts them. The stored log is not rewritten. Tests: 2 in `Phase5PrivacyTests`, 2 in `Phase8IntegrationTests`.
- **Migration fixtures.** A whole-file fixture with an older schema, partial history, and a legacy edit note loads through the real store and engine. Outcomes are kept, elapsed time is derived, and no backup is created. Test: 1 in `Phase8IntegrationTests`.
- **Retention audit.** Covered in §3. Retention applies at launch, on settings change, and on archive. It never touches open reminders. Reset removes backups.
- **Private content exclusion.** Tested for ICS and the activity log, open and completed reminders, with and without titles. Apple sync is source-reviewed only.
- **Storage documentation.** Corrected in `PHASE5_PRIVACY_RETENTION.md`, `PHASE5_DATA_INVENTORY.md`, and `BACKLOG.md` (§8).
- **Outcome label source.** One definition, `HistoryOutcome.label`, used by export and History.

**Still open:**

- **Encryption at rest** (P5-10). Not implemented. Requires a reviewed migration and recovery design. No scheme was introduced.
- **Dismiss decision** (P5-8). Latent archive path. Release decision required (§5).
- **Deleting history does not remove its activity-log events** (P8-6). History has no reminder ID to link them. Fixing this needs a schema change and a product decision.
- **Reset does not remove Apple items.** This matches the confirmation text. Whether it should is open.
- **EventKit runtime behavior** (P5-9). Cannot be tested here.
- **Planned-duration fallback for legacy records** (§5, P8-5).
- **Missing reminder duration defaults to 900 seconds** on decode (`ReminderItem`). Recorded here; it is a fallback value, not a recorded one. No change.
- **Metric approval** (P5-7). Definitions are implemented; approval is open.

## 5. Phase 7 integration audit

**Fields used.** Each category reads only fields that exist on `HistoryEntry` or in `ActivityLogEntry` (which Phase 7 does not use): `outcome`, `createdAt`, `finishedAt`, `actualElapsedSeconds`, `plannedDurationSeconds`, `timeToActionSeconds`. Verified against `Models.swift`.

**Thresholds and suppression.** Each threshold is a constant in `AdaptiveThresholds`. Each suppression reason is asserted in the tests. All thresholds are provisional and unapproved.

**Response-time wording.** Corrected (§6). The label is "Time to first response", and the explanation names Not now and says it reschedules the reminder. It also says the value is not a start time.

**Clock time and focus.** The clock-time explanation says it includes waiting time and is not focus time. Phase 7 never computes focus time. The Phase 5 test `test_insightsTileTitlesNeverImplyFocusTime` covers the Phase 5 tiles. No Phase 7 test asserts the word "focus" is absent from the clock-time wording, but the copy test rejects "focus" outside the phrase "not focus time".

**Synthetic results.** The tests use fixed synthetic data. The UI and the report say that Insights describe recorded history and make no effectiveness claim.

**Default-duration suggestion.** Kept as a documented decision, not removed silently. It is the only suggestion category. **Caveat found in this audit:** when a legacy history record has no `plannedDurationSeconds`, the decoder sets planned duration to the elapsed time (`HistoryEntry` decoder). The value is then persisted as if it were recorded. That can bias this suggestion for older data. There is no marker to tell derived values from recorded ones. Options for a release decision: (a) keep, and disclose the caveat; (b) add an optional `plannedDurationRecorded` field in a new schema version; (c) exclude records older than the schema change. This phase makes no change.

## 6. Defects fixed in Phase 8

1. **Edit log exposed both titles.** Edit entries stored `title '<old>' -> '<new>'` in `details`. Omitting titles on export did not cover it. *Fixed:* new edits store `title changed`. Export redacts the legacy form. Stored text is unchanged.
2. **Damaged-file backups were unbounded and duplicated.** Each failed load wrote a new backup, names used one-second timestamps that could collide, and nothing pruned them except Reset. *Fixed:* newest 5 kept, identical payloads stored once, unique names, injectable clock. Reset still removes all owned backups.
3. **Response-time wording did not account for Not now.** *Fixed:* renamed and reworded (§5).
4. **Outcome labels were duplicated.** *Fixed:* `HistoryOutcome.label` is the single source.
5. **Documentation overstated behavior.** Corrected: the notification Dismiss archive claim (wrong), the activity-log details claim (wrong), the backup claims (unbounded, now bounded), the storage claims (now stated from source), and the Phase 7 "first action" wording.
6. **Three test expectations written in this phase were wrong.** Corrected before this audit: the repeated-load backup name, the same-epoch tie-break order, and an unused report block. None were executed, so the corrections were found by reading source.

## 7. New regression tests (`Phase8IntegrationTests.swift`, 17 methods, not run)

- Backup policy (pure): newest five kept by epoch; foreign files never pruned; same-epoch tie-break; unique suffix when the name is taken.
- Backup store: repeated failure on identical bytes keeps one backup; seven distinct payloads bounded to the newest five; same-second payloads do not overwrite; a valid file creates no backup; Reset removes only owned backups.
- Titles and excluded content: renaming logs no title; historical title notes are redacted on export while stored text is unchanged; private reason and first step absent from every export variant.
- Migration: an older whole-file fixture loads through the real store and engine.
- Retention and Insights: shortening retention removes history and log entries, and Insights follow.
- Completion and recorded time: five one-hour completions agree across history, daily total, and Insights.
- Snooze as first response: a real snooze path records the response time, and Insights wording names Not now.
- Outcome labels agree across export and activity-log kinds.

Existing coverage relied on, not duplicated: notification fallback (`Phase4IntegrationTests`, 6 policy tests), legacy settings (`AlertPreferenceMigrationTests`, `Phase5PrivacyTests`), reset (`test_resetEverythingClearsLocalDataAndRestoresDefaults`), ICS labels (`test_icsLabelsEachOutcomeDistinctly`), and Insights reset (`Phase7AdaptiveInsightsTests`).

## 8. Storage and file behavior (from source)

- **Location.** `~/Library/Application Support/SpacedOut/state.json`, from `FileManager.urls(for: .applicationSupportDirectory)`. Backups sit in the same folder.
- **Sandbox.** `AppResources/SpacedOut.entitlements` sets `com.apple.security.app-sandbox` to `false`. The app is not sandboxed.
- **Format.** Plain JSON, pretty-printed, sorted keys, ISO 8601 dates. No encryption.
- **Write.** Written to a temporary file in the same folder, then moved into place with `replaceItemAt` (or `moveItem` for the first write).
- **Permissions and protection.** Not set in code. The file takes the process's default permissions (umask-dependent). No file-protection class is set. Runtime check pending.
- **Contents.** Titles, private reasons, first steps, timing, outcomes, settings, Apple identifiers, and activity-log text.
- **Backups.** Written on a failed load, bounded to 5 (provisional), deduplicated, removed by Reset.
- **Other readers.** `WatchdogService` loads the store through its own `AtomicJSONStore()` instance. A failed load there also writes a backup, which the deduplication and bound apply to.
- **Logging.** No logging or network code found in `Sources` in the searches run. The search was limited and is not exhaustive.

## 9. Changed-file inventory (this phase)

New:
- `Tests/SpacedOutCoreTests/Phase8IntegrationTests.swift`
- `docs/PHASE8_INTEGRATION_AUDIT.md`
- `docs/RELEASE_READINESS.md`

Edited in this phase:
- `Sources/SpacedOutCore/Persistence.swift` (rewritten: `RecoveryBackupPolicy`, bounded backups, injectable clock; `InMemoryStateStore` unchanged)
- `Sources/SpacedOutCore/TimerEngine.swift` (edit-log text `title changed`)
- `Sources/SpacedOutCore/DataRetention.swift` (redaction comment and legacy prefix note)
- `Sources/SpacedOutCore/Models.swift` (`HistoryOutcome.label`)
- `Sources/SpacedOutCore/ICSExporter.swift` (`statusTag` uses `label`)
- `Sources/SpacedOutCore/AdaptiveInsights.swift` (category title and explanation wording)
- `Sources/SpacedOutApp/Views/HistoryView.swift` (`entry.outcome.label`)
- `Tests/SpacedOutCoreTests/Phase5PrivacyTests.swift` (2 tests added in Phase 8)
- `docs/PHASE5_DATA_INVENTORY.md`, `docs/PHASE5_PRIVACY_RETENTION.md`, `docs/PHASE5_METRICS.md` (corrections)
- `docs/PHASE7_ADAPTIVE_INSIGHTS.md` (wording and Dismiss note)
- `docs/BACKLOG.md`, `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md`, `docs/PHASE2_MANUAL_QA.md`

Protected documents (`NEXT_CYCLE_BASELINE.md`, `PRODUCT_EXPERIENCE_SPEC.md`, `VISUAL_DIRECTIONS.md`) were not modified.

## 10. Static checks run

- Delimiter balance (`{}`, `()`, `[]`) on each changed Swift file after string and comment removal. Heuristic only. Passed on all changed Swift files.
- Grep for stale names and for the removed wording ("Time to first action" in `Sources` and `Tests`). Re-run before handoff.
- Source signature audit for every call from new code into existing APIs, including `HistoryEntry`, `PersistedState`, `TimerEngine`, `AppSettings`, `ActivityLogEntry`, `MutableTestClock`, and `recordNotificationSubmission`.
- `git diff --check`. Passed.

Not run: `swift build`, `swift test`, SwiftFormat, SwiftLint, macOS CI.

## 11. Decisions still open (proposals only; no behavior changed)

1. Latent Dismiss archive path: remove, or keep and document (P5-8).
2. Encryption at rest and its migration and recovery design (P5-10).
3. Backup cap value (5 is provisional).
4. Planned-duration fallback for legacy records: disclose, add a marker, or exclude (§5).
5. Linking history deletion to activity-log events (P8-6).
6. Whether Reset should also remove Apple Reminders and Calendar items.
7. Default alert intensity, default quiet-start, quiet-start duration, integration defaults (Phase 4 proposals).
8. Phase 7 thresholds and whether the default-duration suggestion stays.
9. Metric approval, and wrapper removal after macOS CI passes on the S1 definitional test (P5-7).
