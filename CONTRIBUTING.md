# Contributing to SpacedOut

SpacedOut is a native macOS timer and scheduled reminder app. The source package has a `SpacedOutCore` library for timer, persistence, and policy logic, plus a `SpacedOutApp` executable for the macOS interface and system services.

## Requirements and commands

The package declares Swift tools 5.10 and macOS 14 as its deployment target. The GitHub Actions workflow runs on macOS 15 and executes `swift build` and `swift test`. The README asks for Xcode 15.3 or later for building the app. These are the repository's current documented requirements; they do not establish that every machine configuration has been tested.

From the repository root:

| Goal | Command | Defined by |
| --- | --- | --- |
| Build Swift package | `make build` or `swift build` | Makefile / CI |
| Run tests | `make test` or `swift test` | Makefile / CI |
| Build and launch app | `make run` | Makefile |
| Build app bundle | `make app` | Makefile |
| Build disk image | `make dmg` | Makefile |
| Generate/open Xcode project | `make xcode` | Makefile; requires XcodeGen |

Do not treat a command as successful unless it has actually run. The release readiness record currently says the candidate needs macOS build, test, and manual QA evidence.

## Project layout

- `Sources/SpacedOutCore/`: timer engine, models, parsing, persistence, export, and policies.
- `Sources/SpacedOutApp/`: SwiftUI views, application coordination, AppKit windows, notifications, EventKit sync, and watchdog service.
- `Tests/SpacedOutCoreTests/`: Swift package tests for Core logic.
- `AppResources/`: app metadata, entitlements, and icon resources.
- `.github/workflows/test.yml`: macOS package build and test workflow.
- `docs/BACKLOG.md`: findings, decisions, and planned work.
- `docs/PHASE2_MANUAL_QA.md`: consolidated Mac QA checklist.

## Reporting a bug

Use the bug report template. Include macOS version, app version/build, installation method, clear reproduction steps, expected and actual behavior, and whether Apple Reminders sync, Calendar sync, or the watchdog is enabled. Remove personal reminder titles and other private details before attaching an activity-log export. Do not attach `state.json` unless you have reviewed and intentionally redacted it.

For a security issue, follow [SECURITY.md](SECURITY.md) instead of posting details publicly.

## Changes and review

Use a focused branch and a small commit with one of these prefixes: `feat:`, `fix:`, `test:`, or `docs:`. Keep fixes and unrelated features separate.

For bug fixes, add a regression test that demonstrates the bug before changing production behavior. Do not weaken or delete an existing test to get a green result. Do not add dependencies, network calls, or telemetry without an explicit project decision.

Persisted fields must remain backward-compatible: decode optional additions with `decodeIfPresent` and an explicit default. A schema version change requires a migration test using an older fixture.

Changes to UI, alerts, notifications, or EventKit need manual macOS verification steps in the pull request. Link the relevant entries in [the backlog](docs/BACKLOG.md) and [the manual QA checklist](docs/PHASE2_MANUAL_QA.md).

## Pull request checklist

- [ ] The change is limited to its stated purpose.
- [ ] A failing regression test was added before a bug fix, where applicable.
- [ ] Existing tests and persisted-data compatibility are preserved.
- [ ] `swift build` and `swift test` results are reported accurately.
- [ ] UI, alert, notification, and EventKit changes include Mac verification steps or are marked not verified.
- [ ] User-visible changes are recorded in the changelog or relevant documentation.
- [ ] Personal data is absent from screenshots, logs, fixtures, and exports.

Reviewers look for a clear problem statement, evidence, focused diffs, backward-compatible persistence, honest test status, accessibility, and explicit manual QA for macOS system behavior.
