# Architecture overview

This is a source-based map of the current repository. It describes code structure, not runtime verification.

## Modules

- `Package.swift` defines the `SpacedOutCore` library from `Sources/SpacedOutCore`, the `SpacedOutApp` executable from `Sources/SpacedOutApp`, and `SpacedOutCoreTests`.
- Core owns models, input parsing, timer transitions, persistence, export, and deterministic policies.
- The app target owns SwiftUI presentation, AppKit windows, application coordination, notifications, EventKit access, and the watchdog.

## State and persistence

`PersistedState` in `Sources/SpacedOutCore/Models.swift` carries reminders, history, activity log, pending sync deletions, settings, and last-seen time. Its current schema version is 4.

`AtomicJSONStore` in `Sources/SpacedOutCore/Persistence.swift` stores state as JSON in Application Support at `SpacedOut/state.json`. The repository's privacy documents describe it as plaintext and say encryption and explicit file protection are not implemented. Damaged-file recovery and backup behavior are described in `docs/PHASE8_INTEGRATION_AUDIT.md`; those runtime checks remain pending.

## Timer evaluation

`TimerEngine` in `Sources/SpacedOutCore/TimerEngine.swift` owns reminder state transitions and persists changes through `StatePersisting`. It accepts a clock provider, which supports deterministic Core tests. `AppCoordinator` in `Sources/SpacedOutApp/AppCoordinator.swift` coordinates app lifecycle, due evaluation, sync reconciliation, and watchdog state.

## Sync

`AppleRemindersService` in `Sources/SpacedOutApp/Services/AppleRemindersService.swift` implements the app's EventKit integration. `TimerEngine` stores sync identifiers and reconciles provider snapshots. Apple permissions, read-back behavior, and actual sync on macOS require manual verification.

## Alerts and presentation

The app routes reminder presentation through notification and widget/menu-bar surfaces. `Sources/SpacedOutApp/Windows/FullScreenAlertController.swift` builds the explicit alert preview windows; `docs/PHASE2_MANUAL_QA.md` distinguishes that preview from ordinary notification and widget flow. App focus, Spaces, multiple displays, Focus/Do Not Disturb, and notification delivery are not established by source review.

## Watchdog

`Sources/SpacedOutApp/Services/WatchdogService.swift` manages the per-user LaunchAgent, process markers, and headless relaunch check. It loads persisted state and checks whether the watchdog is enabled and reminders remain pending. Launchd behavior, permission prompts, and cleanup after app removal need macOS verification.

## Verification status

See `docs/RELEASE_READINESS.md`. The current record says the candidate has not been compiled or tested in its environment, and final Mac QA has not been recorded. This overview makes no claim that the described paths work at runtime.
