# SpacedOut 1.0.2 Beta 3 testing

## Build the local test image

From the repository root on macOS 14 or later:

```bash
make test
make beta
open dist/SpacedOut-1.0.2-beta.3.dmg
```

`make test` runs the test suite. `make beta` builds the release app and creates the ad-hoc-signed disk image at `dist/SpacedOut-1.0.2-beta.3.dmg`. This image is prepared for local testing; it has not been uploaded to GitHub or notarised by Apple.

Open the disk image, drag `SpacedOut.app` to Applications, then launch it. If macOS blocks the first launch, use Finder's **Open** command from the app's context menu and confirm the warning.

## Keep test data isolated

This beta retains the production bundle identifier, `com.spacedout.app`, and uses the same local state file:

```text
~/Library/Application Support/SpacedOut/state.json
```

Installing it over the regular app or running it under the same macOS account shares reminders, settings, Activity Log, and enabled Apple sync destinations. A separate macOS user account is the safest way to test without affecting existing data. Otherwise, quit SpacedOut and back up the state file before testing. Do not enable Apple sync in a test account unless you intend to use its selected Reminders and Calendar lists.

## Manual test checklist

- Confirm `⌥ Space → tea 4m → Return` still captures a reminder without an extra question.
- Edit a reminder, expand **Help me start**, enter a first step and optional private reason, then save.
- Check that the first step is the due-alert headline. Verify **Start 2 min**, **Later**, and **Already done** in the configured full-screen or banner alert style.
- Start the two-minute timer. Confirm the alert closes, the widget countdown is quiet, the row becomes **In progress**, and no second alert or automatic completion occurs.
- Ignore a due alert and confirm the overdue row remains actionable after clearing the banner. Repeat with Banner Only and Presentation Safe Mode.
- Snooze one reminder twice. Confirm its active-row edit action is labeled **Adjust plan**.
- Choose **Already done** and confirm only that explicit action marks the reminder complete. Confirm Activity Log records **Start chosen** once when starting.
- Start a Help me start reminder, quit and reopen after two minutes, and confirm there is no re-alert or false completion.
- With Apple sync enabled, confirm the private reason is absent from Apple Reminders and Calendar. Also confirm it is not shown in notification banners.
- In the widget, verify the **Edit** label remains on one line at the window size and scaling you normally use.

## Current beta scope

This beta configures Help me start in the existing reminder editor. It does not include a widget setup chip, carrying Help me start fields through **Run Again**, opening an attached file from an alert, a post-countdown “keep going / mark done” prompt, a one-time replanning prompt, or a distinct **no response** History event. These items are not represented as implemented features in the README or beta release notes.

## GitHub prerelease commands

Nothing is published by `make beta`. After the beta changes are committed and pushed, create and push the prerelease tag, then upload the DMG:

```bash
git tag -a v1.0.2-beta.3 -m "SpacedOut 1.0.2 Beta 3"
git push origin v1.0.2-beta.3
gh release create v1.0.2-beta.3 \
  dist/SpacedOut-1.0.2-beta.3.dmg \
  --repo gagankishoreint-glitch/SpacedOut \
  --title "SpacedOut 1.0.2 Beta 3" \
  --prerelease \
  --notes-file docs/RELEASE_NOTES_1.0.2-beta.3.md
```
