# SpacedOut Design System and Surface Dispositions (Phase 3–4)

**Status:** Phase 3 design system established as a working specification; Phase 4 first implementation pass applied to existing surfaces. **Source-reviewed only.** No Swift compilation, unit-test run, macOS CI run, VoiceOver check, contrast measurement, or visual review has been performed.

**Protected inputs (unchanged):** `NEXT_CYCLE_BASELINE.md`, `PRODUCT_EXPERIENCE_SPEC.md`, `VISUAL_DIRECTIONS.md`. This document derives from them and does not edit them.

## 1. Working direction

**Provisional selection: Direction A — Native Clarity as the base, with Direction C's timer-forward hierarchy for timer and alert state.**

- Why A: it matches the shipped visual language (`SpacedTheme`, system typography, mint accent, native controls), keeps the interface familiar beside Calendar and Reminders, and does not depend on translucency for hierarchy.
- Why C's timer hierarchy: the state label and remaining time are the primary reading order in rows and alerts, which the timer-comprehension criterion requires.
- Not adopted: Direction B's translucency-led hierarchy. Glass is a user-tunable opacity setting, so no information may depend on it.
- **Review status:** `VISUAL_DIRECTIONS.md` requires user evaluation before a final direction is selected. This selection is a working decision for implementation and is reversible. It is not a user approval. Record the user's evaluation result before treating it as final.

## 2. Foundations as implemented

| Foundation | Where | Rule |
|---|---|---|
| Ink (text) | `SpacedTheme.inkPrimary/inkSecondary/inkMuted` | Semantic per scheme; primary carries titles and times |
| Accent | `SpacedTheme.accent(_:scheme:)` | Mint default; selected or active state only |
| Paused / caution | `SpacedTheme.urgencyAmber` | Paused and pre-alert; always paired with text |
| Overdue / urgent | `SpacedTheme.overdueCoral` | Used only for urgent or overdue values; always paired with text |
| Surfaces | `cardSurface`, `chipSurface`, `hairlineBorder` | Derived from `widgetOpacity`; solid cover above 0.78 opacity |
| Materials | `VisualEffectView(.popover)` | Hidden below 0.28 opacity; never required for legibility |
| Time figures | `.monospacedDigit()`, 15 pt rounded semibold for remaining time | Tabular digits so countdowns do not jitter |
| Type scale | 10–15 pt in widget and alert; system styles in Settings and Insights | Dynamic Type not yet verified in the custom widget |
| Radius | 18 pt widget, 11–12 pt fields and sections, 9–10 pt rows and chips | Continuous corners |
| Motion | Dial toggle spring (0.28 s, damping 0.85) | Disabled under Reduce Motion; no ambient animation |

## 3. State vocabulary

Implemented in `Sources/SpacedOutCore/ReminderPresentation.swift` as a pure presentation mapping. It never changes timer semantics or persisted data.

| State | Label shown | Symbol | Meaning | Source condition |
|---|---|---|---|---|
| Running | Running · ends HH:mm | `timer` | Counting toward target; no quiet start | `active`, no quiet-start chosen |
| Starting | Starting · quiet countdown | `play.circle` | Quiet-start window open (120 s) | `active`, `helpStartChosenAt` set, inside window |
| In progress | In progress | `play.circle.fill` | Quiet-start window ended; still open | `active`, quiet start ended |
| Paused | Paused · Starting / Paused · In progress / Paused | `pause.circle.fill` | Paused; qualifies quiet-start context | `paused` |
| Due | Due | `bell.fill` | Reached target; awaiting a response | `triggered` |
| Closed | Closed | `checkmark.circle` | Not in active queue | `completed` or `dismissed` |

The “Still open” heading in the widget groups due items. It denotes unresolved status and is not an outcome.

Scheduled reminders and running timers currently share the `Running` label. Distinguishing them needs a model field or product decision (see U1).

## 4. Action vocabulary

One name per action across widget, row, full-screen alert, and notification actions:

| Action | Label | Semantics | Notes |
|---|---|---|---|
| Start quiet countdown | Start 2 min | Enters Starting; never completes | Not available while another quiet start is queued |
| Pause / Resume | Pause / Resume (quiet start) | Freezes or continues remaining start time | Pause and Resume are not outcomes |
| Not now | Not now | Reschedules 5 minutes; stays open | Formerly “Later” in row, widget, alert, and notification |
| Skip | Skip | Records Skipped; never Completed | Removes from active queue |
| Complete | Complete | Explicit completion only | Formerly “Already done” in alert and notification |

Copy rules: “Done” must not be used for Skip or dismissal. Dismissing a presentation leaves the item open. Elapsed time is not described as focus time.

## 5. Component inventory

| Component | File | Notes |
|---|---|---|
| Floating widget / popover | `Views/FloatingWidgetView.swift` | Capture, presets, dial, Still-open list, footer, header controls |
| Timer row | `Views/ReminderRowView.swift` | Progress ring, state label, adjust, edit, and outcome actions |
| Full-screen alert (preview) | `Views/FullScreenAlertView.swift` | Keyboard-guarded panel shown only by the explicit preview action; ordinary due reminders use native banners and the widget |
| History and Insights | `Views/HistoryView.swift` | Stat tiles, task history, Activity Log |
| Settings | `Views/SettingsView.swift` | General, Appearance, Alerts & Sound, Sync & System |
| Dial | `Views/TactileDialView.swift` | Optional secondary capture affordance |
| Notification categories | `Services/NotificationService.swift` | Action identifiers unchanged; titles aligned |

## 6. Surface dispositions (Phase 4 pass)

Status key: **Implemented** = source change in this pass, not compiled; **Open** = not done, with reason; **Decision** = needs a product decision before code.

### 01 — Today (widget and menu-bar popover)
- **Implemented (U2):** the queue is split into a **Next** section (first item) and an **Upcoming** section (the rest). `TodayLayout` only groups the engine's existing order; it does not reorder, filter, or change timer state.
- **Implemented (U6):** the quick-adjust pills (-1m, +1m, +5m) were shown only on hover. They now show for every active or paused row, so no adjustment depends on hover.
- **Implemented (U3):** the footer reads “N completed today · Xm recorded” (was “done today · elapsed”). The S1 note applies: “recorded” is not focus time.
- **Open:** calm empty-state copy and the “Still open” section semantics (see §8).

### 02 — Capture
- **Implemented (U4):** `CaptureFeedback` maps the parser result to one of three levels. An invalid calendar date (failed round-trip such as 2026-02-30, or more than 365 days out) shows a coral message and blocks submission; the typed text is kept so it can be corrected. The past-9 AM fallback shows a notice and does not block.
- **Implemented (U4):** on submit, a blocking message or a fallback notice is posted as a VoiceOver announcement. Nothing is created on a blocked submit.
- **Open:** other silent parser fallbacks are not audited beyond the paths above. Announcement delivery is unverified on macOS.

### 03 — Timer
- **Implemented (U5):** each row exposes a VoiceOver value that combines state and time, for example “Starting · quiet countdown, 1 minute 40 seconds remaining” or “Due, 2 minutes overdue”. Remaining time rounds up and overdue time rounds down, matching the visible countdown.
- **Implemented (U5):** the pause/resume control is labelled “Pause timer” or “Resume timer” (it previously said “quiet-start countdown” for every timer).
- **Implemented (U5):** a single **Undo ±N** control appears for ten seconds after an adjustment. Undo restores the exact pre-adjustment state. It is rejected once the window closes, after any other change to that reminder, and for any other reminder. It does not apply to snooze, complete, skip, or edits. The undo is written to the activity log.
- **Open:** the ten-second window is a proposal.

### 04 — Alerts
- **Implemented (U1):** alert intensity decides only whether the floating widget opens when a reminder is due. Banners and sound are unchanged. Gentle does not open the widget; Prominent (current behavior) does.
- **Implemented (U1):** quiet-start mode Disabled removes the Start 2 min action from the widget, the full-screen preview, the primary action, and the notification category. The first step stays as text.
- **Implemented (completion pass):** if a banner cannot be delivered (unsupported bundle, denied authorization, or a submission failure), the widget opens as the fallback, whatever the intensity. Menu-bar-only and Safe Mode still suppress it.
- **Unchanged:** the full-screen panel remains non-blocking and is reachable only through the explicit preview.

### 05 — Insights (History & Activity window)
- **Implemented (U3):** tiles are titled “Completed today”, “Recorded minutes”, and “Completed without Not now”. The rate is withheld with “Not enough data” below three completed reminders and shows “—” on an empty day.
- **Implemented (U3):** a visible “What these numbers mean” disclosure defines each metric and each outcome. It says that recorded minutes include waiting time and are not focus time. It says that Skipped is never Completed and that Not now is not an outcome. It says that current alert actions do not create the “Dismissed” outcome; older entries may still show it.
- **Open:** the S1 expected-failure test is kept unchanged, as Phase 1 requires. The Phase 5 definitional test is added alongside it; the wrapper is removed only after macOS CI passes on that test. The Phase 5 metric replacement (planned minutes, started-within-10-min rate, median time-to-start) is not implemented. The three-sample threshold is provisional.

### 06 — Settings
- **Implemented (U1):** two new sections, **Alert Intensity** and **Quiet Start**, each with a picker and a description of the current behavior. Full attention and Focused are not offered in this build.
- **Implemented (completion pass):** the three-value style picker is replaced by a **Countdown before due time** toggle in a **Pre-alert** section. The toggle writes only the countdown meaning of `notificationStyle`. Legacy values are kept until the user changes the toggle.
- **Unchanged (U6):** watchdog and integration defaults. No defaults were changed (see §8).

## 7. Accessibility status

| Requirement | Status |
|---|---|
| Icon-only controls have VoiceOver labels | Source-reviewed: header controls, capture calendar/submit, dial, presets, sync indicators, timer pause/resume |
| Timer state and time as one VoiceOver value | Source-reviewed (U5); tests cover the spoken text, not VoiceOver output |
| Capture feedback is announced | Source-reviewed (U4); announcement delivery **unverified** |
| Adjustments and Undo reachable without hover | Source-reviewed (U6): pills always shown for active and paused rows; Undo is a normal button |
| Today section headings | Source-reviewed: Next and Upcoming are header traits |
| Status is not conveyed by color alone | Source-reviewed: every state has a text label and symbol |
| Reduce Motion honored | Existing dial spring is gated; no new motion added |
| Reduce Transparency and contrast | **Unverified** on macOS |
| Dynamic Type in custom widget | **Unverified**; custom 10–15 pt sizes do not scale |
| VoiceOver reading order and announcements | **Unverified** |
| Keyboard order for Undo and the new Settings pickers | Source-reviewed only; **unverified** |
| Multi-display and Spaces | **Unverified.** Source fix: one alert card per display (`AlertPlacementPolicy`, `AlertPlacementTests`; not run). Keyboard focus on the alert is open (BACKLOG MD-2). |

## 8. Open product decisions (proposals; no defaults changed)

Carried from `PRODUCT_EXPERIENCE_SPEC.md`. Phase 4 changes no defaults.

| Item | Current code | Concern | Proposal / status |
|---|---|---|---|
| Alert intensity default | `prominent` for new installs and migrated users (preserves current widget-open behavior) | Spec proposes Gentle | **Decision** before changing; proposal stays Gentle |
| Quiet-start default | `nonblocking` | Spec proposes Nonblocking | Matches proposal; no change |
| Quiet-start duration | Fixed 120 s | Spec: configurable | **Open**; configurable setting not added |
| Quiet-start Focused mode | Not available in this build; applies as Nonblocking | Would block other apps | **Decision**; not offered in the picker |
| Undo window | 10 s | Not in spec | **Proposal**; confirm in manual QA |
| Watchdog default | `accountabilityWatchdogEnabled = true` | Spec journey 15: off unless explicitly enabled | **Decision**; not changed silently |
| Apple Reminders default | `appleRemindersSyncEnabled = true` | Spec: contextual opt-in | **Decision**; not changed silently |
| Apple Calendar default | `appleCalendarSyncEnabled = true` | Spec: contextual opt-in | **Decision**; not changed silently |
| Notification style vs. intensity | Resolved: `notificationStyle` means only the pre-alert countdown (`preAlertCountdownEnabled`) | Overlap removed without rewriting legacy values | **Closed** in the Phase 4 completion pass |
| “Still open” semantics | Triggered items wait under “Still open” until the user acts | Spec asks for an explicit definition | **Open** |
| Skipped and history retention | Not changed | Spec: proposal only | **Open** |
| Minimum sample for rate | 3 completed | Not in spec | **Proposal**; confirm in Phase 5 |

## 9. Verification record

- **Swift toolchain unavailable:** `swift` is not installed here (`swift: command not found`). No Swift build or test was run. Nothing in this document is compiled or CI-verified.
- Structural checks run: `git diff --check` (clean) and a bracket/string balance pass over each touched Swift file (all balanced). These do not establish compilation.
- New Core tests (not executed): 10 in `AlertPreferenceMigrationTests.swift`, 9 in `TimerAdjustmentUndoTests.swift`, 15 in `Phase4PresentationTests.swift`.
- Manual QA entries for every Phase 4 change are in `PHASE2_MANUAL_QA.md`, marked **pending**.
- Evidence labels: **implemented** and **source-reviewed** only.

## 10. Phase 4 U1–U7 dispositions

| ID | Disposition | Evidence (not run) |
|---|---|---|
| U1 Alert intensity and quiet-start split | **Implemented** (defaults not changed; Gentle still a proposal) | Core types, lenient migration, Settings pickers, widget gating; 10 migration/behavior tests |
| U2 Today Next and Upcoming | **Implemented** | `TodayLayout`; 2 order tests; visual review open |
| U3 Insights terminology and definitions | **Implemented**; Phase 5 metric replacement **open** | `InsightsMetrics`; 5 definition tests; S1 wrapper kept |
| U4 Capture correction and announcements | **Implemented**; other fallbacks unaudited | `CaptureFeedback`; 5 tests |
| U5 Timer accessibility value and undo | **Implemented** | `TimerAdjustmentUndoTests` (9); 3 accessible-value tests |
| U6 Interaction and visual audit | **Source-reviewed complete** for the audit scope; hover-only controls removed; defaults left as decisions | Section 11; no visual or runtime check |
| U7 Terminology, VoiceOver, keyboard | **Source-reviewed complete** for labels, terminology, and Settings states; runtime keyboard and VoiceOver traversal **open** | Section 11; static scan only |

## 11. Phase 4 completion pass (U6 and U7)

Source-reviewed only. Nothing here was compiled, run, seen on screen, or tested with VoiceOver or the keyboard.

### 11.1 Integration review of U1–U5
| Finding | Disposition |
|---|---|
| Under Gentle, a banner that could not be posted (unsupported bundle, denied authorization, or submission failure) left a due reminder with no widget. The menu-bar bell still showed it. | **Fixed.** `AlertPresentationPolicy` opens the widget as the fallback. Tests: `Phase4IntegrationTests` (6 routing cases). |
| The denied-permission copy said overdue reminders remain in the widget, which is false under Gentle. Authorization was read only at launch, so a later denial was not shown. | **Fixed.** Copy now reads "Due reminders stay visible in the SpacedOut widget or menu bar". Authorization is refreshed from the system and at Alerts tab display; Settings shows a notifications-off state. |
| The U4 change blocked any title containing the words today or tomorrow (for example, "Send report today to Sam"). | **Fixed.** Only strict date shapes block. A day word gets a non-blocking notice, and the outcome is unchanged. Tests: `Phase4IntegrationTests`. |
| `notificationStyle` and `alertIntensity` both appeared to control alerting. | **Resolved.** `notificationStyle` now means only the pre-alert countdown, through `preAlertCountdownEnabled`. Legacy values are kept. Tests: 4 pre-alert cases. |
| Notification Start after Quiet Start is disabled. | **Verified by reading, no change.** `startHelpTimer` refuses, and `handleNotificationAction` then calls `showPrimaryReminderSurface`, so the user is not left without a surface. |
| Notification Dismiss. | **Residual, unchanged.** `handleNotificationAction` returns early without an outcome, so the reminder stays in the queue. The menu-bar bell and the widget (when opened) still show it. |
| Safe Mode with an undeliverable banner. | **Residual, by design.** Safe Mode still suppresses the widget. The menu-bar bell is the only surface. |
| Undo expiry. | **Residual.** The Undo control disappears when the row re-renders. The engine rejects an expired undo either way, so nothing unsafe happens if the control is tapped in the gap. |

### 11.2 Parser fallback audit
| Input path | Outcome (unchanged unless noted) | Feedback |
|---|---|---|
| Empty input | Default timer | None (dial default) |
| Bare number 1–1440 | Minutes | None |
| Bare number ≤ 0 or > 1440 | Default timer, raw title | **Notice:** "Minutes must be from 1 to 1440" (new) |
| Calendar date that resolves | Date | None |
| Calendar date more than 365 days out | Default timer | **Blocks** submission (U4) |
| Strict date shape that does not resolve (ISO, slash, month name + day, day + month name) | Default timer, raw title | **Blocks** submission (U4) |
| Bare “today” after 09:00 | Default timer | **Notice** (D1, unchanged) |
| Day word with a dangling fragment (for example, "tomorrow 9" or "tomorrow morning") | Default timer, raw title | **Notice** "No time was read from “tomorrow”" (new) |
| Day word inside a title (for example, "Send report today to Sam") | Default timer, raw title | **Notice** only (new; U4 had blocked it, now corrected) |
| Possessive (for example, "today's plan") | Default timer, raw title | None (not a date word) |
| Plain title | Default timer | None |

Feedback is shown in the Capture field and announced to VoiceOver on submit. Announcement delivery is unverified.

### 11.3 Icon-only controls and hover
- Static scan of every `Button` in `Sources/SpacedOutApp` for controls whose label is only an image: two gaps fixed (History “Remove from history”; row “Cancel and remove timer”). The rest have text, a `Label`, or an existing label. This scan does not prove VoiceOver output.
- Hover-only controls removed: the Today quick-adjust pills, History Run Again and Remove (both shown only on hover before), and the row pause icon (dimmed until hover). Chip and row hover highlights remain as visual feedback only, and their controls are always present.

### 11.4 Layout and truncation (review only)
- Row height: adjustment pills are always visible on active and paused rows, so each row gains about one control line. Undo sits beside the adjustments that create it. **Visual review needed** at widget and popover sizes.
- History rows: Run Again and Remove are always visible, which takes width from the title. **Visual review needed.**
- Insights tiles: values can shrink to 60% and titles wrap to two lines. **Visual review needed** for “Not enough data” and “Completed without Not now”.
- Settings: permission and sync states are shown in place (permission denied, sync error, persistence error).

### 11.5 Keyboard and focus order
- Source-reviewed only. Static count: four `keyboardShortcut` uses and two `onKeyPress`/default-action matches in `Sources/SpacedOutApp`.
- Focus order follows the view order. The Undo control sits after the adjustments in each row. Capture keeps the typed text after a blocked submit, so the user can correct it without re-entering.
- **Open:** runtime traversal with Full Keyboard Access, Settings focus order, and any focus state for the Next and Upcoming headings.

## 12. Phase 5 privacy and metric surfaces

Source-reviewed only. Not compiled or run.

- **Terminology.** "Recorded minutes" means clock time from creation to Complete. "Focus" does not appear in any Insights tile title. A caption above the tiles states that focus time is not recorded.
- **Outcomes.** Completed, Skipped, Not now, Still open, and Dismissed are defined in Insights. "Dismissed" is described as not completed and not skipped.
- **Empty values.** A dash replaces zero where there is no recorded time. The completion rate shows "Not enough data" below three completions.
- **Export.** Each export asks whether to include titles. The choice is explicit and is not remembered.
- **Settings.** Export & Storage shows the storage disclosure, the retention picker, and what Apple sync copies. The Reset Everything confirmation states what it removes and what it leaves in Apple apps.
- **Open.** Visual review of the caption and the retention picker. VoiceOver labels for the new picker and caption are source-reviewed only. The Phase 3 direction choice remains open.
