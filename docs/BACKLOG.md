# Backlog

## S2 — Continuous integration runner availability

- **Status:** in progress
- **Finding:** `macos-14` runner jobs were cancelled before scheduling in three observed runs; the cause is unknown. `macos-15` and `macos-latest` scheduled and completed their diagnostic probe jobs normally.
- **Current configuration:** CI uses `macos-15` for the Swift build and test job.
- **Verification status:** pending a completed `swift build` and `swift test` run on CI.
- **Follow-up:** retain the `macos-14` cancellation as an open question. Do not infer whether it is capacity, policy, or an intermittent runner issue from the available evidence.
