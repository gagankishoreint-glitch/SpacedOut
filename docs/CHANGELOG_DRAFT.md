# Changelog Draft

## Unreleased

- Quick-input slash dates now follow the system date order when ambiguous and resolve unambiguously when one number is greater than 12.
- Added characterization coverage for whole-input numeric durations and existing bare-hour/relative-word parsing behavior.
- Recorded the D2 bare-number rule and BUG-104 test time-zone dependency in the backlog.
- Bare `today` and `tomorrow` at the start or end of quick input now schedule at 09:00, while ambiguous trailing fragments remain title text.
- Logged BUG-105 for locale-dependent core date display formatting; no locale formatting behavior changed in this commit.
- Corrected relative-word matching so the start/end rule recognizes whitespace boundaries without treating literal backslash sequences as separators.
- Updated the B2 characterization rows for `today`, `tomorrow`, and `tmrw` to the newly implemented scheduling behavior.
- Bare `today` after 09:00 now uses the configured fallback duration and displays a “9:00 AM has passed” preview notice.
- Aligned bare-`today` test expectations with its parsed empty title after the relative date token is consumed; fallback duration and preview notice remain asserted.
- Added D2 regression coverage proving bare hours remain title text while colon and AM/PM forms continue to parse as clock times.
- Preserved the original B2 assertion lines byte-for-byte while removing only the expected-failure wrapper.
- Restored the complete original B2 assertion statements verbatim, including continuation-line indentation; only the XCTExpectFailure wrapper is removed.
- Removed the final wrapper-closing line from the B2 expected-failure test while retaining all four original assertion statements byte-for-byte.
