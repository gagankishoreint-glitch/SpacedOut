<div align="center">

<!-- TODO: add logo, e.g. <img src="AppResources/logo.png" width="120" alt="SpacedOut logo"> -->

# SpacedOut

**A quieter way to return to what matters.**

A native macOS app for countdowns, scheduled reminders, and intentional task initiation.

[![Swift CI](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml)
[![Release](https://img.shields.io/github/v/release/gagankishoreint-glitch/SpacedOut?include_prereleases&label=release)](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest)
[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-orange)](https://www.swift.org/)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)](CONTRIBUTING.md)

[**Download**](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest) ·
[**Documentation**](docs/) ·
[**Report a bug**](https://github.com/gagankishoreint-glitch/SpacedOut/issues/new/choose) ·
[**Contributing**](CONTRIBUTING.md)

<!-- TODO: add a short demo GIF here showing ⌥ Space → quick capture → notification -->
<!-- ![SpacedOut demo](docs/images/demo.gif) -->

</div>

---

## Table of contents

- [Why SpacedOut](#why-spacedout)
- [Features](#features)
- [How it works](#how-it-works)
- [Installation](#installation)
- [Getting started](#getting-started)
- [Building from source](#building-from-source)
- [Architecture](#architecture)
- [Privacy and data handling](#privacy-and-data-handling)
- [Research principles](#research-principles)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Community](#community)
- [License](#license)

---

## Why SpacedOut

Most reminder apps stop at the alarm. Most task managers expect you to organize an entire workspace first.

SpacedOut focuses on the gap in between: **the moment between remembering something and actually starting it.**

Capture it in a keystroke, decide when it matters, and get a lightweight nudge to return to it, with a clear way to complete, skip, defer, or begin it with a small first step.

> It is not another comprehensive task manager. It is a small, explicit tool for beginning things.

---

## Features

| | Feature | What it does |
|:-:|---|---|
| ⚡ | **Quick capture** | Create countdowns and scheduled reminders with natural-language input. |
| ⌨️ | **Global shortcut** | Open or hide the floating widget from anywhere with `⌥ Space`. |
| 🪟 | **Floating widget** | Keep active timers and reminders visible on the desktop. |
| ⏰ | **Scheduled reminders** | Schedule a reminder for a specific time. |
| 🔔 | **Notification actions** | Respond to reminders through explicit, distinct actions. |
| 🧘 | **Quiet start** | Begin with an optional two-minute countdown instead of committing to the task. |
| 🪜 | **First steps** | Attach a concrete, optional starting action to any reminder. |
| 🔒 | **Private reasons** | Keep extra context inside the app, out of notification banners and Apple sync. |
| 🗂️ | **History** | Review recorded reminder outcomes and activity. |
| 📊 | **Adaptive insights** | Read descriptive summaries of your retained history, with sample sizes and explanations. |
| 🍎 | **Apple integration** | Connect supported Apple Reminders and Calendar workflows. |
| 🛠️ | **Data management** | Configure retention, review history, export data, and reset the app. |

> Feature availability and verification status are tracked in the [release readiness record](docs/RELEASE_READINESS.md). Presence in source code does not by itself mean a feature is release-ready.

---

## How it works

SpacedOut uses a small set of **explicit actions** instead of treating every reminder as a binary done/not-done event. Each action means something different, and those meanings are kept separate in history and analytics.

| Action | Meaning | Recorded as |
|---|---|---|
| **Complete** | You did the thing. | Completion |
| **Skip** | You chose not to do it this time. | Skip |
| **Not now** | Not yet. Try again later. | Reschedule |
| **Start 2 min** | Begin a short quiet countdown using the optional first step. | Quiet start |

A "Skip" records that you skipped. It does not record *why*, and SpacedOut does not guess.

---

## Installation

### Download (recommended)

1. Download the latest `SpacedOut.dmg` from the [Releases page](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest).
2. Open the disk image and drag **SpacedOut** into **Applications**.
3. Launch SpacedOut.

**Requires macOS 14 (Sonoma) or later.**

> **Note on notarization:** current releases are not yet notarized by Apple. If macOS blocks the first launch, open **System Settings → Privacy & Security**, find the SpacedOut message, and choose **Open Anyway**. Only do this if you trust the build you downloaded. Verify the release source before running it.

---

## Getting started

### 1. Capture something

Press **`⌥ Space`** anywhere to open the quick capture widget.

| You type | SpacedOut does |
|---|---|
| `Short Break 4m` | Starts a four-minute countdown. |
| `Application form tmr 9am` | Schedules a reminder for tomorrow at 9 AM. |

Press **Return** to create it. Press **`⌥ Space`** again to hide the widget.

### 2. Respond when it's due

When a reminder fires, choose what fits:

- **Complete** or **Skip** to close it out.
- **Not now** to reschedule.
- **Start 2 min** to begin a quiet countdown. This lets you start without marking the task as done.

If you added a **first step**, it appears as the starting point. If you added a **private reason**, it shows in the in-app alert only.

---

## Building from source

### Requirements

- macOS 14 or later
- Swift tools 5.10 or later
- Xcode 15.3 or later (for the application build workflow)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (optional, for Xcode project generation)

### Common tasks

| Task | Swift | Make |
|---|---|---|
| Build | `swift build` | `make build` |
| Run tests | `swift test` | `make test` |
| Launch the app | | `make run` |
| Build the `.app` bundle | | `make app` |
| Create a disk image | | `make dmg` |
| Generate an Xcode project | | `make xcode` |

Detailed build and release requirements are in [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Architecture

SpacedOut separates **reusable timer and data logic** from **presentation and system integration**. The core can be built and tested without the UI.

```text
SpacedOut/
├── Sources/
│   ├── SpacedOutCore/            # Pure logic: models, parsing, timers, persistence, analytics
│   │   ├── TimerEngine.swift
│   │   ├── Models.swift
│   │   ├── Persistence.swift
│   │   ├── QuickInputParser.swift
│   │   └── AdaptiveInsights.swift
│   └── SpacedOutApp/             # SwiftUI + AppKit: views, services, windows, lifecycle
│       ├── AppCoordinator.swift
│       ├── Views/
│       ├── Services/
│       └── Windows/
├── Tests/
│   └── SpacedOutCoreTests/
├── AppResources/
├── docs/
├── .github/
├── Package.swift
└── Makefile
```

| Component | Responsibility |
|---|---|
| `SpacedOutCore` | Models, parsing, timer state, persistence, and analytical policies. |
| `SpacedOutApp` | SwiftUI presentation, AppKit integration, notifications, lifecycle. |
| `TimerEngine` | Reminder evaluation and state transitions. |
| `AppCoordinator` | Coordinates application state and system services. |
| `AtomicJSONStore` | Local JSON persistence with recovery handling. |
| `AdaptiveInsights` | Deterministic, read-only analytical calculations. |

📖 Full details: [Architecture documentation](docs/ARCHITECTURE.md)

---

## Privacy and data handling

SpacedOut is designed around **local application data**. Reminders and history are stored as JSON in the user's Application Support directory. Nothing is sent to a server by the app itself.

We think it's important to be clear about the current limits:

- ⚠️ Local JSON storage is **plaintext**.
- ⚠️ Encryption at rest and explicit file protection are **not yet implemented**.
- Reminder history and activity are subject to configurable **retention policies**.
- Exports should be reviewed for whether reminder titles are included.
- Apple integrations have **separate permission and sync implications**, handled by those services.

Local storage alone does not guarantee confidentiality. SpacedOut does not claim that it does.

📖 Read more:
- [Data inventory](docs/PHASE5_DATA_INVENTORY.md)
- [Privacy and retention](docs/PHASE5_PRIVACY_RETENTION.md)
- [Integration audit](docs/PHASE8_INTEGRATION_AUDIT.md)

---

## Research principles

SpacedOut is exploring how reminder interactions can inform more useful, explainable, and privacy-conscious experiences. That exploration follows a few hard constraints:

- **Recorded events are not feedback.** Application-recorded events stay distinguishable from user-reported input.
- **Skips are not explanations.** A skip does not establish why someone skipped.
- **Wall-clock time is not focus time.** Elapsed time is never presented as focus.
- **Missing data is not a negative.** Absence of information is never read as a negative response.
- **Small samples don't get confident conclusions.** Insights expose sample size and coverage.
- **Suggestions are labeled as suggestions.** They stay distinguishable from recorded facts.
- **No profiling.** No psychological diagnosis, personality profiling, or motivational scoring.
- **No silent behavior changes.** Any adaptation requires explicit user control and evidence.

> The intention is to build software that understands the limits of its own data.

**Status:** The research directions below are active investigations, not shipped claims.

---

## Roadmap

Development is ordered **correctness first**, then research-backed improvements.

| Area | Direction | Status |
|---|---|---|
| 🧪 **Reliability** | Verify timer transitions, notification handling, persistence, and recovery. | In progress |
| 🌍 **Locale** | Improve date formatting and calendar boundary coverage. | Planned |
| 🪜 **Interaction** | Improve first-step guidance and reminder controls. | Planned |
| 📊 **Analytics** | Validate adaptive insight thresholds and evidence quality. | Research |
| 💬 **Feedback** | Investigate optional, privacy-conscious reaction collection. | Research |
| ♿ **Accessibility** | Improve keyboard navigation and VoiceOver behavior. | Planned |
| 📦 **Distribution** | Improve packaging, signing, and notarization. | Planned |

<!-- Update the Status column as items move. Track details in GitHub Issues. -->

Track work in [GitHub Issues](https://github.com/gagankishoreint-glitch/SpacedOut/issues). Before relying on a release candidate, read the [release readiness record](docs/RELEASE_READINESS.md).

---

## Contributing

Contributions are welcome. SpacedOut uses a focused, issue-driven process.

1. Read [CONTRIBUTING.md](CONTRIBUTING.md) and [GOVERNANCE.md](GOVERNANCE.md).
2. Search existing issues.
3. Discuss substantial changes before writing code.
4. Open a focused pull request with tests and verification details.

Please preserve existing test coverage, persistence compatibility, accessibility, and privacy constraints. Automated review tools supplement maintainer review; they don't replace it.

### Good first contributions

Look for issues labeled [`good first issue`](https://github.com/gagankishoreint-glitch/SpacedOut/labels/good%20first%20issue) or [`help wanted`](https://github.com/gagankishoreint-glitch/SpacedOut/labels/help%20wanted).

---

## Community

| | |
|---|---|
| 📖 Documentation | [docs/](docs/) |
| 🤝 Contribution guide | [CONTRIBUTING.md](CONTRIBUTING.md) |
| 🏛️ Governance | [GOVERNANCE.md](GOVERNANCE.md) |
| 🆘 Support | [SUPPORT.md](SUPPORT.md) |
| 📜 Code of Conduct | [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |
| 🔐 Security policy | [SECURITY.md](SECURITY.md) |
| 🐞 Report a bug | [Open an issue](https://github.com/gagankishoreint-glitch/SpacedOut/issues/new/choose) |

**Security vulnerabilities:** do not open a public issue. Follow the private reporting instructions in [SECURITY.md](SECURITY.md).

---

## License

SpacedOut is released under the [MIT License](LICENSE).

---

<div align="center">

If SpacedOut helps you return to things that matter, consider giving it a ⭐

**SpacedOut** · *A quieter way to return to what matters.*

</div>
```
