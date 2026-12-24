# Security Policy

## Supported versions

Only the latest published release is supported with security fixes. The current repository also contains unreleased candidate work; do not assume it is supported or release-ready.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting for this repository. If that option is unavailable, contact the maintainer through the GitHub profile. Do not open a public issue containing exploit details or private user data.

Reports are reviewed on a best-effort basis. No response-time or remediation-time service level is promised. Please include affected version, macOS version, impact, and minimal reproduction details where safe.

## Scope and known considerations

- Reminder state is stored as plaintext JSON in the user's Application Support directory. The repository documents that it is not encrypted and does not set file permissions or file-protection attributes.
- The optional watchdog creates a per-user LaunchAgent under `~/Library/LaunchAgents` while enabled.
- Apple Reminders and Calendar access uses EventKit and requires the corresponding macOS permission.
- Published builds are currently described as not notarized in the README. Verify the exact release before relying on a distribution security claim.

These notes describe repository behavior and known limitations; they are not a security audit.
