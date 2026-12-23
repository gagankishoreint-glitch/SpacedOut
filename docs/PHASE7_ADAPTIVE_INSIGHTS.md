# Phase 7 — Adaptive insights

**Status:** implemented and source-reviewed. **Unverified:** not compiled, not run, no macOS CI, no manual QA. Synthetic data validates logic and edge cases only; it does not establish that any insight is useful to a real user.

This document is the Phase 7 spec and completion record. Thresholds below are **provisional proposals**, not approved product decisions.

## 1. Scope and acceptance criteria

Phase 7 adds read-only insights computed from history the app already stores. It is deterministic, has no I/O, and never writes to reminders, settings, or history.

Acceptance criteria (from the execution plan and the protected product spec):

- Read-only. No insight writes to reminders, settings, or history, and no insight changes behavior.
- No telemetry, no network calls, no persisted cache. Insights are recomputed on each view.
- Recorded facts and suggestions are separate. Only the default-duration pattern is a suggestion. It is optional and changes nothing.
- Skip is never completion. Snooze is a reschedule. Dismissed, skipped, and still-open reminders are not counted as completed.
- Elapsed wall time is not called focus time.
- No unresolved outcome is inferred. Reminders without a recorded first-action time are counted as missing, not assumed.
- Every omission is explained: the coverage line reports entries outside the window, invalid or future-dated timestamps, and outliers left out of medians.
- No streak, guilt, productivity, or performance language. No focus, productivity, intent, or task-quality inference.
- Insufficient data shows an explicit state and the sample it needs. Nothing is shown from a sample below threshold.
- Reset and deletion clear insights, because insights come only from retained history.

Out of scope: any recommendation that changes settings, a reminder, or behavior; any use of reminder timestamps to infer focus; any claim that insights are validated against real users.

## 2. Data sources

Every category uses only fields that `HistoryEntry` already stores:

| Field | Used for | Notes |
| --- | --- | --- |
| `outcome` | outcome counts, completion filter | `completed`, `skipped`, `dismissed` only. Still-open reminders are not in history. |
| `createdAt` | clock time, coverage | Creation of the reminder. |
| `finishedAt` | window membership, local day, local hour | The moment the outcome was recorded. |
| `actualElapsedSeconds` | recorded clock time | Wall time from creation to finish. Not focus time. |
| `plannedDurationSeconds` | default-duration pattern | Planned length, rounded to whole minutes. |
| `timeToActionSeconds` | time to first action | Set by the first recorded action: Not now, starting the first step, Complete, Skip, or Dismiss. Missing for older records. |
| `snoozeCount` | not used by any category | Available for future work. Not shown. |
| `dueAt`, `hadFirstStep`, `title`, `accent` | not used | Titles are never read into insight copy. |

`ActivityLogEntry` is not used. Its timestamps are not an outcome record.

## 3. Categories

Each category states its source, minimum sample, calculation, suppression, and role. Thresholds are constants in `AdaptiveThresholds`.

| Category | Role | Source | Minimum sample | Calculation | Suppression message |
| --- | --- | --- | --- | --- | --- |
| Outcomes | Recorded fact | outcome | 5 reminders | Count of completed, skipped, and dismissed in the window | Not enough data yet · needs 5 reminders |
| Recorded clock time | Recorded fact | `actualElapsedSeconds`, outcome | 5 completed reminders ≤ 24 h | Median creation-to-Complete, rounded down to minutes. Labeled as clock time, not focus. | Not enough data yet · needs 5 completed reminders |
| Time to first response | Recorded fact | `timeToActionSeconds` | 5 reminders with a recorded value ≤ 24 h | Median seconds from alert to first recorded action. Not a start time. | Not enough data yet · needs 5 reminders with a recorded first action |
| When you completed reminders | Recorded fact | `finishedAt` (local hour), outcome | 10 completed reminders on at least 3 days | Local-hour band with ≥ 40% of completions and no tie. Bands: night 0–5, morning 6–11, afternoon 12–17, evening 18–23. | Not enough data yet, or No clear pattern |
| Default duration | **Suggestion** | `plannedDurationSeconds` | 10 reminders on at least 3 days | Most common planned duration (minutes) with ≥ 40% and no tie. Suppressed when it equals the current default. | Not enough data yet, No clear pattern, or Matches your default |

Rules applied to every category:

- **Missing data is counted, not assumed.** Entries without `timeToActionSeconds` are reported as missing and excluded from that median only.
- **Outliers.** Durations or response times over 24 hours are excluded from medians and reported as excluded. The coverage line states how many.
- **Ties and spreads.** A tie for the most common value, or no value reaching the share threshold, produces "No clear pattern". Contradictory patterns are never presented as a result.
- **Descriptive wording.** Time-of-day copy describes when reminders were completed, not when work happened.

## 4. Window, retention, time zone

- Windows: 7, 30, or 90 days. The default is 30 days. The window is measured back from `now`.
- Retention: the effective window is the shorter of the selected window and the retention setting (`keepForever`, 30, 90, or 365 days). When retention shortens the window, the coverage line says so.
- Future-dated entries (finished after `now`) and entries whose `finishedAt` is before `createdAt` are excluded and counted. The coverage line reports them.
- Calendar: day counts and hour bands use the supplied calendar (the app passes `Calendar.current`). Tests cover a half-hour time zone (Asia/Kolkata), midnight boundaries, and the US spring-forward date.

## 5. Provisional thresholds

| Constant | Value | Status |
| --- | --- | --- |
| `minimumOutcomeSample` | 5 | Provisional |
| `minimumClockTimeSample` | 5 | Provisional |
| `minimumResponseSample` | 5 | Provisional |
| `minimumTimeOfDaySample` / `Days` | 10 / 3 | Provisional |
| `timeOfDayShare` | 40% | Provisional |
| `minimumPlannedSample` / `Days` | 10 / 3 | Provisional |
| `plannedDurationShare` | 40% | Provisional |
| `longDurationSeconds` | 86,400 (24 h) | Provisional |

These values have not been validated against real use. Changing them requires updating the tests that assert them.

## 6. Explanations and surfaces

- Each shown result carries an explanation in the panel itself, not only in a tooltip. The explanation names the sample, the window, and the rule.
- The panel shows **Recorded facts** and **Suggestions** as separate groups, with a short heading for each.
- Suppressed categories show the headline and the required sample, not a blank.
- The coverage line appears above both groups.
- VoiceOver: each row is one element with a label that includes the kind (recorded fact or suggestion), the title, the value, and the explanation. Suppressed rows are labeled with the reason.
- Layout: the section is a collapsed disclosure named "Adaptive insights" in the History Insights area, on the Task History tab only. Its content is capped at 280 pt with scrolling.
- The window picker is a segmented control with text labels. No hover-only affordances.

## 7. Implementation

| File | Change |
| --- | --- |
| `Sources/SpacedOutCore/AdaptiveInsights.swift` | New. Pure calculation layer: windows, categories, thresholds, suppressions, coverage, and the `AdaptiveInsights.report` function. |
| `Sources/SpacedOutCore/TimerEngine.swift` | Adds `adaptiveInsights(window:calendar:)`, a read-only wrapper that passes `history`, `clock.now`, retention, and the default duration to the report function. Nothing else changed. |
| `Sources/SpacedOutApp/Views/AdaptiveInsightsView.swift` | New. Segmented window picker, coverage line, Recorded facts and Suggestions groups, capped scrolling, VoiceOver labels. |
| `Sources/SpacedOutApp/Views/HistoryView.swift` | Adds the collapsed "Adaptive insights" disclosure after "What these numbers mean" on the Task History tab, and two state properties. |
| `Tests/SpacedOutCoreTests/Phase7AdaptiveInsightsTests.swift` | New. 34 synthetic deterministic tests (section 8). |
| `docs/PHASE7_ADAPTIVE_INSIGHTS.md` | This document. |
| `docs/BACKLOG.md`, `docs/SPACEDOUT_1.0_EXECUTION_PLAN.md`, `docs/PHASE2_MANUAL_QA.md` | Phase 7 status, backlog entries, and pending QA entries. |

No persistence schema change. No change to `Models.swift`, `Persistence.swift`, reminder behavior, notifications, or Apple sync.

## 8. Tests

`Phase7AdaptiveInsightsTests.swift`, 34 methods. All datasets are fixed and synthetic. The reference instant is 2027-01-15T08:00:00Z. Both insight output and suppression reasons are asserted.

- **Empty and insufficient:** empty history; four reminders below every threshold.
- **Samples and mix:** mixed outcomes counted separately; clock-time median with a long outlier excluded and disclosed; even-count median.
- **Partial fields:** response timing suppressed when recorded values are partial; medians use only recorded values; response outlier excluded and counted.
- **Time of day:** threshold for completions and days; dominant band shown; even spread suppressed; calendar time zone respected (Asia/Kolkata vs UTC).
- **Calendar boundaries:** local midnight day counting; US spring-forward date.
- **Default duration:** suggestion shown for a clear pattern; suppressed when it matches the default; 10-reminder and 3-day thresholds.
- **Contradictions:** tied durations and evenly spread durations produce no suggestion; mixed outcomes stay descriptive.
- **Timestamps and window:** future-dated and impossible timestamps excluded and counted; 7-day window.
- **Retention:** retention shortens the window and says so; keep-forever uses the requested window.
- **Engine integration:** reads retention and default from settings; read-only (history unchanged); reset returns to the empty state; deletion changes the sample; changing retention recomputes the window.
- **Determinism, roles, and copy:** identical inputs give identical reports; only the default-duration pattern is a suggestion; copy never contains titles; copy avoids focus claims and performance or guilt words; every suppression has a headline and message.

**Not run.** No Swift toolchain is available in this environment. These tests have not been compiled or executed.

## 9. Checks executed

- Static only: delimiter balance on the five changed Swift files (heuristic); a grep for leftover shadowed names; `git diff --check`.
- Signature audit against source: `HistoryEntry.init` labels and order, `PersistedState.init`, `TimerEngine.init(clock:store:syncProvider:)`, `AppSettings()`, `DataRetentionPeriod.dayCount`, `HistoryOutcome`, `updateSettings`, `deleteHistoryEntry(id:)`, `resetAllData()`, `MutableTestClock`, and `removeRecoveryBackups` on the persisting protocol and in-memory store.
- Not run: `swift build`, `swift test`, SwiftFormat, SwiftLint, macOS CI, manual QA.

## 10. Known limitations and risks

- Compilation and test execution are unverified. A compile error in the new code is possible and would block the phase.
- Thresholds are provisional. They have no evidence from real use.
- Time to first response counts **Not now** as a response (Phase 8 wording; the category was renamed from "Time to first action").  Verified in source: Not now sends `.snooze(seconds: 300)`, and `snoozeReminder` sets `firstActionAt` when the reminder is due or Starting. The stored value therefore measures how quickly the user first responded, including snoozing. It is not a start time. The explanation says so. Whether to split or rename this field is open (P7-4).
- Reminders completed after the relevant window are excluded; reminders still open are never counted.
- The default-duration suggestion depends only on planned length. It does not consider whether a planned length was effective.
- Phase 5 open items still affect the data. The latent Dismiss archive path (P5-8) is the only source of new dismissed outcomes, and no current control calls it. Older entries may hold dismissed outcomes. This is disclosed in the outcome explanation.

## 11. Open decisions (proposals only)

- Approval of the thresholds in section 5.
- Whether the time-of-day band boundaries should be configurable.
- Whether the default-duration suggestion should exist at all, given that it is the only suggestion category.
- Whether the Insights section should appear on the Activity Log tab (currently Task History only).

## 12. Evidence labels

| Item | Label |
| --- | --- |
| Calculation layer, engine wrapper, UI, and tests | implemented |
| Calculation layer, engine wrapper, UI, and tests | source-reviewed |
| Delimiter balance, stale-name grep, `git diff --check`, and signature audit against source | static checks passed (heuristic and source audit only) |
| Swift build and 34 tests | **unverified**: not compiled or run |
| macOS CI on the candidate SHA | **open** |
| Manual QA of the disclosure, VoiceOver, and layout | **open**; entries in `PHASE2_MANUAL_QA.md` |
| Usefulness of any insight | **open**; synthetic data only, no real-world claim |

Phase 7 is **implemented / source-reviewed / unverified**. It is not complete.
