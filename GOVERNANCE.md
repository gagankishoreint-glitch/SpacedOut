# Project governance

SpacedOut is an independently maintained open-source project. The maintainer is responsible for product direction, release decisions, security triage, and merging changes.

## Decision-making

- Product decisions should be grounded in user needs, reproducible technical evidence, accessibility, privacy, and the project's documented scope.
- Public discussion is welcome. A proposal or discussion does not imply that implementation is accepted or scheduled.
- The maintainer makes the final decision on scope, priority, release readiness, and merge.
- Security reports are handled privately through the process in [SECURITY.md](SECURITY.md).

## Contribution workflow

1. Read [CONTRIBUTING.md](CONTRIBUTING.md) and the relevant product documentation.
2. Search open issues before proposing or starting work.
3. For substantial changes, discuss the approach in an issue first. Wait for maintainer confirmation before investing in a large implementation.
4. Work from a fork and submit a focused pull request against `main`.
5. Link the issue and explain the user-visible or technical problem being addressed.
6. Respond to review feedback with focused follow-up commits.

Opening an issue does not reserve work. A maintainer may assign or mark an issue as in progress when ownership is clear.

## Review capacity and contribution limits

Review capacity is limited. To keep the queue useful and fair:

- Prefer one issue and one independently reviewable change per pull request.
- Keep pull requests small. Split unrelated work and large refactors into separate proposals.
- As a default, keep one pull request awaiting maintainer review per contributor. Coordinate before opening another when the first is still under active review.
- Do not open duplicate, speculative, or bulk-generated pull requests.
- Do not repeatedly ping reviewers. If a pull request has had no maintainer response for 7 days, one concise follow-up is reasonable.
- A maintainer may pause new review intake, ask for a smaller diff, or close stale work when capacity is exceeded.

These are review-queue guidelines, not a judgement about contributor ability. They apply consistently and may be adjusted when a change is time-sensitive or a maintainer invites parallel work.

## Access and trust

- The repository is public; contributors should work through forks and pull requests.
- Do not request or expect write access to contribute.
- Maintainer review is required before changes are merged.
- Workflow runs from external forks may require manual approval. Maintainers inspect the proposed diff and workflow changes before approving execution.
- Do not add secrets, credentials, personal data, or private user state to commits, issues, logs, screenshots, or test fixtures.

## Review standards

A change is evaluated on correctness, scope, test quality, compatibility, accessibility, privacy, maintainability, and whether its claims match the evidence.

Automated review tools are advisory. They do not replace CI, maintainer review, manual macOS verification where required, or product/privacy decisions.

## Recognition

Contributions are recognized through the contributor's GitHub account and the repository's contribution history. No contributor should add an attribution line for a tool or person that did not author the change.
