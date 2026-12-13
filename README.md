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

**[Help me start (Beta 3)](docs/BETA_TESTING.md):** Choose **Edit → Help me start** to give a reminder a first step. When it’s due, **Start 2 min** begins a quiet timer without marking the task complete. This beta is prepared for local testing and has not been published as a GitHub release.

## Build from source

With Xcode 15.3 or later installed, run `make run` from the repository root to build and launch the app. Use `make dmg` to create a disk image. The beta's testing guide explains its shared local data and how to build the test image.

[MIT License](LICENSE)
