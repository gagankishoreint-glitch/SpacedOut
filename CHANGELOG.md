# Changelog

All notable user-facing changes that are documented in the repository are recorded here. This changelog does not imply that an unreleased candidate has passed build, test, or manual QA.

## [Unreleased]

- Quick-input previews and reminder dates now use the supplied locale for dates and times. The default remains the system locale.

## [1.0.3]

- Added an optional first step shown when a reminder is due, with a two-minute start action.
- Added a private reason shown in the in-app alert and kept out of notification banners and Apple Reminders/Calendar sync.
- Recovered quiet-start countdown progress from saved start time after relaunch.
- Clarified snooze and explicit completion actions in the due flow.
- Kept first-step text, private reasons, and quiet-start state local.

Source: [1.0.3 release notes](docs/RELEASE_NOTES_1.0.3.md). Dates and earlier release entries are omitted because they were not confirmed from the checked-in release notes during this change.
