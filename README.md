# SpacedOut

Timers and scheduled reminders for macOS. Follow a countdown in your menu bar or a floating widget, and choose a notification banner or a full-screen alert when it’s due.

**[Download for macOS](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest)** · macOS 14 or later

<img src="docs/images/widget.png" width="440" alt="SpacedOut’s floating widget showing a running timer and quick presets">

## Install

Open `SpacedOut.dmg` and drag **SpacedOut** to **Applications**. Releases are not notarized. If macOS blocks the first launch and you trust the download, choose **Open Anyway** in **System Settings → Privacy & Security**.

<a href="https://macnative.io/apps/spacedout?utm_source=macnative-badge&utm_medium=referral" target="_blank" rel="noopener"><img src="https://macnative.io/badge?kind=listed&theme=default&slug=spacedout" alt="Listed on MacNative" width="212" height="58" /></a>

## Quick capture

Press **⌥ Space** to show or hide the widget. Type `Short Break 4m` for a countdown or `Application form tmr 9am` for a scheduled reminder, then press **Return**.

Manage Apple Reminders and Calendar sync in **Settings → Sync & System**.

**Start with one small action:** Every reminder can include an optional first step in **Edit**. When it’s due, **Start 2 min** begins a quiet countdown without marking the task complete. A private reason can appear in the full-screen alert, but stays off notification banners and Apple sync. See the [1.0.3 release notes](docs/RELEASE_NOTES_1.0.3.md) and [test checklist](docs/BETA_TESTING.md).

## Build from source

With Xcode 15.3 or later installed, run `make run` from the repository root to build and launch the app. Use `make dmg` to create a disk image. The [test checklist](docs/BETA_TESTING.md) covers shared local data and the 1.0.3 reminder flow.

[MIT License](LICENSE)
