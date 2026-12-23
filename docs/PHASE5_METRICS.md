# Phase 5 — Metric definitions

Status: **implemented in source; definitions are a proposal until approved.** Not compiled or run. Evidence: source-reviewed, static checks passed.

Principles: every metric is computed from recorded history. Nothing is inferred. Recorded time is never called focus time. Missing data is shown as a dash or a reason, never as a zero that looks observed.

## 1. Inputs

| Name | Definition |
| --- | --- |
| `H` | Retained history entries. Retention can remove older entries; the minimum window (30 days) keeps every "today" value complete. |
| `day` | Local calendar day of the reference time (`Calendar.current`), matched on `finishedAt`. |
| `actualElapsedSeconds` | `max(0, round(finishedAt − createdAt))`, stored when the entry is archived. This is **wall-clock time**. |
| `snoozeCount` | Number of "Not now" actions on the reminder before it closed. |

## 2. Outcome treatment

| Outcome | How it is recorded | Counted as completed | In Recorded minutes | In completion rate | Shown as |
| --- | --- | --- | --- | --- | --- |
| Completed | You chose Complete | Yes | Yes | Yes | Tiles |
| Skipped | You chose Skip | **No** | No | No | Count in `DailyFocusStats.skippedCount`; explained in Insights |
| Dismissed | Archived as `.dismissed` by a latent resolution path that no current control calls; entries from earlier builds may exist | No | No | No | Count only; explained in Insights |
| Not now | Moves the reminder 5 minutes later | Not an outcome | No | No | Explained only |
| Still open | Due or in progress with no outcome chosen | Not an outcome | No | No | Not recorded in history, so no count is shown |

A skip is never completion. A "Not now" is a reschedule, not a dismissal. An unresolved reminder is never inferred to be done or skipped.

## 3. Metrics

| Metric (title in Insights) | Formula | Missing data | Sample threshold | Not claimed |
| --- | --- | --- | --- | --- |
| **Completed today** | `count(H where outcome = completed and day(finishedAt) = day)` | A count of 0 is the observed count of retained history. | None | Not a measure of effort |
| **Recorded minutes** | `floor( Σ actualElapsedSeconds over completed today / 60 )`. Whole seconds are summed before dividing, so each reminder is not rounded up. | Shows **—** when no completions exist | None; any completion is shown | **Not focus time.** Includes waiting for the due time. |
| **Completed without Not now** | `100 × count(completed today with snoozeCount = 0) / completed today`, as a whole percentage | Shows **—** when there are no completions | Shown only with **at least 3** completed reminders. Below that: "Not enough data". | Not a score or a quality rating |

Insights also shows a visible caption above the tiles: "Recorded minutes is clock time from creation to Complete. It is not focus time. SpacedOut does not record focus time." The caption is in the view, not a tooltip.

Rounding: Recorded minutes rounds down, so 30 seconds across two reminders shows **0m**. That is a documented rounding rule, not a claim that no time was spent.

## 4. Focus time

SpacedOut does not record focus time, so no focus metric exists. No view, tile, or caption may show a focus value. A test checks that no tile title contains "focus".

## 5. S1 resolution

- **Finding (S1):** "Elapsed Minutes" was labelled as if it measured focus. A reminder that waited an hour showed 60 minutes.
- **Resolution in source:** the metric is renamed in every surface as recorded clock time, and the focus limit is stated in the definition and in Insights. The original expected-failure test (`test_S1_elapsedMinutesExcludeScheduledWaitingTime`) is restored verbatim with its wrapper, because a passing assertion cannot sit inside `XCTExpectFailure`. The definitional test `test_S1_recordedMinutesAreClockTimeAndFocusIsNotRecorded` in `TimerEngineTests.swift` is unwrapped. It asserts 1 completion, 60 recorded minutes, and 0 skipped. The wrapped test is removed only after the definitional test passes on macOS CI.
- **Status:** definition in source; wrapper removal pending macOS CI. Not compiled or run. The definition still needs approval.

## 6. Alternatives considered and not implemented

The Phase 3 plan listed these as replacement metrics. They are not implemented:

- **Planned minutes.** Possible from `plannedDurationSeconds`. Not added because it duplicates planning, not behavior.
- **Started-within-10-minutes rate.** Needs a start-time definition. `timeToActionSeconds` measures the first action after the alert was submitted, not a start. It is not a substitute.
- **Median time-to-start.** Same gap as above.

These would need approval and a clear start definition first.

## 7. Settings that affect metrics

- **Retention** removes history older than the window. "Completed today" and "Recorded minutes" are unaffected for today. A long-term trend would be affected, and none is shown.
- **Reset Everything** clears history. The metrics then show zero or dashes.

## 8. Tests

`Tests/SpacedOutCoreTests/Phase5PrivacyTests.swift` (source-level, not run):

- `test_recordedMinutesSumWholeSecondsInsteadOfRoundingEachEntryUp`: 10 s + 20 s shows 0 minutes, not 2.
- `test_skippedAndDismissedEntriesNeverCountAsCompletedTime`: 600 s completed, 3600 s skipped, 3600 s dismissed → 1 completion, 10 minutes, 1 skipped, 1 dismissed.
- `test_entriesFromOtherDaysAreExcludedFromToday`.
- `test_emptyDayShowsDashNotInventedMinutes`.
- `test_outcomeDefinitionsCoverEveryOutcomeTreatment`.
- `test_recordedTimeCaptionSaysItIsNotFocusTime`.
- `test_insightsTileTitlesNeverImplyFocusTime`.
- `test_S1_recordedMinutesAreClockTimeAndFocusIsNotRecorded` (in `TimerEngineTests.swift`).

Existing Phase 4 tests cover the rate threshold (`test_noSnoozeRateIsWithheldBelowSampleThreshold`, `test_noSnoozeRateShownAtSampleThreshold`) and the "not focus time" definition wording. One Phase 4 assertion changed in Phase 5: the "Dismissed (older entries)" definition is now "Dismissed", because the source shows the alert Dismiss action creates this outcome.

## 9. Open decisions

1. Approve the three metric definitions and the 3-completion threshold. Both are provisional.
2. Decide whether to add any replacement metric from section 6, and define its start time first.
3. Decide whether Recorded minutes should show "under 1m" for sub-minute totals instead of "0m".
