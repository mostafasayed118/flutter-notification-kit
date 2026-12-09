# Notification kit full recheck fix report, 2026-12-09

Branch: `fix/notification-kit-full-recheck-2026-12-09` from master `faf99ebabb2f081d8ffa8676ad87b5469f6b2af3`
Code commit: `4516b0687235946490ce8aded009cd3397897d75` (this report is a following docs-only commit on the same branch)
Scope: corrected Phase 2 list only — 2 High (P2, P3) fixed first, then 8 Medium (P1, P4–P10) in order. The 10 Low items (P11–P20) were not fixed and are listed as deferred in Remaining work. No push, no PR, no merge, no deploy. No changes to `codemagic.yaml` or `.github/workflows/ci.yml`. The audit branch, the recheck report file, and master were not modified.

Existing failure path (identified from the recheck report, sections 1.8 and Phase 2 P2/P3, before fixing P2/P3): `show()` and `schedule()` surface failures as thrown package exceptions — `NotificationKitException` (including the translated exact-alarm error at `local_notification_service.dart:214-222` pre-fix) and `NotificationScheduleLimitException` for the iOS pending limit (`:193-197` pre-fix). All P2/P3 fixes reuse exactly this mechanism. No second error channel was introduced, and `STOPPED_AT_MISSING_FAILURE_PATH` did not fire.

Device record at session start: `adb devices -l` output was only `List of devices attached` (no devices). The Infinix X6882 (Android 14, serial `13372704AR007777`) was not connected at session start, so every device check below is recorded as NEEDS DEVICE and no substitute device was used. No keyevents were sent.

## Step 0: report extraction and baseline

- `git rev-parse --verify audit/notification-kit-full-recheck-2026-12-08` -> `9c227b831ca3566073533d893914de52ed8df719` (exit 0). The branch exists locally.
- Report read with `git show audit/notification-kit-full-recheck-2026-12-08:docs/internal/notification-kit-full-recheck-report-2026-12-08.md` (278 lines). The full Phase 2 list was extracted from that output, including all 10 Low items P11–P20 with identifiers and descriptions. `STOPPED_AT_MISSING_REPORT` did not fire.
- Baseline-skip demonstration (rule 3): master verified (`git checkout master`, HEAD `faf99ebabb2f081d8ffa8676ad87b5469f6b2af3`, commit timestamp `2026-12-08T23:05:48+02:00`, `git status --porcelain` empty). Probe of the shown report for `FULL_SUITE: PASS` and `REVIEW: ACCEPT` returned no matching lines, so skip checks 3 and 5 fail. The skip was not taken; the Step 0 baseline full run was mandatory and was run at `faf99eb`:
  - Package `flutter test --coverage`: 135 passed, coverage 481/527 lines (91.27%). Matches the expected baseline exactly; no delta.
  - Example `flutter test`: 37 passed.

## Fix results per item

Reproduction evidence for code fixes (pre-fix focused run of `test/core/notification_schedule_policy_test.dart`, `test/core/local_notification_service_test.dart`, `test/presentation/notifications_cubit_test.dart`, `test/data/notification_repository_impl_test.dart`, `test/data/hive_notification_local_data_source_test.dart`): 80 passed, 6 failed — `blocks Android scheduling at the 500 pending alarm limit`, `show rejects showing when the permission is denied`, `schedule rejects scheduling when the permission is denied`, `schedule rejects scheduling when the permission is permanently denied`, `schedule translates unrelated platform errors to a kit error`, `a slower earlier load does not overwrite a later load`. A second pre-fix run adding the injectable-cap tests failed to compile with `Member not found: 'NotificationSchedulePolicy.forTesting'`, as expected before the fix.

### P2 (High) — uncaught schedule errors + unenforced 500 pending-alarm cap: FIXED

- (a) Uncaught schedule errors. Reproduction: pre-fix `schedule()` rethrew every non-exact `PlatformException` raw (`local_notification_service.dart` pre-fix `:214-222`); the renamed regression test `schedule translates unrelated platform errors to a kit error` failed pre-fix. Fix: the `PlatformException` catch in `schedule()` now translates every code to `NotificationKitException` through the existing failure path — `exact_alarms_not_permitted` keeps its specific message, other codes throw `NotificationKitException('Scheduling failed with <code>: <message>')`. The pre-existing test that pinned the old rethrow behaviour was updated to the new expectation. No signature change.
- (b) 500 pending-alarm cap. Reproduction: pre-fix `NotificationSchedulePolicy.canSchedule` returned true for every non-iOS pending count (report Phase 2 P2; policy test at the limit failed pre-fix). Fix: non-iOS scheduling is now capped at 500 pending alarms (`pendingCount < 500` required). Production default is 500 (`_maxPendingAndroid = 500` in the primary constructor). An over-limit `schedule()` call throws `NotificationScheduleLimitException` through the same existing failure path as the iOS limit, before any plugin call; already-scheduled alarms are never cancelled and nothing is silently dropped. Injectable mechanism (tests only): `@visibleForTesting NotificationSchedulePolicy.forTesting({maxPendingIOS, maxPendingAndroid})` named constructor with production defaults (64 / 500) and the same positive-value validation. No existing public constructor or method signature was changed (`canSchedule` and the primary constructor keep their signatures; the cap is enforced inside the existing `canSchedule` non-iOS branch; the service message for the Android branch is `Android pending alarm limit reached. Cancel one before scheduling another.`). Note: the cap applies to the non-iOS branch of the existing policy API, which is the Android path in `schedule()` (macOS shares that branch at the same 500 value; the audit finding and README concern Android/Samsung).
- Regression tests: policy level `blocks Android scheduling at the 500 pending alarm limit`, `allows Android scheduling below the 500 pending alarm limit`, `supports a custom Android pending limit for tests`, `rejects an invalid Android pending limit for tests` (the existing `does not apply the iOS limit on Android` policy test now uses 64 pending, still proving the iOS limit does not apply below the Android cap); service level `schedule enforces the Android pending alarm limit` (policy injected with `forTesting(maxPendingAndroid: 2)`, 2 pending -> `NotificationScheduleLimitException`, `zonedSchedule` never called).
- Public-surface test: `test/core/public_surface_test.dart` (`exported symbols are unchanged`) reads `lib/flutter_notification_kit.dart` and asserts the exact sorted list of 23 exports. Result: passed pre-fix and post-fix (1/1), proving the `@visibleForTesting` path added no exported symbols.

### P3 (High) — no permission gate in show()/schedule(): FIXED

- Reproduction: pre-fix `show()` (`local_notification_service.dart:165-175`) and `schedule()` (`:177-223`) never consulted permission; the three new denied tests failed pre-fix (plugin `show`/`zonedSchedule` were called despite `denied`/`permanentlyDenied` status).
- Fix: both methods now call a private `_requirePermissionGranted(...)` gate after initialization/lazy-init and before any plugin show/schedule call. When `permissionStatus()` is not `granted` (denied, permanently denied, or not yet requested — the status API returns `denied` when no grant exists, so not-determined is treated as denied and reuses the denied path; no new reason code was invented), the call throws `NotificationKitException('Notification permission is not granted. Grant permission before showing/scheduling notifications.')` through the existing failure path. Permission is never auto-requested inside `show()`/`schedule()`. No new public API. Existing tests needed no harness change: the fake permissions channel defaults to status 1 (granted).
- Regression tests: `show rejects showing when the permission is denied`, `schedule rejects scheduling when the permission is denied`, `schedule rejects scheduling when the permission is permanently denied` — each asserts the typed throw and that the plugin show/schedule method was never called.

### P1 (Medium) — exact-only scheduling, no inexact fallback: FIXED (documentation only)

- Deliberate design decision, not a defect. No fallback was added and no behaviour changed. Reproduction/verification: `schedule()` uses only `AndroidScheduleMode.exactAllowWhileIdle` with no inexact mode anywhere in `lib/` (report 1.8; confirmed at source).
- Code comment location: class dartdoc of `NotificationSchedulePolicy` at `lib/src/core/notification_schedule_policy.dart:1-8` now states scheduling is exact-only with no inexact fallback and that scheduling fails when an exact alarm cannot be granted.
- README paragraph added in `README.md` under "Limits and caveats" (after the caveats table): states scheduling is exact-only, there is no inexact fallback, and that denied/revoked exact-alarm permission fails scheduling with a `NotificationKitException` and nothing scheduled, pointing at `canScheduleExactNotifications()`.

### P4 (Medium) — stale-cache-first ordering skips retry: NOT FIXED

- Reproduces as designed (pre-fix and post-fix behaviour identical): first transient failure with a non-empty cache returns stale data immediately (`notification_repository_impl.dart:64-72`); pinned by the existing test `returns cached data immediately without retrying` (`notification_repository_impl_test.dart:202-222`, zero retry delays). The audit flagged this as NEEDS SENIOR semantics confirmation, and the behaviour is intentional and test-pinned; changing the ordering would change behaviour the audit did not prove wrong. Not fixed in this session; requires a senior/product decision (retry-first-then-fallback vs stale-first). No code or test change made for P4.

### P5 (Medium) — returned inbox list unbounded (cache write trimmed only): NOT FIXED

- Reproduces at source: `getNotifications()` returns the full merged remote list (`notification_repository_impl.dart:99-112`) while only the cache write is trimmed to 30 days / 100 items (`:154-168`); the code comment at `:147-153` explicitly defers any display cap to a separate senior decision. Capping the returned list would be a product behaviour change the audit did not prove wrong. Not fixed in this session; NEEDS SENIOR. No code or test change made for P5.

### P6 (Medium) — 31-bit FNV-1a platform id collisions: NOT FIXED

- Reproduces mathematically and by concrete example: `stableNotificationId` maps ids into a 31-bit space (`app_notification.dart:158-169`). A birthday search this session (temporary script outside the repo) found two distinct backend ids mapping to the same platform id: `dk6k215llb5f` and `9safgbgb1jqb` both hash to `1162385326` (found at try 33,921 of a seeded random search). Showing/scheduling the second replaces the first; cancelling one cancels the other. Documented in `README.md:407`.
- Not fixed: there is no safe package-only fix inside the platform's signed-int notification id space that does not change the backend id contract; the audit tagged this NEEDS SENIOR + NEEDS BACKEND (e.g. server-issued integer ids). No code or test change made for P6.

### P7 (Medium) — `NotificationKitConfig.knownTypes` dead config: FIXED (documentation clarification)

- Reproduced by grep (report 1.8, re-verified): the field is stored and equality-compared (`notification_kit_config.dart:14`, `:33`, `:117`) but never read by the service or repository; the example sets it with no effect.
- Safe fix without behaviour change or breaking API removal: the field dartdoc (`lib/src/models/notification_kit_config.dart`, `knownTypes` field) now states it is informational only, that the kit does not filter or drop notifications based on it, and that hosts should pass it to a resolver or read it in app code. Wiring it into filtering (or removing the field) remains a senior decision and was not done. No test applies to a dartdoc-only change; the config test suite still passes in the focused/full runs.

### P8 (Medium) — whole-cache corruption path untested; Hive clear() wipes host box: FIXED (tests + doc note)

- Reproduction: baseline coverage missed `notification_local_data_source.dart:66-67` (whole-payload corrupt branch); only per-entry corruption was tested. The new tests pass against the existing correct code, confirming the gap was coverage-only: `returns empty when the whole cached payload is not valid JSON` and `returns empty when the cached payload is not a list` (each asserts empty result + exactly one warning) in `test/data/hive_notification_local_data_source_test.dart`.
- Supplementary doc fix: the `clear()` dartdoc on the `NotificationLocalDataSource` interface now warns that the Hive implementation clears the whole box, so hosts should use a dedicated box. No behaviour change.

### P9 (Medium) — two untested failure-message branches: FIXED (tests)

- Reproduction: baseline coverage missed `notification_repository_impl.dart:96` and `notifications_cubit.dart:120`.
- New permanent tests, both passing against the existing correct code (coverage-gap fix, behaviour already correct):
  - `getNotifications returns remote data when reading cached read state fails` (`test/data/notification_repository_impl_test.dart`): remote succeeds, success-path cache read throws -> remote items returned, `isStale` false, exactly one warning (covers line 96).
  - `markAsRead surfaces the kit exception message on failure` (`test/presentation/notifications_cubit_test.dart`): persistence throws `NotificationKitException('storage unavailable')` -> failure state carries that exact message (covers line 120).

### P10 (Medium) — concurrent load() race unguarded and untested: FIXED

- Reproduction: new test `a slower earlier load does not overwrite a later load` failed pre-fix (the slower first load emitted `Loaded(first)` after `Loaded(second)`).
- Fix: `NotificationsCubit.load()` now stamps each call with an incrementing sequence (`_loadSequence` in `lib/src/presentation/cubit/notifications_cubit.dart`); after the await (success and error paths) a superseded load returns without emitting, in addition to the existing `isClosed` guard. Single-load behaviour is unchanged.
- Regression test: the same concurrent-load test now passes — completing the second load first and the first load second leaves exactly `[NotificationsLoading, NotificationsLoaded(second)]` (Bloc suppresses the duplicate consecutive Loading emission).

## Test gates

Shared-code check (rule 4): fired. Touched files include shared modules for this package (schedule policy, service adapter, models config, Hive adapter interface doc, Cubit). The final full suite was therefore mandatory and is the coverage run of record.

Focused set (rule 1, deterministic directory rule — test subtree of every touched feature plus `test/core/`; `test/app/` does not exist in this package), final evidence run after formatting:

```
flutter test test/core test/data test/presentation test/models
-> +146: All tests passed!   (exit 0)
```

Pre-fix RED evidence (same files, before production changes): 80 passed / 6 failed as listed under Fix results; second run failed to compile on the missing `NotificationSchedulePolicy.forTesting`. Other focused tails during work: Cubit-only run `+13: All tests passed!` after the sequence fix; `flutter analyze` -> `No issues found!`; `dart format` applied to the 11 touched Dart files (5 test files reformatted).

Full suite (rule 2, run once at the end with coverage; Step 0 baseline run is the labelled pre-fix figure):

| Suite | Baseline (faf99eb) | Final (4516b06) |
| --- | --- | --- |
| Package tests | 135 passed | 149 passed |
| Package coverage | 481/527 (91.27%) | 500/542 (92.25%) |
| Example tests | 37 passed | 37 passed |

Final coverage 92.25% is at or above the 91.27% floor, measured with the same tool (`flutter test --coverage` / lcov), mode, and scope as the baseline. Absolute line counts differ (527 -> 542) because the fixes added covered code.

full suite run after last code change: yes (sha 4516b0687235946490ce8aded009cd3397897d75)

## Remaining work

Medium items not fixed:
- P4. Stale-cache-first ordering skips retry. First transient failure with a non-empty cache returns stale data immediately (`notification_repository_impl.dart:64-72`, test `:202-222` asserts zero retries). Intentional and pinned, but fresh data waits for the next load. NEEDS SENIOR semantics confirmation. Evidence: 1.2.
- P5. Returned inbox list is unbounded while only the cache write is trimmed (`:99-112`, `:154-168`). A large remote payload lands right in memory/UI state. NEEDS SENIOR (display cap decision already flagged in code comment `:147-153`). Evidence: 1.2, 1.4.
- P6. 31-bit FNV-1a platform ids can collide; a collision makes one notification replace or cancel the other (`app_notification.dart:158-169`, documented `README.md:407`). Low probability at realistic pending counts, wrong-notification impact when it hits. NEEDS SENIOR + NEEDS BACKEND (consider server-issued integer ids). Evidence: 1.8.

Low items deferred (not fixed in this phase; exact identifiers and one-line descriptions as extracted in Step 0):
- P11. Untested trivial branches (coverage evidence in 1.6): logger bodies 2/9 (`notification_logger.dart`), config `validate()` branches 39/68/71/89 + props 110-117, channel-config props 46-55, fetch-result props 22-23, link equality signature 71-77, exception `toString` 9-10, mock remote line 35, payload `toString()` fallback `app_notification.dart:154`.
- P12. Unused/dead public surface: `NotificationPermissionStatus.isGranted` (`notification_permission_status.dart:13`, 0/1 coverage, no callers in lib/example), `NotificationLogger.debug` (no `.debug(` callers in lib/example), `GetUnreadCount` (definition + test only, unused by example), `NotificationLinkResolver` (tested 5/5 but unused by example; example uses stream + `tryParse`).
- P13. All of `lib/src/` is public API (23 exports, `lib/flutter_notification_kit.dart:3-25`), including implementations.
- P14. README blank-title sentence is stale (`README.md:410` vs code null-title behaviour, 1.9).
- P15. `NotificationsLoaded` is non-final while sibling states are final (`notifications_state.dart:32` vs `:14`, `:20`, `:26`, `:57`, `:78`).
- P16. `AppNotification.copyWith` cannot clear title/relatedId/payload to null (`app_notification.dart:110-130`).
- P17. Lenient `fromJson` masks backend contract errors (non-String body -> `''`, non-String title -> null, `relatedId.toString()`, `app_notification.dart:50-59`).
- P18. Channel changes after first install silently do nothing (Android channel immutability, 1.11g; kit creates channels once, idempotent init `local_notification_service.dart:121-123`, `:310-325`).
- P19. iOS limit check is check-then-schedule across awaits (`:188-197`); concurrent `schedule()` calls can both pass under 64 and the OS then keeps only the last-set 64 (1.11c), silently dropping the earliest.
- P20. Log privacy/consistency: routes (possible order ids) logged at warning level (`notification_link.dart:49`), types logged (`notification_link_resolver.dart:26`); service defaults to Debug logger (`local_notification_service.dart:89`) while data/presentation default to Noop.

NEEDS DEVICE items (Infinix X6882 was not connected at session start; `adb devices -l` showed no devices):
- P2/P3/P1 device verification: permission deny/grant paths for `show()` and `schedule()` on Android 14 with the current example build; exact-alarm grant/revoke cycle showing the typed failures and no reschedule; Android pending behaviour approaching the 500 cap on a Samsung device (the cap itself is unit-proven with the injectable test limit; on-device Samsung behaviour remains unverified).
- Rebuild and install the current example on the Infinix X6882, then re-run the 1.10 device matrix rows (channels/sounds, tap-to-route foreground and terminated, reboot reschedule) before claiming any current-code device result.
- iPhone rows (permission prompt, foreground presentation, custom sound playback, badge, 64-pending behaviour) remain NEEDS DEVICE as recorded in the recheck report 1.10.

NEEDS SENIOR: P4 retry-vs-stale semantics; P5 returned-list display cap; P6 id-collision stance/backend id contract; P7 wire-or-remove decision for `knownTypes` beyond the documentation clarification.
NEEDS BACKEND: P6 server-issued integer notification ids (or written acceptance of collision risk).

## Verdict

Both High items are fixed and regression-tested (P2: schedule errors translated through the existing exception path and the 500 pending-alarm cap enforced with a test-only injectable limit; P3: permission gate in `show()`/`schedule()` with no auto-request). Medium: P1, P7, P8, P9, P10 fixed; P4, P5, P6 recorded NOT FIXED with reasons above (senior/backend decisions, behaviour the audit did not prove wrong). Final gates: package 149/149, coverage 500/542 (92.25% ≥ 91.27% floor), example 37/37, analyzer clean. All 10 Low items are deferred untouched. No device claim is made for current code.
