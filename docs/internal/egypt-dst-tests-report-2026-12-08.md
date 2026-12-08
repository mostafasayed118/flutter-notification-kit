# Egypt DST tests report, 2026-12-08

Branch: `test/egypt-dst-2026-12-08`, created from `master` at
`16bbc88cfa3313923220a899620e027dac6f0d20`.

Change: 4 new tests appended to `test/core/notification_schedule_time_test.dart`;
the 2 existing tests are unchanged. The ambiguous repeated-hour test now expects
the second occurrence. One comment line was added to the `toZonedWallClock` doc
comment in `lib/src/core/notification_schedule_time.dart`; no behavior change.
No `pubspec.yaml` change. The `timezone` package version is 0.11.2.

## Corrected repeated-hour expectation

`toZonedWallClock(DateTime(2026, 10, 29, 23, 30), Africa/Cairo)`:

| Field | Value |
| --- | --- |
| timeZoneOffset | +02:00 (`2:00:00.000000`) |
| UTC | `2026-10-29T21:30:00.000Z` |
| local hour and minute | 23:30 |

This is the second occurrence (the post-transition offset), which is what the
timezone package resolves for an ambiguous wall-clock time. The earlier 5/6
result came from the old first-occurrence expectation.

## Focused test result

Command: `flutter test test/core/notification_schedule_time_test.dart`

Result: PASS, 6/6.

## Full package suite

Command: `flutter test --coverage`

Result: PASS, 121 tests passed. Coverage: 429 of 472 lines hit, 90.89 percent.

## Full example suite

Command: `flutter test` in `example/`

Result: PASS, 33 tests passed.

## State

The test file and the doc comment are modified, and this report is part of the change. Branch test/egypt-dst-2026-12-08, open as draft PR #7. Merge decision pending at the time this report was written.
