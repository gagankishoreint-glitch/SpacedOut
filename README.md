# SpacedOut

[![Swift CI](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml)

**Status:** The current 1.0 candidate is not release-ready; see [release readiness](docs/RELEASE_READINESS.md).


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

## Roadmap

SpacedOut is being improved in phases. Each phase is merged only after tests pass in CI. Phases after Phase 1 are planned, and their order may change.

| Phase | Focus | Status |
|---|---|---|
| 0 | Safety net: CI and regression tests for known bugs | Done |
| 1 | Correctness: date parsing (slash dates by region, today/tomorrow, invalid dates), pause/resume, external reschedules | In progress |
| 2 | Honest outcomes: record Skipped separately from Done, record how long it took to start, alert controls (Not now, Skip, quiet start, input guard) | Planned |
| 3 | Honest stats and privacy: stats that measure starting rather than minutes, hide titles in logs and exports, clear wording about local plaintext storage | Planned |
| Gate | Use the app for about 30 real alerts so later phases have real data | Planned |
| 4 | Adaptive model (read-only): learns when you tend to start, shows it, changes nothing | Planned |
| 5 | Adaptive actions: optional, with a master switch, a reason shown for each suggestion, a daily limit and a reset | Planned |
| 6 | Trust defaults and distribution: permissions requested only when needed, quieter defaults for new installs, signed and notarized builds | Planned |

Side workstream: a separate "SpacedOut Beta" build with its own data, so testing never touches the stable app.

Progress and decisions are tracked in [docs/SPACEDOUT_1.0_EXECUTION_PLAN.md](docs/SPACEDOUT_1.0_EXECUTION_PLAN.md) and [docs/BACKLOG.md](docs/BACKLOG.md).

## Community and security

- [Support](SUPPORT.md)
- [Contributing](CONTRIBUTING.md)
- [Project governance](GOVERNANCE.md)
- [Code of Conduct](CODE_OF_CONDUCT.md)
- [Security policy](SECURITY.md)
- [GitHub Foundations repository map](docs/GITHUB_FOUNDATIONS_MAP.md)

[MIT License](LICENSE)
