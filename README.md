# SpacedOut

A native macOS reminder and timer app for capturing tasks quickly and keeping them visible until they're done.

<p align="center">
  <img src="docs/images/app-icon.png" width="120" alt="SpacedOut icon">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-blue" alt="macOS 14.0+">
  <img src="https://img.shields.io/badge/Swift-5.10-orange" alt="Swift 5.10">
  <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License">
</p>

SpacedOut is designed around a simple idea: reminders should be easy to create and difficult to overlook.

It combines quick natural-language input, countdown timers, scheduled reminders and a floating desktop widget. When a reminder is due, the app can display a full-screen alert rather than relying solely on a notification that might go unnoticed.

Built with Swift, SwiftUI and AppKit.

**[Download the latest release](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest)** · Requires macOS 14.0+

---

## Screenshots

Floating widget

<p align="center">
  <img src="docs/images/widget.png" width="720" alt="SpacedOut floating widget">
</p>

Full-screen alert

<p align="center">
  <img src="docs/images/alert.png" width="720" alt="SpacedOut full-screen alert">
</p>

Scheduling reminders

<p align="center">
  <img src="docs/images/schedule-reminder.png" width="650" alt="SpacedOut scheduling popover">
</p>
<!-- Add demo.gif here when a real application recording is available. -->

## The SpacedOut flow

### 1. Capture
Use `⌥ Space → tea 4m → Return` exactly as before. Quick capture needs no onboarding answer, reason, or extra keystroke. Natural-language durations and scheduled times are supported.

### 2. Commit, if useful
For a reminder where a first step would help, open that reminder's existing **Edit** popover and expand **Help me start**. Add a first step and, optionally, one private reason. The reason is stored locally and is not included in alert banners or Apple Reminders/Calendar sync.

In this beta, Help me start is configured in the reminder editor—not with a widget chip. History's **Run Again** action does not carry the first step or private reason forward. Adding a draft attachment or opening a file from an alert is not supported.

### 3. Act
At the chosen time, SpacedOut uses the alert style already selected in Settings. A Help me start alert uses the first step as its headline, with **Start 2 min** as the primary action and **Later** and **Already done** also available. Ordinary reminders retain their existing Complete behavior.

### 4. Get out of the way
**Start 2 min** dismisses the alert and starts a quiet countdown in the existing widget. When two minutes have elapsed, the row says **In progress**. There is no second alert, follow-up popup, or automatic completion. Ignored reminders remain actionable in the widget, including in Banner Only and Presentation Safe Mode.

### 5. Help when the plan isn't working
**Later** snoozes the reminder in one action. After two snoozes of the same reminder, its existing **Edit** action is labeled **Adjust plan** on the active reminder row. This beta does not show a separate one-time “make the step smaller / pick a better time” prompt.

### 6. Reflect on demand
The Activity Log records **Start chosen** separately from an explicit completion, snooze, or edit. Two elapsed minutes do not count as proof of work or mark a reminder complete. This beta does not create a “no response” event or infer productivity from silence; it has no streak loss or productivity grade.

## Other features

- Floating widget and menu bar operating modes, with a configurable global shortcut (`⌥ Space` by default).
- Quick duration presets, an adjustable rotary timer dial, and widget positioning that adapts to connected displays.
- Configurable appearance, audio, haptics, and notification behaviour.
- Timer evaluation is deadline-driven while idle; visible countdowns update at one-second resolution, with no background polling when there is no work.
- Full-screen alerts, native macOS banner actions, and optional pre-alerts.
- Ordinary full-screen reminders remain Complete-only; Escape, snooze, dismiss, and normal app quit cannot clear them. macOS Force Quit remains an operating-system override.

### Apple integration
- Integration with Apple Reminders and Apple Calendar through EventKit.
- Synchronisation of supported changes through Apple's services.
- Existing Apple items are reconciled before overdue startup alerts; failed deletions are durably queued and retried periodically and after restart.
- Duplicate destination names and ambiguous account choices fail with an explanation instead of selecting an arbitrary list or calendar.
- Calendar export using `.ics`.

Cross-device availability depends on the corresponding Apple account and iCloud synchronisation settings.

### History and recovery
- Searchable activity history.
- Elapsed-time and no-snooze statistics.
- A process-level lock prevents multiple app instances from writing the same local state simultaneously.
- Atomic local persistence.
- Recovery of timers that expire while the Mac is asleep or powered off.
- LaunchAgent-based application recovery.
- Export activity history as `.txt`.
- Local overdue reminders remain available if notification delivery or Apple sync is unavailable; persistence and watchdog failures are surfaced in the UI.

## Beta testing

The current beta candidate is **1.0.2 (build 3), beta 1**. See the [beta test guide](docs/BETA_TESTING.md) and [beta release notes](docs/RELEASE_NOTES_1.0.2-beta.1.md).

Build the local test disk image with:

```bash
make beta
```

This writes `dist/SpacedOut-1.0.2-beta.1.dmg`. The beta uses the same bundle identifier and local state as the regular app. For isolated testing, use a separate macOS user account; otherwise back up `~/Library/Application Support/SpacedOut/state.json` and be aware that enabled Apple sync uses the selected live Reminders and Calendar destinations.

## Installation

1. Visit the [latest releases](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest).
2. Download `SpacedOut.dmg`.
3. Open the disk image and move `SpacedOut.app` into Applications.
4. Open the application.

**First launch:** Releases are currently ad-hoc signed and not notarised by Apple. macOS may prevent the application from opening initially. If this happens, use Finder to right-click the app, select **Open**, and confirm the warning.

If necessary, the quarantine attribute can be removed manually:

```bash
xattr -d com.apple.quarantine /Applications/SpacedOut.app
```

The application requests Reminders and Calendar permissions when those integrations are used.

## Building from source

### Requirements

- macOS 14.0 or later
- Xcode 15.3 or later
- Swift 5.10 or later

Clone the repository and build:

```bash
git clone https://github.com/gagankishoreint-glitch/SpacedOut.git
cd SpacedOut
make dmg
make run
```

SwiftPM dependencies are resolved with `swift package resolve`; the current project declares no external Swift packages.

If `swift test` fails with `no such module 'XCTest'`, make sure full Xcode (not just Command Line Tools) is selected:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```
