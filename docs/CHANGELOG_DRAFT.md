# Changelog Draft

## Unreleased

- Quick-input slash dates now follow the system date order when ambiguous and resolve unambiguously when one number is greater than 12.
- Added characterization coverage for whole-input numeric durations and existing bare-hour/relative-word parsing behavior.
- Recorded the D2 bare-number rule and BUG-104 test time-zone dependency in the backlog.
- Bare `today` and `tomorrow` at the start or end of quick input now schedule at 09:00, while ambiguous trailing fragments remain title text.
- Logged BUG-105 for locale-dependent core date display formatting; no locale formatting behavior changed in this commit.
