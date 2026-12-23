# SpacedOut 1.0 — Release readiness

**Current assessment: NOT release-ready.** This is not a release decision and not an approval. Source work for Phases 1–5, 7, and 8 is implemented and source-reviewed. None of it has been compiled, run, or verified on macOS. Final manual QA has not been performed. The release gates in the execution plan (Phase 6 and the consolidated QA checklist) have not started.

Branch `arena/2fe128d1-spacedout`. Changes are uncommitted. Nothing has been pushed, merged, published, or released.

## 1. Evidence levels

Each row uses these levels. A higher level is claimed only when the lower ones are satisfied.

| Level | Meaning | Who can establish it |
| --- | --- | --- |
| Source implemented | Code exists in the working tree | Arena (done for most phases) |
| Source reviewed | Read against the spec and related code | Arena (done for most phases) |
| Static checks passed | A check ran and passed (grep, bracket balance, `git diff --check`, `bash -n`) | Arena, heuristic only |
| Tests authored, not run | Test code exists; it has not executed | Arena (done) |
| Tests executed | `swift test` (or a filtered run) completed on a real toolchain | macOS environment required |
| CI passed on the candidate SHA | GitHub Actions run passed on the exact commit | Required; CI run URL and SHA must be recorded |
| macOS runtime verified | Behavior observed on a Mac (launch, notifications, EventKit, file system) | macOS environment required |
| Manual QA completed | Checklist items run by a person and recorded with environment and evidence | Final gate |

## 2. Status by area

| Area | Source implemented | Source reviewed | Static checks passed | Tests authored, not run | Tests executed | macOS runtime verified | Manual QA |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Phase 1 correctness (B9–B11) | Yes | Yes | `bash -n` on build scripts | Yes | **No** | No | No |
| Phase 2 candidate | Yes (frozen candidate, pre-existing dirty work) | Yes | — | Pre-existing suite | **No** | No | No |
| Phase 3 design system | Yes | Yes | Grep | Yes (9) | **No** | No | No |
| Phase 4 interface (U1–U7) | Yes | Yes | Grep, bracket balance | Yes (52) | **No** | No | No |
| Phase 5 privacy and metrics | Yes | Yes | Grep, bracket balance | Yes (28, plus the S1 definitional test; wrapper kept) | **No** | No | No |
| Phase 7 adaptive insights | Yes | Yes | Grep, bracket balance | Yes (34) | **No** | No | No |
| Phase 8 integration | Yes | Yes | Grep, bracket balance, `git diff --check` | Yes (17) | **No** | No | No |
| Build (`swift build`) | — | — | — | — | **No** | No | — |
| CI (`.github/workflows/test.yml`, macos-15) | — | — | — | — | **No** | — | — |
| App bundle and DMG (`scripts/build-app.sh`, `build-dmg.sh`) | — | — | `bash -n` only | — | — | No | — |
| Apple Reminders and Calendar sync (EventKit) | Yes | Yes (source) | Grep | Not testable here | — | **No** | No |
| Notifications, full-screen alert, widget | Yes | Yes (source) | Grep | Partial (policy logic only) | — | **No** | No |
| Accessibility (VoiceOver, keyboard, contrast, reduced motion) | Labels and keyboard paths in source | Yes (source) | Grep | Copy and policy only | — | **No** | No |
| Light, dark, multi-display | Source fix for one alert card per display (`AlertPlacementTests`, not run); not verified on a Mac | No | — | — | — | No | No |

Verification debt from Phase 1 is carried to the final gate, as the execution plan requires.

## 3. Release blockers

These block a release-readiness claim. They are listed in the order a team would clear them.

1. **Compilation.** Nothing has been compiled. Arena has no Swift toolchain. A compile error in any changed file would block the phase. Changed files are listed in `PHASE8_INTEGRATION_AUDIT.md` §9.
2. **Test execution.** No test has run. 214 Core test methods are authored; the count is not evidence that they pass.
3. **CI on the exact candidate SHA** (backlog S2). CI has not run on this branch. A run URL and SHA must be recorded.
4. **Final manual QA** (`PHASE2_MANUAL_QA.md`), including real alert behavior, notification actions, Apple sync, ICS import, and accessibility.
5. **Decisions with user-visible consequences.** Each needs an explicit decision and is not silently changed:
   - Latent Dismiss archive path (P5-8). Remove or keep.
   - Encryption at rest (P5-10). Not implemented; requires a reviewed migration and recovery design.
   - Planned-duration fallback for legacy records (affects the Phase 7 suggestion). Disclose, mark, or exclude.
   - History deletion does not remove related activity-log events (P8-6).
   - Reset does not remove Apple items (whether it should).
   - Default alert intensity, default quiet-start, quiet-start duration, integration defaults (Phase 4).
   - Metric definitions approval (P5-7) and Phase 7 thresholds.
   - Backup cap value (5, provisional).
6. **Signing and notarization** (backlog S4). Not addressed in this phase.
7. **Phase 6 real-world validation** (final evidence gate, by design after 7 and 8).

## 4. Known limitations to disclose at release

- Local state is plain JSON, not encrypted, not sandboxed, and carries no file-protection class. Titles, private reasons, and first steps are stored in that file. Permissions are umask-dependent. See `PHASE5_PRIVACY_RETENTION.md` §2.
- Apple Reminders notes contain the reminder UUID (`Created with SpacedOut [<UUID>]`).
- Activity-log entries are not removed when their history entry is deleted.
- Legacy history records without a planned duration use elapsed time as planned duration.
- Insights are descriptive and use provisional thresholds. They are not validated against real use.
- Notification Dismiss leaves the reminder queued (matches spec). The in-app archive path for Dismissed is not reachable from current controls.

## 5. Commands to run on macOS (later, in order)

These commands have not been run. Record the macOS version, Xcode version, the exact commit SHA, and the output for each.

1. **Toolchain.** `sw_vers`, `xcodebuild -version`, `swift --version`.
2. **Package build.** `make build` (runs `swift build`). Expect no errors. Record warnings.
3. **Full test suite.** `make test` (runs `swift test`). Record the total and the failures. Note any `XCTExpectFailure` wrappers that are still in place.
4. **Phase test groups** (to localize failures):
   - `swift test --filter Phase8IntegrationTests`
   - `swift test --filter Phase7AdaptiveInsightsTests`
   - `swift test --filter Phase5PrivacyTests`
   - `swift test --filter Phase4PresentationTests`
   - `swift test --filter Phase4IntegrationTests`
   - `swift test --filter AlertPreferenceMigrationTests`
   - `swift test --filter TimerAdjustmentUndoTests`
   - `swift test --filter ReminderPresentationTests`
   - `swift test --filter TimerEngineTests` (includes B9–B11, the S1 definitional test, and the wrapped S1 test that remains until CI passes)
   - `swift test --filter PersistenceTests`
   - `swift test --filter ICSExporterTests`
5. **Project generation (if the Xcode project is used).** `make xcode` (requires `xcodegen`). Build the generated project and record any warnings.
6. **Formatting and lint, if configured.** `swiftformat --lint .` and `swiftlint`. Neither configuration file is present in the repository root listing, so record "not configured" unless a config is added.
7. **App bundle.** `make app`. Then `make dmg` only after signing decisions are made (S4).
8. **CI.** After an authorized push, record the workflow run URL and the SHA for `Swift CI / Build and test (macOS 15)`. Pass only if `swift build` and `swift test` both succeed on that SHA.
9. **Runtime checks** (each one recorded with evidence):
   - Launch the app. Confirm `~/Library/Application Support/SpacedOut/state.json` exists, then check its permissions with `stat -f %Lp`. Record the result.
   - Put a damaged `state.json` in place. Launch. Confirm one `state.corrupt.<epoch>.json` backup appears. Relaunch several times. Confirm the count does not grow past five and identical damage adds nothing.
   - Reset Everything. Confirm owned `state.corrupt.*` backups are removed and unrelated files in the folder are untouched.
   - Create a reminder with a private reason and a first step. Export ICS and the activity log, with and without titles. Confirm neither value appears in any export.
   - Rename a reminder. Export the activity log with titles omitted. Confirm neither title appears in the file.
   - Import the ICS file into Calendar. Confirm skipped entries show `[Skipped]` and not `[Dismissed]`.
   - Apple sync: confirm the title, due date, and notes line appear in Reminders and Calendar. Confirm no private reason or first step appears there.
   - Notifications: test each action (Complete, Skip, Not now, Start two minutes) and the system Dismiss. Confirm the system Dismiss leaves the reminder queued.
   - Full-screen alert and widget: confirm the Gentle fallback opens the widget when a banner cannot be delivered.
10. **Accessibility and display.** VoiceOver through the Today, Timer, Alerts, Insights, and Settings surfaces. Full keyboard operation. Light and dark mode. Reduce transparency, increase contrast, reduce motion. Multi-display placement of the widget.
11. **Manual QA checklist.** Work through every pending section in `PHASE2_MANUAL_QA.md`, including the Phase 7 and Phase 8 sections, and record pass or fail with evidence.

## 6. Exit criteria for a release-readiness claim

All of the following must hold, each with a recorded artifact:

- Steps 2, 3, and 8 of §5 succeed on the exact candidate SHA.
- Each blocker in §3 is either cleared or explicitly accepted by the user.
- Manual QA (§5 step 11) is recorded as passed, or each failure has an accepted disposition.
- The Phase 6 gate has run after Phases 7 and 8 are stable.

Until then, the status is "source implemented, not verified."
