# Phase 5 — Privacy and retention specification

Status: **implemented in source; not compiled or run.** Evidence labels: source-reviewed, static checks passed. Runtime checks are listed in `PHASE2_MANUAL_QA.md` (Phase 5 section) and are not claimed.

## 1. Principles

- Local only. SpacedOut has no account, no telemetry, and no analytics. Source review found no network code and no diagnostic logging in `Sources/`.
- No external collection without explicit approval. None is added in Phase 5.
- The user controls clearing, retention, and export. Nothing is deleted by surprise.
- Historical outcomes and user settings are preserved through migration.
- No adaptive recommendations (Phase 7).

## 2. Storage disclosure

Settings → Export & Storage now says:

> Reminders, history, and the activity log are stored as plain text (JSON) in `~/Library/Application Support/SpacedOut/state.json` on this Mac. The app is not sandboxed (`app-sandbox` is `false` in `AppResources/SpacedOut.entitlements`), and the app does not set file protection or file permissions, so the file has whatever permissions the process umask gives it. Runtime check pending. Apple Reminders and Calendar sync copies reminder titles, due dates, and a notes line `Created with SpacedOut [<reminder UUID>]` into those apps. Private reasons and first steps are not copied there (source review; EventKit not testable here).

Encryption at rest is **not** implemented. Adding it is an open decision (section 7).

## 3. Retention

| Setting | Values | Default | Applies to |
| --- | --- | --- | --- |
| `AppSettings.dataRetention` | Keep forever, 30 days, 90 days, 1 year | **Keep forever** | History entries (by `finishedAt`) and activity log entries (by `timestamp`) |

Rules:

1. An entry is removed when it is **older than** the window. An entry stamped exactly at the cutoff is kept.
2. The window is a fixed count of 24-hour periods, so time zones and daylight saving time do not change the result.
3. Open reminders are never removed. Retention is applied to history and the activity log only.
4. The rule is applied at launch, when the setting changes, and after each new history entry.
5. The shortest choice (30 days) is longer than a day, so today's Insights are never affected by retention.
6. Removed entries cannot be recovered. Settings copy says so.
7. Skipped entries follow the same retention as other history. A separate skipped window is an open decision.

Reasoning for the default: the request requires that historical outcomes be preserved. Keeping everything until the user chooses otherwise meets that requirement.

Damaged-file backups are **not** covered by retention. They are removed by Reset Everything, and Phase 8 caps them at the newest 5 (`RecoveryBackupPolicy.keepCount`, provisional). Identical damaged payloads are kept once.

## 4. Deletion controls

| Control | Location | Removes | Confirmation |
| --- | --- | --- | --- |
| Delete one history entry | History window | One entry | Existing |
| Clear task history | History window | All history | Existing dialog |
| Clear activity log | History window | All activity log entries | Existing dialog |
| Retention period | Settings → Export & Storage | Entries past the window, automatically | Explained in place |
| Reset Everything | Settings → Export & Storage | Reminders, history, activity log, pending sync deletions, settings, damaged-file backups | Dialog text: "Removes local reminders, history, the activity log, damaged-file backups, and settings. Apple Reminders and Calendar items that SpacedOut created are not removed by this reset." |

Apple Reminders and Calendar items are not removed by Reset Everything. The user removes them in those apps. This matches current behavior, which was confirmed in source. Changing it would require a new deletion path, which is an open decision.

## 5. Export title review

Before ICS or activity-log export, SpacedOut asks:

> Include reminder titles in this [calendar file | activity log]? N titles would be written as plain text. Without titles, the file keeps times, durations, and outcomes, and replaces each title with a placeholder.

Buttons: **Include Titles**, **Omit Titles**, **Cancel**. There is no remembered choice, so each export asks again.

| Export | With titles | Without titles |
| --- | --- | --- |
| ICS | Titles in `SUMMARY` and `VALARM` | `SpacedOut reminder` / `SpacedOut entry`; no title text |
| Activity log | Title on each line | `[title omitted]`; line count and details unchanged |

Correction: activity-log `details` can contain titles. Edit entries record `title '<old>' -> '<new>'`. Export with Omit Titles now also replaces that note (`ActivityLogRedaction`, tests `test_omitTitlesAlsoRedactsTitleChangeNotesInActivityLogDetails` and `test_omitTitlesLeavesDetailsWithoutTitlesUnchanged`; not run). The stored log is not rewritten, so historical entries keep their text in the app. Whether new edits should stop storing titles in `details` is an open decision (P5-11).

## 6. Integrations and data flows

| Integration | Sent | Not sent | Permission | Default |
| --- | --- | --- | --- | --- |
| Apple Reminders | Title (paused items prefixed `[Paused]`), due date, note `Created with SpacedOut [<uuid>]` | Private reason, first step, history | Reminders access, requested by the OS | Sync on (unchanged) |
| Apple Calendar | Title, due date, UUID note | Private reason, first step, history | Calendar access, requested by the OS | Sync on (unchanged) |

Source review found no `privateReason` or `firstStep` in EventKit writes. A unit test over the EventKit payload is not possible without EventKit, so this is **source-reviewed only**.

Permission state is read from the system in Settings (Phase 4). The defaults are unchanged. Contextual opt-in, which the request mentions, is proposed but not implemented. It needs approval because it changes defaults.

## 7. Open decisions (proposals only)

1. Encryption at rest for `state.json` and backups. Not implemented. It needs a reviewed migration and recovery design first.
2. ~~Automatic cap or pruning for damaged-file backups.~~ Implemented in Phase 8 (cap of 5, provisional).
3. Whether Reset Everything should also remove Apple items. It does not today.
4. Skipped retention as a window separate from history.
5. Integration defaults: contextual opt-in is proposed; current defaults are unchanged.
6. **Dismiss outcome conflict.** Correction (Phase 8, source-verified): the notification Dismiss action does not change the reminder, which matches the spec. The `.dismiss` resolution archives as `.dismissed`, but no current UI control calls it. The latent path is kept unchanged, and whether to remove it is a release decision. The protected spec says dismissal leaves the item open. Phase 5 does not change reminder behavior. A decision is needed before the outcome is treated as final.
7. Whether the default export choice should be "Omit Titles". It currently defaults to "Include Titles" to match prior behavior, with an explicit prompt.

## 8. Migration

- `AppSettings.dataRetention` is optional on decode. A missing or unknown value becomes **keep forever**. Other settings are preserved (tested).
- `HistoryEntry` and `ActivityLogEntry` decode leniently. Optional fields get explicit defaults. `createdAt`, `finishedAt`, `outcome`, and `kind` remain required. A missing outcome is never guessed as completed (tested).
- `currentSchemaVersion` stays at 4. No data is rewritten at launch, except when a retention limit removes entries.
- A damaged file is still backed up and the load still fails, as before. Phase 5 made Reset Everything remove backups. Phase 8 bounds them: the newest 5 are kept, and a repeated failure on the same bytes adds nothing.

## 9. Tests

`Tests/SpacedOutCoreTests/Phase5PrivacyTests.swift`. Source-level only. Not run.

Covers ICS skipped labelling, title omission in ICS and activity log, retention boundaries and open-reminder protection, retention at launch, deletion through reset, backup removal, settings and history migration, partial records, and metric definitions. See `PHASE5_METRICS.md` for the metric tests.
