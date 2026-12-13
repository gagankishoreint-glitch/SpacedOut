# SpacedOut 1.0.3 test checklist

## Build and install

From the repository root on macOS 14 or later:

```bash
make test
make dmg
open dist/SpacedOut.dmg
```

The disk image uses the production bundle identifier, `com.spacedout.app`, and the same local state file as earlier versions:

```text
~/Library/Application Support/SpacedOut/state.json
```

Installing over an earlier version shares reminders, settings, Activity Log, and enabled Apple sync destinations. Back up the state file before testing. Do not enable Apple sync unless you intend to use the selected Reminders and Calendar lists.

## Reminder flow

- Confirm quick capture still works with `⌥ Space → tea 4m → Return` without extra questions.
- Open Edit on a reminder and confirm **First step (shown when due)** is visible without expanding a section. Add a short action and save.
- Expand **Private reason (not shared)**, add a reason, and save. Confirm the reason appears in the full-screen alert only, never in banners or Apple Reminders/Calendar.
- Leave the first step empty on one reminder. At its due time, confirm **Complete** is primary and snooze remains available.
- Set a first step on another reminder. When due, confirm **Start 2 min** is primary, **Already done** completes explicitly, and snooze choices are visually quieter.
- Start the two-minute countdown. Confirm the full-screen alert becomes calm, displays the remaining time, and then advances to the next due alert. Elapsed time must never complete the reminder.
- Start the countdown, quit and reopen before it ends. Confirm the remaining time is based on the original start time. Reopen after it ends and confirm the reminder is **In progress**, with no false completion or repeat alert.
- Make two reminders due together. Start one and confirm the other waits until the two-minute countdown finishes or is snoozed/completed.
- Choose **Later** during a countdown. Confirm the countdown ends, the reminder returns to a future due time, and its snooze count increments.
- Snooze a reminder twice. Confirm the widget and next alert quietly show **Snoozed 2×**, and the row action changes to **Adjust plan**.
- Confirm overdue reminders appear under **Still open** with a calm neutral treatment and remain actionable after dismissing a banner.
- Confirm the Activity Log records **Start chosen** once and only explicit completion actions mark reminders complete.
- With Apple sync enabled, confirm the first step, private reason, and start state are not written into Apple Reminders or Calendar fields.
- Verify Banner Only and Presentation Safe Mode continue to leave due reminders actionable in the widget.

## Release notes

The first step is optional on every reminder. It is shown in the due alert when present; without one, the alert keeps **Complete** as its primary action. The private reason remains local and appears only in the full-screen alert. Existing state files decode these fields as empty, and the two-minute state is recovered from its saved start time.

Create the stable release after the build and checklist are complete:

```bash
git tag -a v1.0.3 -m "SpacedOut 1.0.3"
git push origin v1.0.3
gh release create v1.0.3 \
  dist/SpacedOut.dmg \
  --repo gagankishoreint-glitch/SpacedOut \
  --title "SpacedOut 1.0.3" \
  --notes-file docs/RELEASE_NOTES_1.0.3.md
```
