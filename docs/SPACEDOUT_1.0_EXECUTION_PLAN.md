# SpacedOut 1.0 — Execution Plan

**Purpose:** make Arena the primary implementation and automated-verification environment, while reserving real macOS interaction checks for one consolidated final QA gate. This plan distinguishes implementation progress from verified readiness.

**Current working state:** branch `arena/2fe128d1-spacedout`; Phase 2 is a frozen, source-reviewed, unverified local candidate. Do not add features to it; change it only to correct a reviewed defect or a newly discovered blocker. No commit, push, merge, or release is authorized by this plan. The three planning documents `NEXT_CYCLE_BASELINE.md`, `PRODUCT_EXPERIENCE_SPEC.md`, and `VISUAL_DIRECTIONS.md` are protected inputs and must remain unchanged unless separately authorized.

## Operating rules

1. Work proceeds on the current Arena branch only. Do not commit, push, merge, publish, or release without explicit authorization.
2. Preserve Phase 1 fixes and unrelated expected-failure wrappers. An expected failure is not a passing regression; remove a wrapper only after the underlying test passes in macOS CI and the change is in scope.
3. Avoid unrelated refactors and dependencies. Keep Phase 3+ work out of Phase 2.
4. Maintain one consolidated manual QA checklist. Do not require per-phase hands-on Mac testing; perform it at the final gate when the candidate can be transferred to a Mac.
5. Use these evidence labels consistently: **implemented**, **source-reviewed**, **static checks passed**, **CI build/test passed** (with run and SHA), **manual QA passed** (with environment and evidence), **blocked**, or **open**. Never infer runtime behavior from source review.
6. Every Arena handoff reports exact changed files, tests added, checks actually executed, unresolved risks, current phase status, and whether the result is only source-reviewed or verified. No vague completion claims.

## Phase completion package — required for every phase

A phase can be marked complete only when its package contains:

- Approved scope and explicit acceptance criteria, including preserved data/settings and compatibility behavior.
- Implementation changes and a file-level summary.
- Focused deterministic unit/integration regressions plus relevant existing regression coverage.
- Static analysis/format checks where configured; exact commands and results.
- A macOS CI build and full test result on the exact candidate commit (workflow run URL/ID and SHA). If unavailable, mark the phase **implemented/source-reviewed but unverified**, not complete.
- Updated technical documentation, `docs/BACKLOG.md`, and this roadmap when status/scope changes.
- A test inventory, known limitations, unresolved risks, and any expected failures retained.
- Manual QA entries maintained in `docs/PHASE2_MANUAL_QA.md` (consolidated; execution deferred to the final gate).

## Verification infrastructure

- `.github/workflows/test.yml` already defines a `macos-15` GitHub Actions job that reports macOS/Xcode/Swift versions and runs `swift build` and `swift test` on push, pull request, and manual dispatch.
- This workflow cannot see uncommitted Arena changes. A fresh result for a candidate requires an authorized GitHub-visible ref/commit; do not publish it without explicit authorization.
- **CI authorization gate:** moving a candidate to a GitHub-visible ref, creating/updating a PR, or dispatching CI against a published ref requires explicit user authorization. Never commit, push, merge, release, or publish automatically. Before authorization, record the CI result as **blocked pending an authorized ref**, not as failed or passed.
- Keep verification categories separate: Arena source review; Arena static checks; GitHub macOS CI tied to an exact SHA; and final real-device/manual QA. One category cannot substitute for another.
- Keep `macos-15` as the primary runner. Record runner/toolchain details and exact commit for every claimed result. Track runner availability separately from product defects.
- Assess whether a supported AppKit/UI test target can be added without destabilizing the Swift package. Only add it when it can run reliably in the macOS CI environment; do not treat it as a substitute for accessibility, EventKit permission, display, or real desktop interaction QA.
- Arena-only gates before macOS CI: source review, deterministic test design, diff checks, test/source inventory, documentation and patch consistency. `git diff --check` is not compilation evidence.

## Roadmap and gates

**Execution order:** Phases 0 → 1 → 2 → 3 → 4 → 5 → 7 → 8 → final Phase 6 evidence gate. Phase 6 keeps its project label but is intentionally scheduled last so real-world observation does not halt implementation; Phase 7 uses synthetic data without claiming empirical validation.

| Phase | Scope and deliverables | Current status / exit gate |
|---|---|---|
| **0 — Foundation** | Swift package, regression infrastructure, repository hygiene, macOS Actions build/test workflow. | **Foundation present.** The macOS 15 workflow exists. Each new candidate still needs its own CI run; old green runs do not verify uncommitted work. |
| **1 — Correctness** | B1/B2 locale/date parsing; timer pause/resume and lifecycle; external rescheduling/reconciliation; B3/B4/B8/B9 regressions; B10/B11 source fixes and deterministic regressions; beta-channel audit. | **Implementation audit source-reviewed; verification outstanding.** B9 far-future target edits are now clamped as well as creation; B10/B11 have local fixes and deterministic regressions. `git diff --check` and shell syntax checks pass; Swift build/tests cannot run in this environment. Run full suite on macOS and close issues only when regressions pass. Preserve unrelated expected-failure wrappers. |
| **2 — Honest outcomes and alerts** | Distinct Completed/Skipped/Dismissed outcomes; Snooze; queue and sync safety; non-blocking native notifications/widget; keyboard guard; event-timing fields and schema v4 migration. | **Source-reviewed candidate, not verified.** Run full CI on exact candidate SHA. Resolve any failures before phase completion. Defer notification/AppKit/accessibility checks to final QA. |
| **3 — UX research and design system** | Approve product experience, visual language, interaction flows, accessibility criteria and common design tokens using the protected specifications as inputs. | **Working design system established (source-reviewed).** See `DESIGN_SYSTEM.md`: provisional Direction A base with Direction C timer hierarchy, shared state and action vocabulary, and open decisions U1–U6. User evaluation of `VISUAL_DIRECTIONS.md` is still required before the direction is final. Protected docs unchanged. |
| **4 — Interface redesign** | Redesign and integrate all six surfaces: Today, Capture, Timer, Alerts, Insights, Settings. Define responsive, keyboard, VoiceOver, empty/loading/error and permission states. | **Implemented and source-reviewed; not compiled or verified.** U1–U5 implemented; U6 and U7 completed as source-reviewed (completion pass). The completion pass fixed integration defects: Gentle now opens the widget when a banner cannot be delivered; the `notificationStyle` overlap is resolved; a parser regression that blocked day words is corrected; hover-only controls and two icon-only labels are fixed. New Core tests (not run): 52 across four files (`Phase4IntegrationTests` 18). Open: Swift build and tests (no toolchain here), macOS CI on the exact candidate SHA, visual, VoiceOver, and keyboard review, Phase 5 metrics, and default decisions (alert intensity, watchdog, integrations). See `DESIGN_SYSTEM.md` §§6, 10, 11 and `BACKLOG.md` U1–U7. |
| **5 — Privacy and honest metrics** | Local-data disclosure and controls; privacy defaults; accurate, clearly defined starting metrics; migration/data-retention behavior. No metric may imply observed behavior that was not recorded. | **Implemented and source-reviewed; not compiled or verified.** Data inventory and data flow (`PHASE5_DATA_INVENTORY.md`); privacy and retention spec (`PHASE5_PRIVACY_RETENTION.md`); metric definitions (`PHASE5_METRICS.md`). Retention setting (default keep forever); export title review; Reset Everything removes damaged-file backups; ICS skipped entries labelled Skipped; lenient decode for partial records; Recorded minutes labelled as clock time, summed in whole seconds, with focus not recorded; S1 definition in source; the wrapped S1 test stays until macOS CI passes on the definitional test. New Core tests (not run): `Phase5PrivacyTests`, the S1 definitional test, and `AlertPlacementTests` (multi-display alert regression, BACKLOG MD-1). Open: Swift build and tests (no toolchain here); macOS CI on the exact candidate SHA; approval of metric definitions and retention defaults; the Dismiss outcome conflict with the spec (P5-8); whether reset should remove Apple items; encryption at rest; runtime check of EventKit read-back. See `BACKLOG.md` P5-1 to P5-10. |
| **7 — Adaptive insights** | Implement read-only personalization and recommendations using deterministic synthetic datasets and automated tests; never write to reminders/settings without explicit user action. | **Implemented and source-reviewed; unverified; not complete.** Pure read-only calculation in `AdaptiveInsights.swift`, a read-only engine wrapper, and a collapsed Insights disclosure that separates Recorded facts from Suggestions. Tests: `Phase7AdaptiveInsightsTests` (34 synthetic; not compiled or run). No macOS CI, no manual QA. Thresholds are provisional. Synthetic data validates logic and edge cases only; it does not establish real-world usefulness. Open: approval of thresholds, the Not now first-action semantics (P7-4), and whether the default-duration suggestion stays (P7-5). See `PHASE7_ADAPTIVE_INSIGHTS.md`. |
| **8 — Integration, recommendations and release preparation** | Cross-feature integration/regression pass, optional recommendations, trust/distribution work, packaging/signing/notarization, release docs, rollback/support checklist and release-candidate preparation. | **Implemented and source-reviewed; unverified; not release-ready.** Integration audit in `PHASE8_INTEGRATION_AUDIT.md` (matrix, cross-phase checks, defects fixed, decisions). Bounded damaged-file backups (newest 5, provisional); edit-log text no longer records titles, with historical entries redacted on export; one outcome label source; Phase 7 response wording names Not now; 17 integration tests (not run). Corrected documentation: the notification Dismiss path leaves the reminder queued, and the archive path is latent. Release status and the verification plan are in `RELEASE_READINESS.md`. Nothing is compiled, run, or released. |
| **6 — Real-world validation (final evidence gate)** | After Phases 7–8 implementation is stable, collect approximately 30 real reminder/alert experiences across ordinary use, including snoozes, skips, starts, restarts and notification settings; record defects without collecting unnecessary personal task content. | **Pending and cannot be simulated into completion.** This is the final empirical evidence gate, not a prerequisite to implementing Phase 7 or Phase 8. Track counts, environment, failures and remediation; feed findings back into affected tests and repeat them. |

## Phase 2 current candidate — facts and remaining gates

- B5/B6/B7 implementation is in the local diff and source-reviewed; this is not a CI-verified claim.
- Schema v4 and additive optional event fields have regression coverage in source; actual test execution and file-backed macOS upgrade verification remain pending.
- Notification request tracking is process-local, uses per-attempt tokens, and does not claim exactly-once display. Notification center actions, permissions, retry/error handling, and menu-bar/widget availability require macOS runtime verification.
- All ordinary reminder presentations use notification banners and the widget/menu-bar surface; the explicit keyboard-guard preview remains a separate preview path. AppKit focus, Spaces, display, mouse and VoiceOver behavior are unverified.
- Preserve the S1 expected-failure wrapper and all unrelated Phase 1 coverage. No Phase 3 metric/privacy behavior, adaptive insights, recommendations, or unrelated parser changes are part of this Phase 2 candidate.

## Consolidated final manual QA gate

Maintain one checklist in `docs/PHASE2_MANUAL_QA.md`, expanding it as later phases add features. Execute it once the feature set is stable and a macOS candidate is available. It must cover:

- Native notifications, permissions/denial, actions, dismissal, duplicate/restart submission and ordering.
- EventKit/Apple Reminders and Calendar create/update/complete/skip/reconciliation behavior.
- Full timer lifecycle, simultaneous due reminders, Snooze/Skip, Starting pause/resume, process restart, sleep/wake and watchdog recovery.
- AppKit floating windows, menu-bar popovers, focus, Spaces, mouse interaction and display connect/disconnect.
- Keyboard guard, repeats, modifiers, action mapping, VoiceOver and other accessibility navigation.
- All six redesigned product surfaces, responsive/empty/error/permission states and real-world consistency.
- Schema migrations, persistence, backup/restore, data deletion/export and privacy disclosures.
- Approximately 30 real alert experiences for Phase 6, plus release smoke/rollback checks.

For each item record pass/fail/not-run, macOS version, hardware/display setup where relevant, exact app build SHA, steps, evidence, defect reference and retest result. A checklist written but not executed is **pending QA**, not a pass.

## Release-readiness rule

SpacedOut 1.0 is ready only when all planned phases have completion packages, all required macOS CI jobs pass on the exact release candidate, no release-blocking defects remain, the 30-alert validation has actual recorded observations (not just a plan), and the consolidated manual QA gate is executed. Any defects found at the final gate return to implementation and affected CI/manual checks must be repeated. Until then use **candidate**, **implemented**, **source-reviewed**, or **unverified**—never **complete**, **ready**, or **verified** for work whose required evidence is missing.
