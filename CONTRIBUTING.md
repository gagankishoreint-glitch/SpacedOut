# Contributing to SpacedOut

SpacedOut is a native macOS timer and scheduled reminder app. The source package has a `SpacedOutCore` library for timer, persistence, and policy logic, plus a `SpacedOutApp` executable for the macOS interface and system services.

## Requirements and commands

The package declares Swift tools 5.10 and macOS 14 as its deployment target. GitHub Actions runs on macOS 15 and executes `swift build` and `swift test`. The README asks for Xcode 15.3 or later for building the app. These are the repository's documented requirements; they do not establish that every machine configuration has been tested.

From the repository root:

| Goal | Command | Defined by |
| --- | --- | --- |
| Build Swift package | `make build` or `swift build` | Makefile / CI |
| Run tests | `make test` or `swift test` | Makefile / CI |
| Build and launch app | `make run` | Makefile |
| Build app bundle | `make app` | Makefile |
| Build disk image | `make dmg` | Makefile |
| Generate/open Xcode project | `make xcode` | Makefile; requires XcodeGen |

Do not report a command as successful unless it actually ran. The release readiness record may still require macOS build, test, and manual QA evidence.

## Project layout

- `Sources/SpacedOutCore/`: timer engine, models, parsing, persistence, export, and policies.
- `Sources/SpacedOutApp/`: SwiftUI views, application coordination, AppKit windows, notifications, EventKit sync, and watchdog service.
- `Tests/SpacedOutCoreTests/`: Swift package tests for Core logic.
- `AppResources/`: app metadata, entitlements, and icon resources.
- `.github/workflows/test.yml`: macOS package build and test workflow.
- `docs/BACKLOG.md`: findings, decisions, and planned work.
- `docs/PHASE2_MANUAL_QA.md`: consolidated Mac QA checklist.

## Before starting

1. Read [GOVERNANCE.md](GOVERNANCE.md) and search existing issues.
2. For a substantial change, describe the problem and proposed scope in an issue and wait for maintainer confirmation before beginning implementation.
3. Check whether an issue is already assigned or being actively worked on. Do not assume that commenting reserves it.
4. Prefer issues labelled `good first issue` only when their acceptance criteria are clear and the scope matches your experience.

## Reporting a bug

Use the bug report template. Include macOS version, app version/build, installation method, clear reproduction steps, expected and actual behavior, and whether Apple Reminders sync, Calendar sync, or the watchdog is enabled. Remove personal reminder titles and other private details before attaching an activity-log export. Do not attach `state.json`.

For a security issue, follow [SECURITY.md](SECURITY.md) instead of posting details publicly.

## Changes and review

Use a focused branch and a small commit with one of these prefixes: `feat:`, `fix:`, `test:`, or `docs:`. Keep fixes and unrelated features separate.

- Prefer one issue and one independently reviewable change per pull request.
- Keep the diff focused; split large or unrelated changes when requested.
- As a default, keep one pull request awaiting maintainer review per contributor unless parallel work is coordinated.
- Do not add dependencies, network calls, analytics, or telemetry without an explicit project decision.
- Do not submit drive-by refactors or broad formatting changes unrelated to the issue.
- Do not include secrets, credentials, private reminder content, or personal data in code, screenshots, logs, or fixtures.

For bug fixes, add a regression test that demonstrates the bug before changing production behavior. Do not weaken or delete an existing test to get a green result. Persisted fields must remain backward-compatible: decode optional additions with `decodeIfPresent` and an explicit default. A schema version change requires a migration test using an older fixture.

Changes to UI, alerts, notifications, or EventKit need manual macOS verification steps in the pull request. Link relevant entries in [the backlog](docs/BACKLOG.md) and [the manual QA checklist](docs/PHASE2_MANUAL_QA.md).

## Pull request checklist

- [ ] The change is limited to its stated purpose and linked to an issue where appropriate.
- [ ] A failing regression test was added before the bug fix, where applicable.
- [ ] Existing tests and persisted-data compatibility are preserved.
- [ ] `swift build` and `swift test` results are reported accurately.
- [ ] UI, alert, notification, and EventKit changes include Mac verification steps or are marked not verified.
- [ ] User-visible changes are recorded in the changelog or relevant documentation.
- [ ] Accessibility and keyboard/VoiceOver behavior were considered for UI changes.
- [ ] Privacy implications and external data flows were considered.
- [ ] Personal data is absent from screenshots, logs, fixtures, and exports.

Reviewers look for a clear problem statement, evidence, focused diffs, backward-compatible persistence, honest test status, accessibility, privacy, and explicit manual QA for macOS system behavior.

## Review expectations

Maintainer review is best-effort and there is no guaranteed response time. If a pull request has had no response for 7 days, one concise follow-up is reasonable. Automated review tools are advisory and do not replace CI or maintainer review.
