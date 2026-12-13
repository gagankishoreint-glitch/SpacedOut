# SpacedOut 1.0.2 Beta 3

This beta is prepared for local testing. It has not been published to GitHub.

## Changes in Beta 3

- Updated the default `make beta` output to `SpacedOut-1.0.2-beta.3.dmg` so it no longer overwrites or mislabels the existing Beta 2 candidate.
- Updated the beta testing guide and website to identify this local candidate accurately.

## Included

- Fixed the reminder-row **Edit** control wrapping onto two lines at narrow widget widths.
- Added the optional **Help me start** section to the existing reminder editor, with a first step and a local-only private reason.
- Added Help me start actions to the existing alert styles: **Start 2 min**, **Later**, and **Already done**.
- Persisted the start choice so a restart after two minutes does not re-alert or mark the reminder complete. The widget shows a quiet two-minute countdown, then **In progress**.
- Kept overdue reminders actionable in the widget and recorded **Start chosen** once in the Activity Log.
- Changed the active reminder's existing **Edit** label to **Adjust plan** after two snoozes.
- Preserved decoding for reminders saved before these fields existed.

The private reason is not included in notification content, Apple Reminders, or Apple Calendar. Only an explicit completion action marks a reminder complete.

## Not included in this beta

- A Help me start setup chip directly in the widget or carrying first-step/reason data through **Run Again**.
- Opening an attached document from an alert.
- A post-countdown prompt, one-time replanning prompt, or separate **no response** History event.
- Automatic claims that elapsed time means work was completed.

See [BETA_TESTING.md](BETA_TESTING.md) for the local test checklist, data-isolation warning, and GitHub prerelease commands.
