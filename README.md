# SpacedOut

[![Swift CI](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/gagankishoreint-glitch/SpacedOut/actions/workflows/test.yml)
[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-orange)](https://www.swift.org/)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**A native macOS application for timers, scheduled reminders, and intentional task initiation.**

SpacedOut brings countdowns, scheduled reminders, and lightweight task initiation into the macOS environment. It combines quick capture, a floating widget, contextual notifications, and a history system without requiring users to manage another complicated workspace.

The project is also exploring how reminder interactions can inform more useful, explainable, and privacy-conscious experiences.

**[Download SpacedOut](https://github.com/gagankishoreint-glitch/SpacedOut/releases/latest)** · **[Documentation](docs/)** · **[Report an issue](https://github.com/gagankishoreint-glitch/SpacedOut/issues)**

---

## Overview

SpacedOut is designed around a simple interaction:

Capture something you want to do, decide when it matters, and have a lightweight way to return to it.

Rather than building another comprehensive task manager, SpacedOut focuses on the moment between remembering something and actually beginning it.

### Features

| Feature | Description |
|---|---|
| Quick capture | Create countdowns and scheduled reminders using natural-language input. |
| Global shortcut | Open or hide the floating widget with `⌥ Space`. |
| Floating widget | Keep active timers and reminders accessible from the desktop. |
| Scheduled reminders | Schedule reminders for a specific time. |
| Notification actions | Respond to reminders through explicit actions. |
| Quiet start | Begin with an optional two-minute countdown. |
| First steps | Attach an optional concrete starting action to a reminder. |
| Private reasons | Keep additional context inside the application rather than notification banners or Apple sync. |
| History | Review recorded reminder outcomes and activity. |
| Adaptive insights | Explore descriptive summaries of retained reminder history. |
| Apple integration | Connect supported Apple Reminders and Calendar workflows. |
| Data management | Configure retention, review history, export information, and reset application data. |

Feature availability and verification status should be checked against the current release documentation.

## Interaction model

SpacedOut uses a small set of explicit actions rather than treating every reminder as a binary completed/not-completed event.

- **Complete** — Record that the reminder was completed.
- **Skip** — Record that the reminder was skipped.
- **Not now** — Reschedule the reminder.
- **Start 2 min** — Begin a short quiet countdown using the optional first step.

These actions have different meanings and must remain distinct in history and analytics.

## Quick start

### Installation

1. Download the latest release.
2. Open `SpacedOut.dmg`.
3. Move SpacedOut into Applications.
4. Launch the application.

macOS 14 or later is required.

**Distribution note:** Published releases are currently not notarized. If macOS blocks the initial launch, review the security warning and only proceed if you trust the downloaded application.

### Quick capture

Press:

`⌥ Space`

Examples:

| Input | Intended action |
|---|---|
| `Short Break 4m` | Start a four-minute countdown. |
| `Application form tmr 9am` | Schedule a reminder for tomorrow at 9 AM. |

Press Return to create the reminder.

### Starting a reminder

When a reminder becomes due, users can choose how to respond.

An optional first step provides a smaller starting action. The two-minute quiet start allows the user to begin without immediately recording the task as completed.

A private reason can provide additional context in the application alert. It is not intended for notification banners or Apple sync destinations.

---

## Product direction

SpacedOut is being developed around four connected areas.

### 1. Interaction reliability

Reliable timers, scheduling, notification delivery, state transitions, and persistence.

### 2. Task initiation

Explore how optional first steps and low-pressure countdowns can make reminder interactions more useful.

### 3. Evidence-driven insights

Develop descriptive summaries from recorded events, with explicit sample sizes, coverage, and explanations.

### 4. Privacy-conscious adaptation

Investigate whether voluntarily supplied feedback can support better user-controlled suggestions without inferring personal characteristics or emotional states.

**Important:** The latter research directions are not claims of completed functionality. They are active areas of investigation.

## Research principles

The project follows several constraints:

- Application-recorded events must be distinguishable from user-reported feedback.
- Skipping a reminder does not establish why someone skipped it.
- Elapsed wall-clock time must not be described as focus time.
- Missing information must not be interpreted as a negative response.
- Small samples must not produce confident conclusions.
- Suggestions must remain distinguishable from recorded facts.
- No psychological diagnosis, personality profiling, or motivational scoring.
- No automatic behavioural changes without explicit user control and evidence.

The intention is to build software that understands the limits of its own data.

---

## Technical architecture

SpacedOut is built using Swift and native macOS technologies.

The repository separates application presentation and system integration from reusable timer and data logic.

```text
SpacedOut/
│
├── Sources/
│   ├── SpacedOutCore/
│   │   ├── TimerEngine.swift
│   │   ├── Models.swift
│   │   ├── Persistence.swift
│   │   ├── QuickInputParser.swift
│   │   ├── AdaptiveInsights.swift
│   │   └── ...
│   │
│   └── SpacedOutApp/
│       ├── AppCoordinator.swift
│       ├── Views/
│       ├── Services/
│       └── Windows/
│
├── Tests/
│   └── SpacedOutCoreTests/
│
├── AppResources/
│
├── docs/
│
├── .github/
│
├── Package.swift
└── Makefile
```

### Core responsibilities

| Component | Responsibility |
|---|---|
| `SpacedOutCore` | Models, parsing, timer state, persistence, and analytical policies. |
| `SpacedOutApp` | SwiftUI presentation, AppKit integration, notifications, and application lifecycle. |
| `TimerEngine` | Reminder evaluation and state transitions. |
| `AppCoordinator` | Coordinates application state and system services. |
| `AtomicJSONStore` | Local JSON persistence and recovery handling. |
| `AdaptiveInsights` | Deterministic, read-only analytical calculations. |

See [Architecture documentation](docs/ARCHITECTURE.md).

---

## Development

### Requirements

- macOS 14 or later.
- Swift tools 5.10 or later.
- Xcode 15.3 or later for the documented application build workflow.
- XcodeGen for the optional Xcode project generation workflow.

### Clone

```bash
git clone https://github.com/gagankishoreint-glitch/SpacedOut.git
cd SpacedOut
```

### Build

```bash
swift build
```

Or:

```bash
make build
```

### Run tests

```bash
swift test
```

Or:

```bash
make test
```

### Launch the application

```bash
make run
```

### Build a macOS application bundle

```bash
make app
```

### Create a disk image

```bash
make dmg
```

### Generate an Xcode project

```bash
make xcode
```

The exact build and release requirements are documented in [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Privacy and data handling

SpacedOut is designed around local application data.

Its existing architecture uses JSON persistence in the user's Application Support directory.

The current privacy model has important limitations:

- Local JSON storage is plaintext.
- Encryption at rest and explicit file protection are not implemented.
- Reminder history and activity data are subject to configured retention policies.
- Export workflows require consideration of whether reminder titles should be included.
- Apple integrations have separate permission and synchronization implications.

The project does not claim that local storage alone guarantees confidentiality.

For further details:

- [Data inventory](docs/PHASE5_DATA_INVENTORY.md)
- [Privacy and retention](docs/PHASE5_PRIVACY_RETENTION.md)
- [Integration audit](docs/PHASE8_INTEGRATION_AUDIT.md)

---

## Roadmap

Development is organized around correctness first, followed by research-backed improvements.

| Area | Direction |
|---|---|
| Reliability | Verify timer transitions, notification handling, persistence, and recovery. |
| Locale support | Improve date formatting and calendar boundary coverage. |
| Interaction | Improve first-step guidance and reminder controls. |
| Research | Study how people understand and respond to reminders. |
| Feedback | Investigate optional, privacy-conscious reaction collection. |
| Analytics | Validate adaptive insight thresholds and evidence quality. |
| Accessibility | Improve keyboard navigation and VoiceOver behavior. |
| Distribution | Improve application packaging, signing, and notarization. |

Research and implementation are tracked through [GitHub Issues](https://github.com/gagankishoreint-glitch/SpacedOut/issues).

The project distinguishes between implemented, source-reviewed, tested, and manually verified functionality. A feature being present in source code does not automatically mean it is release-ready.

See the [release readiness record](docs/RELEASE_READINESS.md) before relying on a release candidate.

---

## Contributing

Contributions are welcome.

SpacedOut uses a focused, issue-driven contribution process.

Before starting:

1. Read [CONTRIBUTING.md](CONTRIBUTING.md).
2. Review [GOVERNANCE.md](GOVERNANCE.md).
3. Search existing issues.
4. Discuss substantial changes before beginning implementation.
5. Submit a focused pull request with tests and verification details.

Contributors are expected to preserve existing test coverage, persistence compatibility, accessibility, and privacy constraints.

Automated review tools supplement rather than replace maintainer review.

### Community documentation

- [Contribution guidelines](CONTRIBUTING.md)
- [Project governance](GOVERNANCE.md)
- [Support](SUPPORT.md)
- [Code of Conduct](CODE_OF_CONDUCT.md)
- [Security policy](SECURITY.md)

### Report an issue

[Open an issue](https://github.com/gagankishoreint-glitch/SpacedOut/issues/new/choose)

For security vulnerabilities, follow the private reporting instructions in [SECURITY.md](SECURITY.md).

---

## License

SpacedOut is released under the [MIT License](LICENSE).

---

**SpacedOut**

*A quieter way to return to what matters.*
