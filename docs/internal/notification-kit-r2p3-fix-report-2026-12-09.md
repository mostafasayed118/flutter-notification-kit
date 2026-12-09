# R2-P3 Fix Report — PlatformException translation in show() and cancel()

Label: `R2P3_FIX_COMPLETE`
Date: 2026-12-09
Branch: `fix/notification-kit-r2p3-2026-12-09`
Scope: R2-P3 only. No other scope. P4/P5/P6 (pending senior/backend
decisions) and R2-P1/R2-P2 (premise/dependency items) untouched. No new
features. No changes to `codemagic.yaml` or `.github/workflows/ci.yml`.
Local commit only; no push, no PR, no merge, no deploy (commit hash
recorded in the closing chat report).

## Step 0 — HEAD and baseline (stop conditions checked, both passed)

- `git rev-parse HEAD` at branch creation: `7fab4f99e4507b29af40ac18e22b167ac825416a`
  — the Low-fix merge commit (Merge pull request #12). Not `afa0f59`, so
  the Low merge had happened and work proceeded.
- Baseline full suite (before any code change, at `7fab4f9…`):
  - Package: `+171: All tests passed!`
  - Coverage (same tool/mode/scope as CI: `flutter test --coverage`, lcov
    LF/LH summed): `Lines hit: 562/563 (99.82%)`
  - Example: `+37: All tests passed!`
  - These match the expected values exactly (171 passed, 562/563 =
    99.82%, example 37), so the mechanical-only baseline skip was not
    needed and was not used; the baseline was run in full.

Flutter version for all runs: 3.47.5 stable (matches CI pin).

## How schedule() translates PlatformException (read before fixing)

- Location (pre-fix master): `lib/src/core/local_notification_service.dart:233-244`,
  inside `schedule()`'s `_enqueueSchedule` task, wrapping only the
  `_plugin.zonedSchedule(...)` call:
  - `error.code == 'exact_alarms_not_permitted'` → kit-specific message
    `Exact alarms are not permitted on this device. Request the exact
    alarm permission before scheduling.`
  - any other code → `NotificationKitException('Scheduling failed with
    <code>: <message ?? unknown error>')`
- Kit exception type: `NotificationKitException`
  (`lib/src/core/notification_kit_exception.dart:2-11`, base exception with
  a human-readable `message`). The schedule-limit subtype
  `NotificationScheduleLimitException` is a separate path and is not used
  here.
- Documented path: README "Limits and caveats" (pre-fix lines 422-426)
  states scheduling failures surface as `NotificationKitException`;
  consumers catch that type (e.g. cubit at
  `lib/src/presentation/cubit/notifications_cubit.dart:114,121`, demo page
  `on NotificationKitException`). Schedule's dartdoc did not itself state
  the exception; the README statement was the documented contract.
- Pre-fix `show()` (`:176-187`) and `cancel()` (`:255-258`) had no
  `try/catch`, so a plugin `PlatformException` leaked raw past this path.

Decision on exception type: `show()`/`cancel()` use the same
`NotificationKitException` and the same message shape as schedule's generic
branch (`<Operation> failed with <code>: <message>`). No different type is
needed: the documented path for operations is `NotificationKitException`,
and neither operation has a schedule-specific code (the
`exact_alarms_not_permitted` special case is zonedSchedule-only and was not
copied).

## Reproduce first

Fake harness: `_FakePlugin` in
`test/core/local_notification_service_test.dart` gained `showError` /
`cancelError` fields and `show`/`cancel` channel cases mirroring the
existing `zonedScheduleError` pattern (:57-58 fields, case handling at the
top of the switch).

New tests (names verbatim) and before/after results:

| Test | Before fix | After fix |
|---|---|---|
| `show translates unrelated platform errors to a kit error` (`:557`) | FAIL — threw raw `PlatformException(boom/kaput)`, matcher: "which is not an instance of 'NotificationKitException'" | PASS — `NotificationKitException`, message contains `boom` and `kaput` |
| `cancel and pending translates unrelated platform errors to a kit error` (`:887`) | FAIL — same leak | PASS — same assertions |
| `show propagates non-platform errors unchanged` (`:578`) | PASS (propagated `StateError` before, as required) | PASS (still propagates `StateError`) |
| `cancel and pending propagates non-platform errors unchanged` (`:908`) | PASS | PASS |

Before-fix focused run of the service test file (verbatim tail):

```
00:00 +46 -2: Some tests failed.
Failing tests:
  …/local_notification_service_test.dart: cancel and pending translates unrelated platform errors to a kit error
  …/local_notification_service_test.dart: show translates unrelated platform errors to a kit error
```

Plus an initial harness finding, recorded for honesty: the first version of
the non-platform tests threw `StateError` from the mock method-channel
handler, and the test messenger re-encoded it as
`PlatformException(error, Bad state: nope, null, null)` — so those two
tests "failed" for a harness reason, not a service reason (`+31 -4` with
both translation tests). The non-platform edge tests were therefore moved
to stub at the platform layer instead: `_ThrowingAndroidPlugin`
(`test/core/local_notification_service_test.dart:131`, extends
`AndroidFlutterLocalNotificationsPlugin`, overrides `show`/`cancel` to
throw a configured error before delegating to `super`). At that layer a
`StateError` reaches the service unwrapped, which is the boundary the
requirement is about ("must still propagate as before"). After this
harness correction the before-fix run was exactly `+46 -2` above.

Successful-path regression coverage already existed and stayed green:
`show initializes lazily and forwards the notification` and
`cancel and pending cancels one notification`.

## Fix

Only `show()` and `cancel()` changed; the catch is `on PlatformException`
only, so non-platform errors propagate untouched. No signature changes.

`lib/src/core/local_notification_service.dart`:

- `show()` implementation catch at `:194-199`:
  `on PlatformException catch (error)` →
  `NotificationKitException('Showing failed with ${error.code}: ${error.message ?? 'unknown error'}')`
- `cancel()` implementation catch at `:272-277`:
  `on PlatformException catch (error)` →
  `NotificationKitException('Canceling failed with ${error.code}: ${error.message ?? 'unknown error'}')`

Dartdoc (interface `LocalNotificationService`):

- `show` (`:51-52`): added
  `Throws a [NotificationKitException] when the platform fails to show the notification.`
- `cancel` (`:63-64`): added
  `Throws a [NotificationKitException] when the platform fails to cancel the notification.`

README (`README.md`):

- Section 4 "Show a notification" (`:149-151`), after:
  `If the platform fails to show the notification, show() throws a NotificationKitException (Showing failed with <code>: <message>), the same platform-error translation schedule() applies.`
- "Limits and caveats" (`:432-436`), after the exact-alarm paragraph:
  `show() and cancel() platform failures are translated the same way: a platform error surfaces as a NotificationKitException (Showing failed with <code>: <message> / Canceling failed with <code>: <message>) instead of leaking the raw platform exception past the kit exception path.`

Before lines (for the quote requirement):

- Dartdoc before: `/// Shows a notification immediately.` / `/// [badgeNumber] updates the iOS app icon badge when provided.` and `/// Cancels a pending or displayed notification.` — neither stated any exception.
- README before (Show section): "`badgeNumber` updates the iOS app icon badge. Omit it when the app does not use badges. … across restarts." — no exception statement. Limits paragraph before ended at "ask for the permission first." with no show/cancel sentence.
- Schedule documentation matched against: README pre-fix `:422-426` ("scheduling fails with a `NotificationKitException` and nothing is scheduled") and `:173-174` ("A time in the past throws `NotificationKitException`").

## Test runs

Scoped runs during work (the brief's stated standard):

- Focused: service test file — before fix `+46 -2` (above), after fix:
  `00:00 +48: All tests passed!`
- Bidirectional shared-code trigger: `LocalNotificationService` is the
  shared seam (presentation cubit catches `NotificationKitException`);
  the focused set was therefore expanded beyond `test/core/` (no
  `test/app/` exists in this repo) to include `test/presentation/`:
  `00:00 +83: All tests passed!` (core + presentation), before the final
  full run.

One full suite after the last code change:

- Package `flutter test --coverage`:
  `00:03 +175: All tests passed!`
  Coverage: `Lines hit: 570/571 (99.82%)` — floor held; the 8 new lib
  lines (both catch blocks) are all hit by the new tests. Baseline was
  562/563; final is 570/571 (same percentage, no drop).
- Example `flutter test`: `00:04 +37: All tests passed!` (unchanged).

Analyzer / format (verbatim tails):

- Package `flutter analyze`: `No issues found! (ran in 24.5s)` (focused
  stage); example `flutter analyze`: `No issues found! (ran in 9.2s)`.
- Package `dart format --set-exit-if-changed lib test`:
  `Formatted 40 files (0 changed)`, exit 0.
- Example format: `Formatted 15 files (0 changed)`, exit 0.

CI is not run by this task (local only); the pushed-branch CI remains the
backstop if/when the owner chooses to push.

## Files changed

| File | Change |
|---|---|
| `lib/src/core/local_notification_service.dart` | `show()` PlatformException→`NotificationKitException` (`:194-199`); `cancel()` same (`:272-277`); dartdoc for both (`:51-52`, `:63-64`) |
| `test/core/local_notification_service_test.dart` | `showError`/`cancelError` fake fields + channel cases; 2 translation tests (`:557`, `:887`); 2 non-platform propagation tests (`:578`, `:908`); `_ThrowingAndroidPlugin` platform stub (`:131`) |
| `README.md` | Show-section exception sentence (`:149-151`); Limits show/cancel translation sentence (`:432-436`) |

Plus this report. No changes to `codemagic.yaml`, `.github/workflows/ci.yml`,
example code, or pubspecs. `cancelAll()` was deliberately not touched (out
of the stated `show()`/`cancel()` scope).

## Deviations

- The non-platform edge tests initially used the mock method channel and
  were invalidated by messenger wrapping (documented above); they now stub
  the Android platform layer. No deviation from the requirement itself.
- No device work was done, per the brief; verification is unit-test only.
- Baseline-skip conditions were not invoked (full baseline was run and
  matched).
