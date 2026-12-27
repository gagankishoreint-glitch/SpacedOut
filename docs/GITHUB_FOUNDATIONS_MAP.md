# GitHub Foundations coverage in SpacedOut

This document maps the repository's collaboration and maintenance practices to the published GitHub Foundations exam domains. It is a project-maintenance checklist, not a claim of certification or a complete implementation of every GitHub product.

Reference: [GitHub Foundations exam outline](https://learn.github.com/certification/GHF) and [GH-900 study guide](https://learn.microsoft.com/en-us/credentials/certifications/resources/study-guides/gh-900).

## Domain mapping

| GitHub Foundations area | Relevant SpacedOut files or features | Current position |
|---|---|---|
| Git and GitHub basics | Git branches, commits, GitHub Flow, Markdown in issues and pull requests | Used through the contribution workflow; contributor guidance is in CONTRIBUTING.md and GOVERNANCE.md. |
| Repository management | README.md, LICENSE, CONTRIBUTING.md, CODE_OF_CONDUCT.md, SECURITY.md, CODEOWNERS | Present. CODEOWNERS currently assigns repository-wide ownership to the maintainer. |
| Collaboration | Issues, issue forms, pull requests, PR template, Discussions, labels | Issue forms and PR template are present; research feedback form and support routing are included. |
| Modern development practices | GitHub Actions, Dependabot, CodeRabbit, Swift Package Manager | Swift CI and Pages workflows, Dependabot for Actions, and repository-level CodeRabbit guidance are configured. |
| Project management | Issues, labels, milestones, project boards, backlog | Issues and labels are used; milestone and Projects board workflows remain maintainer configuration choices. |
| Privacy, security, administration | SECURITY.md, CODEOWNERS, workflow permissions, fork workflow approval, branch rules | Repository policy files exist. Admin-level branch rules and workflow approval settings must be checked in GitHub Settings. |
| GitHub community | Public repository, forks, Discussions, contribution guide, Code of Conduct | Public contribution path is documented. Sponsorship and community programs are optional and are not required for this app. |

## Files that apply to this repository

### Present before this maintenance update

- `README.md` — project overview, installation, usage, roadmap.
- `LICENSE` — MIT license.
- `CONTRIBUTING.md` — build, test, and contribution instructions.
- `CODE_OF_CONDUCT.md` — participation expectations and enforcement.
- `SECURITY.md` — private vulnerability reporting and known security considerations.
- `.github/CODEOWNERS` — ownership and review routing.
- `.github/ISSUE_TEMPLATE/` — bug and feature issue forms.
- `.github/PULL_REQUEST_TEMPLATE.md` — pull request checklist.
- `.github/workflows/` — CI and Pages automation.
- `.github/dependabot.yml` — dependency update configuration.
- `CHANGELOG.md` — user-visible change history.

### Added or strengthened in this maintenance branch

- `GOVERNANCE.md` — maintainer decision-making, contribution limits, review capacity, and access expectations.
- `SUPPORT.md` — where to ask questions, report bugs, submit product feedback, and report vulnerabilities.
- `.coderabbit.yaml` — low-noise, Swift- and privacy-aware automated review guidance.
- `.github/ISSUE_TEMPLATE/research_feedback.yml` — optional, public-safe product feedback form.
- Expanded contribution and pull request checklists.

## Deliberately not added

Not every GitHub feature should become a repository file.

- `FUNDING.yml`: only add this when the project has a real sponsorship destination.
- `CITATION.cff`: useful if the project needs a formal software citation; not currently required for this app.
- Dev container configuration: the app depends on macOS frameworks and system integrations, so a Linux Codespace would not provide a representative build environment.
- GitHub Pages documentation site: the repository already has a Pages workflow; expanding the site should be driven by documentation needs.
- Organization teams and enterprise policies: this is a maintainer-owned public repository, not an organization with a team structure.

## Settings that cannot be enforced by files alone

The maintainer should review these settings under GitHub repository Settings:

1. Require approval for workflow runs from all external contributors, if the goal is manual inspection before any outside fork workflow runs.
2. Protect `main` against force pushes and deletion.
3. Require the Swift CI workflow to pass before merging.
4. Keep repository permissions at least privilege; contributors should use forks rather than receive write access.
5. Do not require code-owner approval if the only code owner is also the sole maintainer and that would prevent the maintainer's own pull requests from being approved.
6. Review Actions permissions and third-party action changes periodically.

The exact availability of rulesets and required-check settings depends on repository plan and settings. A file in the repository cannot switch these controls on by itself.
