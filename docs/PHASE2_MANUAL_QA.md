# Phase 2 Manual QA — Honest outcomes and alert controls

Run on macOS with a disposable test profile and a second display if available. Do not use real synced tasks for destructive checks.

## Outcomes, migration, and recovery
- Open a disposable schema-v3 state fixture; confirm reminders/history survive the v4 upgrade and optional new timing fields remain absent for legacy records.
- Complete, skip, snooze, and start reminders after notification submission; inspect persisted history and verify `dueAt`, `timeToActionSeconds` (first action minus the first native notification request submission), and `hadFirstStep` match the actual sequence. `alertShownAt` is a submission-time proxy, not confirmation macOS displayed the banner. These are stored event facts only; this phase does not add derived statistics.
- Complete a reminder through Scheduled → Due → Starting → In progress → Completed; verify Completed history and completion statistics.
- Skip from Due and Starting; verify the reminder leaves the active queue, is labeled Skipped in history, and is not counted as completed.
- Snooze Due, wait for it to become Due again, then Skip; verify queue behavior and snooze history.
- Dismiss/move an alert without choosing an action; verify no completion or skip is recorded.
- Pause during Starting, restart the app, resume, and verify the remaining quiet-start time and state recover.
- Restart while an alert is visible and verify no duplicate or false outcome.
- Trigger two reminders together; resolve the first and confirm the next appears predictably.
- For a disposable Apple Reminders/Calendar task, Skip and run reconciliation repeatedly; verify it is neither marked completed nor deleted.

## Non-blocking presentation and input
- With each legacy notification style selected, confirm due alerts use native notification banners and the floating widget/popover, never ordinary full-screen panels. Confirm unrelated apps remain usable and are not activated or obscured by alert windows.
- Verify action surfaces in Safe Mode on/off and in Menu-bar-only mode for Due, Starting, and multiple triggered reminders. When the widget is not auto-opened, open the menu-bar popover or widget manually and confirm every required action is still available.
- Restart while a reminder remains triggered. Confirm it is submitted again in the new app session; notification requests are deduplicated only within a process, not guaranteed exactly-once across restarts. Deny/revoke notification permission and confirm the widget queue remains actionable and submission errors are surfaced; request failures are not automatically retried in the same process.
- Trigger several reminders together. Verify banners arrive in due order, all remaining reminders stay visible/actionable in the widget queue, and resolving one advances the queue without duplicates or lost reminders.
- Start a quiet-start countdown from a banner. Verify the widget/popover shows the countdown and Pause, Resume, Skip, and Complete controls without a blocking panel.
- Change Spaces and disconnect/reconnect an external display during a reminder; verify notifications and the widget remain available.
- With two or more displays, trigger one reminder. Each connected display should show its own alert card, none omitted, and each card should sit inside its display's visible area (BACKLOG MD-1; source fix, unverified). Also check that the alert keyboard path works while the app is not frontmost (BACKLOG MD-2; open).
- Use the explicit alert-preview action only to test the keyboard guard: Return/Enter within one second must not activate, after one second it activates once, repeated keys do not duplicate the action, and Space never activates.
- While preview guard is active, verify mouse controls remain usable and check VoiceOver labels. Confirm ordinary reminders do not install an app-local keyboard monitor or steal focus.

## Phase 3–4 design and copy (pending QA; not executed)
- Confirm the timer row, widget, and alert show the same state wording: Running, Starting · quiet countdown, In progress, Paused · Starting, Due.
- Confirm “Not now” and “Complete” appear in the widget, row, full-screen preview, and notification action buttons, and that “Not now” keeps the reminder open.
- With VoiceOver, check the header icon buttons, capture field, calendar and submit buttons, dial, preset chips, and Apple sync indicators are announced with meaningful labels.
- Check Light, Dark, Increase Contrast, and Reduce Transparency for the state labels and Starting/Paused text at the widget’s compact and regular sizes.
- Check Reduce Motion with the dial toggle; no information may be lost when motion is off.
- Record macOS version, display setup, and the exact app build SHA for each result. Items remain **pending**, not passed, until executed.

## Phase 4 interface (pending QA; not executed)
- Alert intensity: with Gentle, a due reminder posts a banner and sound and does not open the widget. With Prominent, the widget opens as before. Confirm the migrated setting from an older settings file matches the old behavior.
- Quiet-start Disabled: the widget, the preview alert, and the notification show no Start 2 min action. The first step still appears as text. Re-enabling restores the action.
- Today: the first item appears under Next and the rest under Upcoming, in the same order as before. Check at widget and popover sizes and in Light and Dark.
- Capture: enter `2026-02-30` and confirm the coral message appears, Return does nothing, and the text remains. Enter a time past 9 AM and confirm the notice and the VoiceOver announcement.
- Timer: with VoiceOver, check the value on each state (Running, Starting, In progress, Paused, Due). Adjust with +1m and confirm Undo appears for about ten seconds, restores the previous time, and disappears after the window or after pausing.
- Adjustment pills: confirm the -1m, +1m, +5m buttons are visible without hovering, and reachable by keyboard.
- Insights: confirm the tile titles, the rate shows "Not enough data" below three completed reminders, and the definitions disclosure is readable with VoiceOver.
- Footer: confirm the widget footer reads "completed today" and "recorded", not "elapsed".
- Settings: confirm Alert Intensity and Quiet Start pickers change behavior and that the watchdog and integration toggles keep their current values.
- Record macOS version, display setup, and exact app build SHA for each result. Items remain **pending**.

## Phase 4 completion pass (pending QA; not executed)
- Gentle with notifications turned off in System Settings: a due reminder opens the widget. Settings → Alerts shows the notifications-off message.
- Gentle with notifications on: a due reminder shows a banner and sound, and the widget stays closed. Tapping the banner opens the widget. Use Start 2 min, Complete, and Not now from the banner and confirm each acts on that reminder.
- Quiet Start Disabled: a banner delivered before the change shows no Start action (or does nothing harmful) and tapping it opens the widget.
- Capture: type "Send report today to Sam". Confirm it is not blocked, the notice appears, and it creates a default timer. Type "1441" and confirm the minutes notice.
- Settings → Alerts: confirm the Countdown before due time toggle matches the previous Pre-alert behavior, including the lead-time stepper.
- Insights: confirm tile values and titles are not clipped at the window's smallest width, and that Run Again and the remove control are visible on every history row.
- Widget rows: confirm the -1m, +1m, +5m, and Undo controls are visible without hovering, and that the row height looks acceptable.
- VoiceOver: confirm the history remove control and the row cancel-and-remove control are announced with their labels; confirm the pause control announces its state value.
- Keyboard: confirm Tab order through a row (pause, complete, adjustments, Undo, edit, delete) and through Settings → Alerts.
- Record macOS version, display setup, and exact app build SHA for each result. Items remain **pending**.

## Phase 5 privacy and metrics (pending QA; not executed)

Do not treat any item as passed until it is run on macOS. Record macOS version, display setup, and the app build SHA.

- Export: choose Export Reminders & History; confirm the title prompt appears with the correct count; choose Omit Titles; open the .ics file and confirm no reminder or history title appears.
- Export: choose Export Activity Log; choose Omit Titles; confirm the lines keep their timestamps and outcomes and show `[title omitted]`.
- ICS in Calendar: confirm a skipped entry shows as `[Skipped]`, not `[Dismissed]`.
- Retention: set 30 days; confirm the picker explanation is readable; confirm no open reminder disappears.
- Reset Everything: confirm the dialog text; confirm Apple Reminders and Calendar items remain until removed by the user.
- Insights: confirm the not-focus caption is visible without opening the disclosure; confirm "—" appears on a day with no completions; confirm the rate shows "Not enough data" with 1 or 2 completions.
- VoiceOver: confirm the retention picker and the caption are announced with their labels.
- Keyboard: confirm the retention picker can be reached and changed without a pointer.
- Light, dark, reduced transparency, and increased contrast: confirm the caption and disclosure are legible.

## Phase 7 adaptive insights (pending QA; not executed)

Do not treat any item as passed until it is run on macOS. Record macOS version, display setup, and the app build SHA.

- History, Task History tab: open "Adaptive insights" with the default 30-day window; confirm the coverage line matches the number of rows the Task History tab shows for that window.
- Switch the window to 7 and 90 days; confirm the coverage line changes and nothing is shown from fewer than the stated samples.
- With retention set to 30 days, select 90 days; confirm the line says the retention setting shortens the window.
- Confirm "Recorded facts" and "Suggestions" are separate headings, and every suggestion explains why it appears.
- Confirm the section scrolls inside its 280 pt cap and nothing is hover-only.
- Delete a history entry and use Reset Everything; confirm the insight counts update to match.
- VoiceOver: confirm each row is announced once with its kind, value, and explanation, and that suppressed rows state what is needed.
- Keyboard: confirm the disclosure, the window picker, and the rows can be reached and operated without a pointer.
- Light, dark, reduced transparency, increased contrast, and reduced motion: confirm legibility.
- Confirm the Not now semantics (P7-4) are understood before the response-time figure is used to judge anything.
- Phase 5 correction (P5-11): rename a reminder, export the activity log with Omit Titles, and confirm the old and new titles do not appear anywhere in the file.

## Phase 8 integration (pending QA; not executed)

Do not treat any item as passed until it is run on macOS. Record macOS version, display setup, and the app build SHA.

- Damaged file: replace `state.json` with invalid JSON; launch; confirm one `state.corrupt.<epoch>.json`. Relaunch three times; confirm no new backup. Create five more distinct damaged files; confirm only five backups remain.
- Reset Everything: confirm the owned backups are removed and an unrelated file in the same folder remains.
- Export: rename a reminder; export the activity log with Omit Titles; confirm neither title appears.
- Export: add a private reason and a first step; export ICS and the activity log with and without titles; confirm neither value appears.
- Delete a history entry: confirm the activity log still shows its events (documented limitation, P8-6), and that the Settings or History copy does not claim otherwise.
- Storage: run `stat -f %Lp ~/Library/Application\ Support/SpacedOut/state.json` and record the permissions (P8-7).
- Insights: confirm the response row reads "Time to first response" and mentions Not now.
- Notifications: confirm the system Dismiss leaves the reminder in the bell or widget (P5-8).
