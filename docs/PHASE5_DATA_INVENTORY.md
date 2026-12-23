# Phase 5 — Data inventory and data flow

Status: **source-reviewed** (2026-12-21). Based on reading `Sources/` and `Tests/`. Nothing here was compiled or run. Runtime behavior, EventKit read-back persistence, and file permissions are **unverified**.

## 1. Storage

| Item | Value | Evidence |
| --- | --- | --- |
| Store | Single JSON file, `Application Support/SpacedOut/state.json` | `Persistence.swift` (`AtomicJSONStore`) |
| Format | Plain text JSON, pretty-printed, sorted keys, ISO-8601 dates | `AtomicJSONStore.save` |
| Write | Temp file, then atomic replace | `AtomicJSONStore.save` |
| Encryption or file protection | None set in code | Source review |
| Damaged-file backup | Raw bytes copied to `state.corrupt.<epoch>.json` beside the store before the load error is thrown | `AtomicJSONStore.load` |
| Schema version | `PersistedState.currentSchemaVersion = 4` (unchanged in Phase 5; new fields are optional) | `Models.swift` |

## 2. Persisted user-data fields

Sensitivity: **T** = title or free text, **R** = private reason (never shown in banners or sent to Apple sync), **F** = first step text, **M** = timing, **I** = identifier, **S** = setting, **B** = boolean or count.

| Record | Field | Class | Notes |
| --- | --- | --- | --- |
| `ReminderItem` | `title` | T | Shown in UI, history, activity log, ICS, Apple Reminders/Calendar |
| `ReminderItem` | `privateReason` | R | Excluded from banners and Apple sync; not in ICS, activity log, or history (grep) |
| `ReminderItem` | `firstStep` | F | Optional; not in ICS, activity log, or history (grep) |
| `ReminderItem` | `targetDate`, `createdAt`, `startedAt`, `dueAt`, `completedAt`, `alertShownAt`, `firstActionAt`, `helpStartChosenAt` | M | Timing; `firstActionAt` and `alertShownAt` give time-to-action |
| `ReminderItem` | `snoozeCount`, `totalSnoozedSeconds`, `pausedRemainingSeconds`, `status`, `accent`, `preAlertSent` | B / M | Behavioral |
| `ReminderItem` | `externalReminderID`, `externalCalendarEventID` | I | Links to EventKit items |
| `HistoryEntry` | `title` | T | Kept after the reminder closes |
| `HistoryEntry` | `plannedDurationSeconds`, `actualElapsedSeconds`, `createdAt`, `finishedAt`, `dueAt`, `timeToActionSeconds` | M | `actualElapsedSeconds` is wall-clock time from creation |
| `HistoryEntry` | `outcome`, `snoozeCount`, `accent`, `hadFirstStep` | B | `hadFirstStep` is a boolean only; no first-step text is stored |
| `ActivityLogEntry` | `reminderTitle` | T | Copies the title at event time; no cap on count (before Phase 5) |
| `ActivityLogEntry` | `details`, `kind`, `timestamp`, `reminderID` | M / B | `details` are fixed strings, durations, and times; none contain titles (source review) |
| `PendingSyncDeletion` | `reminderID`, `calendarEventID` | I | Queued EventKit deletions; cleared on reset |
| `AppSettings` | display, theme, widget size and opacity, shortcut, sound, haptics, quick presets, default duration | S | Local preferences |
| `AppSettings` | `appleRemindersListName`, `appleCalendarName`, sync toggles | S | Integration names and switches |
| `AppSettings` | `widgetOrigin` | S | Screen position |
| `AppSettings` | `launchAtLogin`, `accountabilityWatchdogEnabled`, `alertIntensity`, `quietStartMode` | S | Behavior settings |
| `AppSettings` | `dataRetention` | S | **New in Phase 5.** Defaults to keep forever. Optional on decode |
| `PersistedState` | `lastSeenAt` | M | Refreshed on save while reminders exist |
| Backup file | Raw copy of damaged `state.json` | T / M / I | Phase 8: newest 5 kept (provisional); identical payloads kept once; removed by Reset Everything |

## 3. Data flow

| From | To | Content | Control |
| --- | --- | --- | --- |
| User input | `TimerEngine` → `state.json` | All record fields above | Settings and per-item actions |
| `TimerEngine` | `history` and `activityLog` | Titles, outcomes, timing | Retention period (new); delete entry; clear history; clear activity log; reset |
| `history` | ICS file (Export Reminders & History) | Titles by default; timing; outcome labels | **Phase 5:** title choice before each export |
| `activityLog` | Text file (Export Activity Log) | Titles by default; details | **Phase 5:** title choice before each export |
| Reminders | Apple Reminders (EventKit write) | Title (paused items prefixed `[Paused]`), due date, notes `Created with SpacedOut [<uuid>]` | Sync toggle; list name |
| Reminders | Apple Calendar (EventKit write) | Title, due date, UUID note | Sync toggle; calendar name |
| Apple read-back | `ExternalSyncSnapshot` in memory | External reminder and calendar titles | **Unverified:** whether any read-back title is persisted |
| Engine | Network | None found | Source review: no `URLSession`, `URLRequest`, or `http` in `Sources` |
| Engine | OS logs | None found | Source review: no `print`, `NSLog`, `os_log`, `Logger`, `debugPrint`, or `dump` in `Sources` |

## 4. Duplication and exposure

1. **Titles repeat in five places:** reminder, history, activity log, ICS, and Apple items. Export and reset now have explicit controls. Duplication itself is kept, because the activity log and history are user-visible records.
2. **External identifiers persist twice:** on `ReminderItem` and in `pendingSyncDeletions`. The second copy is needed only until deletion completes. Reset clears it.
3. **Corrupt backups hold full user data.** Reset Everything removes them. Phase 8 caps them at 5 (provisional).
4. **ICS exported skipped entries as Dismissed.** Fixed in Phase 5 (`ICSExporter.statusTag`).
5. **Activity log and history had no age limit.** Phase 5 adds a user-chosen limit. The default keeps everything.
6. **`dailyStats` labelled wall-clock time as minutes and rounded each reminder up to one minute.** Fixed in Phase 5 (see `PHASE5_METRICS.md`).
7. **Reset does not remove Apple items.** This is accurate per source: EventKit removal runs only from `pendingSyncDeletions`, and reset clears that queue. The Reset confirmation now states it. Whether a user expects reset to remove Apple items is an open decision.

## 5. Deletion paths

| Path | Removes | Does not remove |
| --- | --- | --- |
| Delete a history entry | One `HistoryEntry` | Reminders, activity log |
| Clear history | All `HistoryEntry` values | Activity log, reminders |
| Clear activity log | All `ActivityLogEntry` values | History, reminders |
| Retention period (new) | Entries older than the period from history and activity log | Open reminders, settings, damaged-file backups |
| Reset Everything | Reminders, history, activity log, pending sync deletions, settings, damaged-file backups (new) | Apple Reminders and Calendar items |

## 6. Open items and unverified runtime

- EventKit read-back titles: confirm in code and at runtime whether they reach `state.json` or the activity log.
- File permissions on `state.json` and backups: not set in code. The app is not sandboxed (`app-sandbox` false), so the file sits in the ordinary Application Support folder with umask-dependent permissions. No file-protection class is set. Runtime check is pending.
- Grep coverage for logging and network is limited to the listed symbols. "None found" is provisional.
- Correction (Phase 8, source-verified): `dismissReminder` archives as `.dismissed`, but no current UI control calls it. The notification Dismiss action returns early in `handleNotificationAction` and leaves the reminder queued. The spec says dismissal leaves the item open. This conflict is recorded as an open decision; reminder behavior was not changed in Phase 5.
