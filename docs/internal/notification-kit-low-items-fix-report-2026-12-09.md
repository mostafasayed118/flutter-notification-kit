# Notification Kit Low Items Fix Report — 2026-12-09 (P11–P20)

Verdict: all ten Low items P11–P20 are fixed on branch
`fix/notification-kit-low-items-2026-12-09` (local only — no push, PR, merge, or
deploy in this session). One commit per item, on top of master
`afa0f59eac85c60a5e6b972fab408405725bca0c` (PR #11 merge). No changes to
`codemagic.yaml` or `.github/workflows/ci.yml`. No new features beyond what the
fixes required.

Toolchain for all runs: Flutter 3.47.5 / Dart 3.13.4.

## Step 0 baseline (at `afa0f59`, before any Low edit)

| Suite | Result |
| --- | --- |
| Package (`flutter test --coverage`) | 149 passed |
| Package coverage | 500/542 lines = 92.25% (the floor for this session; not lowered) |
| Example (`flutter test`) | 37 passed |
| Device at Step 0 | Infinix X6882 (Android 14), serial `13372704AR007777`, connected |

## Final numbers (after P20, at `5794e30`)

| Gate | Result |
| --- | --- |
| Package full suite (`flutter test --coverage`) | **171 passed** |
| Package coverage | **562/563 lines = 99.82%** (≥ 92.25% floor; sole uncovered line is the defensive `return` in the `on Exception` catch of `_warnIfExistingChannelsDiffer`, `local_notification_service.dart:365`) |
| Example suite (`flutter test`) | **37 passed** |
| `flutter analyze` | No issues (package and example) |
| `dart format --set-exit-if-changed` | Clean (package `lib test`: 40 files, 0 changed; example `lib test`: 15 files, 0 changed) |
| `full suite run after last code change` | **Yes — final full package suite with coverage ran at HEAD `5794e30ab4f4cb29ad3d35cc0823bef8d8ab580d` (the P20 commit), after the last code change and before this docs-only report commit** |

Branch diff `afa0f59..5794e30` (excluding this report): 34 files changed,
765 insertions, 220 deletions. The ten item commits are listed per item below.

## Per-item results

### P11 — Permanent tests for trivial branches (`8987368`)

All new tests passed against the existing code, so no item was stopped as
non-trivial. Added/covered: `DebugNotificationLogger` warning bodies (with and
without error) and `NoopNotificationLogger` discard; `NotificationKitException`
`toString` incl. subclasses; `NotificationKitConfig.validate()` empty
`androidIcon`/`timeZoneName`/channel-name branches and `defaultChannel`
`StateError`; config/channel-config/fetch-result value equality via distinct
(non-const) instances through `props`; `NotificationLink` equality via the
sorted arguments signature; `MockNotificationRemoteDataSource` configured-delay
line; `AppNotification.fromJson` payload `toString()` fallback for non-string
non-map payloads. Focused run `test/core test/models test/data`: green.

### P12 — Remove dead public surface (`39b12b8`)

Caller verification first: `rg` over `lib/` and non-test `example/` found zero
callers for all four symbols (the only hits were the definitions themselves;
`GetUnreadCount`/`NotificationLinkResolver` were referenced only by their own
tests). RED: updated `public_surface_test.dart` expectations (export list +
dead-symbol assertions) failed before removal. Exported removals were recorded
in `CHANGELOG.md` under `## Unreleased → ### Breaking` in the same commit.

Exact removed symbols (report every removal):

- `NotificationPermissionStatus.isGranted` (enum getter,
  `lib/src/models/notification_permission_status.dart`)
- `NotificationLogger.debug` (interface method plus `DebugNotificationLogger`
  and `NoopNotificationLogger` implementations; custom `NotificationLogger`
  implementations in tests updated accordingly)
- `GetUnreadCount` (class, `lib/src/domain/usecases/get_unread_count.dart`,
  its barrel export, and its delegating test in `test/domain/usecases_test.dart`)
- `NotificationLinkResolver` (class, `lib/src/core/notification_link_resolver.dart`,
  its barrel export, `test/core/notification_link_resolver_test.dart`, and the
  stale dartdoc mention in `notification_kit_config.dart`)

Barrel export count: 23 (master) → 21 after P12. Focused run plus analyze:
green/clean.

### P13 — Curate barrel exports (`3327eaf`)

`grep -c '^export' lib/flutter_notification_kit.dart`: **21 before → 17 after**
(measured with `rg -c '^export'`). Removed whole-file exports and their symbols
from the public barrel:

- `src/core/notification_schedule_policy.dart` — `NotificationSchedulePolicy`
- `src/core/notification_schedule_time.dart` — `toZonedWallClock`
- `src/data/datasources/mock_notification_remote_data_source.dart` —
  `MockNotificationRemoteDataSource`
- `src/data/notification_repository_impl.dart` — `NotificationRepositoryImpl`

Narrowed two mixed files to their intended public interface only:
`local_notification_service.dart` now exports only `LocalNotificationService`
(hides `FlutterLocalNotificationService`), and
`notification_local_data_source.dart` exports only
`NotificationLocalDataSource` (hides `HiveNotificationLocalDataSource`).

These removals were also recorded in the same CHANGELOG `### Breaking` block.
Direct `src/` imports were added where needed: package tests
(`local_notification_service_test`, `notification_schedule_policy_test`,
`notification_schedule_time_test`, `hive_notification_local_data_source_test`,
`mock_notification_remote_data_source_test`,
`notification_repository_impl_test`) and example code (`example/lib/main.dart`,
`example/lib/demo_app.dart`, `example/lib/pages/notification_demo_page.dart`,
`example/test/inbox_page_test.dart`, `example/test/notification_demo_page_test.dart`;
example lib files carry `// ignore_for_file: implementation_imports`).
RED first via the public-surface test, then green; analyze clean in both
projects, example suite 37 passed at the item gate.

### P14 — README blank-title sentence (`d53b01b`, docs only)

Actual behaviour verified in code first: empty titles are coerced to null
(`AppNotification.title` getter), the plugin receives a null title
(`local_notification_service.dart` passes `notification.title`), and the
example inbox falls back to per-type display titles
(`example/lib/pages/inbox_page.dart` `_displayTitle`).

Before (`README.md` limits table):

> | Backend title contract | The backend must send a non-empty title. The kit keeps empty titles in the cache so rows still render, but Android and iOS display a blank title. |

After:

> | Backend title contract | Send a non-empty title when you can. An empty title is coerced to null: the plugin receives a null title, and list rows should fall back to a per-type display title (the example inbox does). |

No code change.

### P15 — `final` state classes (`c6fcffd`)

Greps first: `extends NotificationsLoaded` matched only
`NotificationsMarkAsReadFailed` (same library, already `final`);
`extends NotificationsMarkAsReadFailed` matched nothing in `lib/ test/ example/`.
So no sealed hierarchy was needed: `NotificationsLoaded` changed from `class`
to `final class`. Reproduce-first: a scratch external subclass of
`NotificationsLoaded` analyzed clean before the change and failed after with
`invalid_use_of_type_outside_library`; the scratch file was deleted uncommitted.
Presentation tests green, analyze clean. (The remaining classes in
`notifications_state.dart` were already `final` except this one.)

### P16 — Sentinel `copyWith` (`b02c441`)

RED: `copyWith(title: null, relatedId: null, payload: null)` kept the old
values. Fix: private sentinel `const Object _undefined` with
`Object? title/relatedId/payload = _undefined` parameters in
`AppNotification.copyWith`; explicit null clears, omission keeps the current
value. Tests cover clearing all three fields and omission-keeps-old-value.
Focused run `test/models test/core`: green.

### P17 — Strict `fromJson` text fields (`a971510`)

RED: numeric/bool `title`, `body`, and `relatedId` were silently coerced.
Fix: `_optionalStringField` returns null for missing/null (preserving the
existing optional-field defaults, including `body ?? ''`) and throws
`FormatException('AppNotification.<field> must be a String.')` for any other
non-String value. Tests assert field-and-type messages for all three fields.
Leniency audit before the change: every `title`/`body`/`relatedId` literal in
`lib/ test/ example/` was already a string, and no example/test relied on
coercion — **zero example/test updates were required** (the example HTTP data
source test never reaches `fromJson` field parsing). Focused run
`test/models test/core test/data`: green.

### P18 — Android channel created-once warning (`1795649`)

Feasibility checked against the pinned plugin (`flutter_local_notifications`
23.0.4): `AndroidFlutterLocalNotificationsPlugin.getNotificationChannels()`
exists, so the init-time warning is implemented (not impossible). During
`initialize()` the adapter now reads existing Android channels and logs one
warning per configured channel whose existing
name/description/importance/playSound/sound/vibration/badge differs, without
printing the differing values (channel id only). A failed channel read never
blocks initialization. README (channel paragraph + limits-table row) and
service dartdoc (`LocalNotificationService.initialize`) state the
created-once rule.

Before (README):

> `channels` are created on Android during `initialize()`. `channelByType` picks a channel per notification type and falls back to `defaultChannelId`. `knownTypes` controls which types may open a link. Keep channel ids stable across releases because Android treats a new id as a new user visible channel.

After (README, closing sentences of the same paragraph):

> … Android creates each channel once: changing a channel's settings in code after its id already exists on a device does nothing. Ship a new channel id, or reinstall the app, to apply changed channel settings. During initialization the adapter compares existing Android channels with the configured ones and logs a warning through its `NotificationLogger` when a channel id already exists with different settings. …

RED first: fake-plugin tests prove a differing existing `orders` channel warns
exactly once (naming the new-id/reinstall remedy) and matching channels warn
never. Focused run `test/core`: green.

### P19 — Serialize schedule pending-check (`a4938f3`)

The pending-count read, policy check, and `zonedSchedule` call now run inside a
per-instance chained future (`_scheduleChain` / `_enqueueSchedule`), so two
concurrent schedules cannot both pass the limit check against the same count.
Deterministic RED→GREEN test: fake plugin pre-seeded with 63 pending on iOS
(limit 64) and a gated `zonedSchedule`; before the fix both concurrent calls
entered `zonedSchedule` (count 2), after the fix exactly one succeeds, the
other throws `NotificationScheduleLimitException`, `zonedSchedule` ran once,
and the pending count is 64.

### P20 — Stop route/type warning logging; noop service default (`5794e30`)

Findings: the only route interpolation was
`Notification route must start with a slash: $route` in
`NotificationLink.tryParse`; the former type-logging resolver was already
removed in P12. Additionally, the invalid-JSON warning forwarded the raw
`FormatException`, whose `toString()` embeds the raw payload (verified: it
contains the route substring), and the Hive cache outer-catch forwarded the
whole-cache decode error the same way. Fixes: slash warning redacted;
decode errors replaced with offset-only `FormatException`s (link payload and
cache); no warning message or forwarded error now contains route/type values.
Default logger unified: `FlutterLocalNotificationService` now defaults to
`NoopNotificationLogger` like the data/presentation defaults (documented in
dartdoc and README; pass `DebugNotificationLogger()` explicitly to see
warnings, including the P18 channel-mismatch warning). RED first: capturing-
logger tests failed on both the route and malformed-JSON leaks, and a
behavioral `debugPrint`-capture test failed on the old debug default; all pass
after. Focused run (link/service/hive tests): green.

## Device verification

This was a **smoke test only** (corrected wording, see Corrections
addendum §3): debug APK installed, app launched, demo rendered, no fatal log
lines. It does **not** verify P18 channel immutability (a code property —
Android silently ignores changed settings for an existing channel id; a
smoke launch cannot prove the warning path) and it does **not** verify P19
(wrong platform: P19 is the iOS pending-limit check-then-schedule race; the
Infinix is Android, so the iOS 64-limit concurrency path cannot run on it).

- Device: Infinix X6882, Android 14, serial `13372704AR007777`. Built the
  example debug APK (195,452,548 bytes), `adb install -r` succeeded,
  launched `.MainActivity`; `topResumedActivity` shows the example activity
  and the pulled screenshot shows the demo rendered with "Notifications are
  allowed". Filtered logcat had 0 lines matching fatal/unhandled patterns.
  No keyevent 26 was used (none was needed).
- **P18 device status: NEEDS DEVICE** — channel-immutability warning needs
  an install where a channel id already exists with different settings,
  then an init run with a real logger; not exercised on device.
- **P19 device status: NEEDS DEVICE** — iOS-only; requires an iPhone/iPad
  with the 63-of-64 pending state. Android smoke cannot cover it.
- iOS/macOS on-device behaviour was not exercised in this session.

## Remaining work

- Nothing outstanding for P11–P20. Coverage stands at 562/563 (99.82%); the
  one uncovered line is the defensive catch `return` noted above.
- By instruction this session is local-only: branch
  `fix/notification-kit-low-items-2026-12-09` is unpushed with no PR. Next step
  when the owner decides: push window + PR (CI iOS/Android build jobs then
  provide the off-device gates not run here).
- NEEDS DEVICE: none for the fixes in this session; iOS/macOS device checks
  remain owner/CI-gated if wanted before release.

## Corrections addendum (review evidence, 2026-12-09)

Report-only corrections session on this branch: no production or test code
changed. Report size before corrections: **13472 bytes / 233 lines**.
Report size after corrections (measured at the end of this session, after
the final edit):     29500 bytes /       471 lines.

### 1. Per-file coverage diff (baseline `afa0f59` vs final HEAD)

Method: baseline coverage regenerated in a detached worktree at `afa0f59`
(`flutter test --coverage` → 149 passed, 500/542); final coverage regenerated
in this session at HEAD `b20170c` (see §4). Per-file `LH`/`LF` parsed from
both `coverage/lcov.info` files.

| File | Baseline | Final | Δ covered | Δ total |
| --- | --- | --- | --- | --- |
| `lib/src/core/local_notification_service.dart` | 171/171 | 196/197 | +25 | +26 |
| `lib/src/core/notification_kit_exception.dart` | 3/5 | 5/5 | +2 | 0 |
| `lib/src/core/notification_link_resolver.dart` | 5/5 | 0/0 (file removed) | −5 | −5 |
| `lib/src/core/notification_logger.dart` | 2/9 | 6/6 | +4 | −3 |
| `lib/src/core/notification_schedule_policy.dart` | 11/11 | 11/11 | 0 | 0 |
| `lib/src/core/notification_schedule_time.dart` | 10/10 | 10/10 | 0 | 0 |
| `lib/src/data/datasources/mock_notification_remote_data_source.dart` | 8/9 | 9/9 | +1 | 0 |
| `lib/src/data/datasources/notification_local_data_source.dart` | 31/31 | 35/35 | +4 | +4 |
| `lib/src/data/notification_repository_impl.dart` | 58/58 | 58/58 | 0 | 0 |
| `lib/src/domain/usecases/get_notifications.dart` | 2/2 | 2/2 | 0 | 0 |
| `lib/src/domain/usecases/get_unread_count.dart` | 2/2 | 0/0 (file removed) | −2 | −2 |
| `lib/src/domain/usecases/mark_as_read.dart` | 2/2 | 2/2 | 0 | 0 |
| `lib/src/models/app_notification.dart` | 63/64 | 65/65 | +2 | +1 |
| `lib/src/models/notification_channel_config.dart` | 1/11 | 11/11 | +10 | 0 |
| `lib/src/models/notification_fetch_result.dart` | 1/3 | 3/3 | +2 | 0 |
| `lib/src/models/notification_kit_config.dart` | 38/50 | 50/50 | +12 | 0 |
| `lib/src/models/notification_link.dart` | 20/26 | 27/27 | +7 | +1 |
| `lib/src/models/notification_permission_status.dart` | 0/1 | 0/0 | 0 | −1 |
| `lib/src/models/scheduled_app_notification.dart` | 7/7 | 7/7 | 0 | 0 |
| `lib/src/presentation/cubit/notifications_cubit.dart` | 51/51 | 51/51 | 0 | 0 |
| `lib/src/presentation/cubit/notifications_state.dart` | 14/14 | 14/14 | 0 | 0 |
| **Total** | **500/542** | **562/563** | **+62** | **+21** |

No coverage suppression or scope change was introduced. Exact commands run
in this session (PowerShell):

```text
rg -n 'coverage:ignore' C:\Users\ASUS\AppData\Local\Temp\opencode\baseline-afa0f59\lib
→ (no output, exit 1)
rg -n 'coverage:ignore' lib
→ (no output, exit 1)
```

Zero `coverage:ignore` comments exist at baseline and at final HEAD, and the
same `--coverage` scope (`lib/`) produced both files above.

Denominator reconciliation (+21 net): gains are new executable lines from
the fixes — `local_notification_service.dart` +26 (P18 channel-diff warning
helpers `_warnIfExistingChannelsDiffer`/`_androidChannelDiffers` plus P19
`_enqueueSchedule` chain), `notification_local_data_source.dart` +4 (P20
`_redactedJsonError` helper), `app_notification.dart` +1 net (P17
`_optionalStringField` helper net of P16 sentinel lines), `notification_link.dart`
+1 net (P20 offset-only `FormatException`). Losses are the P12 deletions:
`notification_link_resolver.dart` −5, `notification_logger.dart` −3 (the
removed `debug` method bodies), `get_unread_count.dart` −2,
`notification_permission_status.dart` −1 (`isGranted`). Arithmetic:
+26 +4 +1 +1 −5 −3 −2 −1 = **+21** (542 → 563). Covered-line gains (+62) are
mostly P11 tests newly covering previously uncovered lines in unchanged
files (config +12, channel-config +10, link +7, logger +4, …).

### 2. Per-item evidence (P11–P20)

- **P11** — new/extended test names: `warning without an error omits the suffix`,
  `warning with an error appends it in parentheses`, `discards warning messages`
  (`test/core/notification_logger_test.dart:22,30,40`); `toString prefixes the message`,
  `subclasses inherit the prefixed toString` (`:50,57`); `supports value equality for distinct instances`
  (`test/models/notification_fetch_result_test.dart:5`,
  `test/models/notification_channel_config_test.dart:36`); `rejects an empty androidIcon`,
  `rejects an empty timeZoneName`, `rejects a channel with an empty name`,
  `defaultChannel throws when the default channel is missing`,
  `supports value equality through props` (`test/models/notification_kit_config_test.dart:112,125,138,156,170`);
  `link equality uses the sorted arguments signature` (`test/models/notification_link_test.dart:143`);
  `falls back to toString for non-string non-map payloads` (`test/models/app_notification_test.dart:80`);
  `waits for the configured delay before returning` (`test/data/mock_notification_remote_data_source_test.dart:79`).
- **P12** — `CHANGELOG.md:5-8` (Unreleased → Breaking), verbatim:
  > `- Removed unused public surface: \`NotificationPermissionStatus.isGranted\`, \`NotificationLogger.debug\`, \`GetUnreadCount\`, and \`NotificationLinkResolver\` (including their barrel exports and files). Implementations of \`NotificationLogger\` no longer need a \`debug\` method.`
  > `- Barrel no longer exports implementation files: \`FlutterLocalNotificationService\`, \`HiveNotificationLocalDataSource\`, \`MockNotificationRemoteDataSource\`, \`NotificationRepositoryImpl\`, \`NotificationSchedulePolicy\`, and \`toZonedWallClock\` are no longer exported from \`flutter_notification_kit.dart\`. Import them directly from their \`src/\` files (for example \`package:flutter_notification_kit/src/core/local_notification_service.dart\`) if needed.`
  Removed symbols (complete list): `NotificationPermissionStatus.isGranted`;
  `NotificationLogger.debug` (+ both implementations);
  `GetUnreadCount` class/file/export; `NotificationLinkResolver` class/file/export/test.
- **P13** — commands and outputs (this session):
  `git show afa0f59:lib/flutter_notification_kit.dart | Select-String -Pattern '^export' | Measure-Object` → `23`;
  same at `39b12b8` (after P12) → `21`; `rg -c '^export' lib/flutter_notification_kit.dart` at HEAD → `17`.
  Final barrel is 17 exports with `show` clauses for `LocalNotificationService`
  and `NotificationLocalDataSource` only.
- **P14** — before (`afa0f59:README.md:410`):
  > `| Backend title contract | The backend must send a non-empty title. The kit keeps empty titles in the cache so rows still render, but Android and iOS display a blank title. |`
  After (`README.md:420`):
  > `| Backend title contract | Send a non-empty title when you can. An empty title is coerced to null: the plugin receives a null title, and list rows should fall back to a per-type display title (the example inbox does). |`
- **P15** — commands and outputs (this session, final tree):
  `rg -n 'extends NotificationsLoaded' lib test example` →
  `lib\src\presentation\cubit\notifications_state.dart:57:final class NotificationsMarkAsReadFailed extends NotificationsLoaded {` (only hit);
  `rg -n 'extends NotificationsMarkAsReadFailed' lib test example` → (no output, exit 1).
- **P16** — sentinel test names: `copyWith clears title, relatedId and payload when passed null`
  (`test/models/app_notification_test.dart:238`) and
  `copyWith keeps nullable fields when they are omitted` (`:252`).
- **P17** — `FormatException` test names: `throws FormatException when title is not a string`
  (`test/models/app_notification_test.dart:102`),
  `throws FormatException when body is not a string` (`:121`),
  `throws FormatException when relatedId is not a string` (`:140`), each asserting
  `AppNotification.<field> must be a String.`
- **P18** — README (`README.md:76-82`):
  > `` `channels` are created on Android during `initialize()`. Android creates each channel once: changing a channel's settings in code after its id already exists on a device does nothing. Ship a new channel id, or reinstall the app, to apply changed channel settings. During initialization the adapter compares existing Android channels with the configured ones and logs a warning through its `NotificationLogger` when a channel id already exists with different settings. ``
  Limits row (`README.md:419`):
  > `| Android notification channels | Created once per channel id. Changed channel settings have no effect on an existing id; use a new channel id or reinstall the app. Initialization warns through the logger when an existing channel differs from the config. |`
  Dartdoc (`lib/src/core/local_notification_service.dart:29-33`, on `initialize()`):
  > `/// Android channels are created once. Changing channel settings in code after a channel id already exists on a device does nothing: use a new channel id, or reinstall the app, to apply changed settings. When an existing channel differs from the configured one, the adapter logs a warning through its [NotificationLogger] during initialization.`
  Feasibility: **the init warning was possible and is implemented** — pinned
  `flutter_local_notifications` 23.0.4 exposes
  `AndroidFlutterLocalNotificationsPlugin.getNotificationChannels()`, called at
  `local_notification_service.dart:363`; tests `warns when an existing channel was created differently`
  (`test/core/local_notification_service_test.dart:229`) and
  `does not warn when existing channels match the config` (`:242`).
- **P19** — deterministic test name: `serializes concurrent schedules at the iOS pending limit`
  (`test/core/local_notification_service_test.dart:731`): fake plugin pre-seeded
  with 63 pending (iOS limit 64), `zonedSchedule` gated on a completer, two
  concurrent `schedule()` calls → exactly one succeeds, one throws
  `NotificationScheduleLimitException`, one plugin `zonedSchedule`, pending = 64.
- **P20** — logger default diff. Before (`afa0f59:lib/src/core/local_notification_service.dart`):
  `NotificationLogger logger = const DebugNotificationLogger(),`
  After (HEAD `:99`): `NotificationLogger logger = const NoopNotificationLogger(),`
  Tests asserting no route/type in warning output:
  `does not log the route when it is not absolute` (`test/models/notification_link_test.dart:71`,
  asserts output contains neither `secret-route-token` nor `secret-type-token`, `:83-84`),
  `does not log payload contents when JSON is invalid` (`:87`, same assertions `:98-99`),
  and `defaults to a noop logger` (`test/core/local_notification_service_test.dart:262`).

### 3. Device claim (corrected)

The Device verification section above was reworded in place: the Infinix run
is a **smoke test only** (debug APK installed, launched, demo rendered, no
fatal log lines). It does not verify P18 (channel immutability is a code
property; the smoke launch cannot prove the mismatch-warning path) and does
not verify P19 (wrong platform: P19 is iOS check-then-schedule concurrency,
the Infinix is Android). Recorded statuses: **P18 NEEDS DEVICE**,
**P19 NEEDS DEVICE** (reasons in the section).

### 4. SHA-to-metric mapping

The figures originally quoted in this report (171 passed, 562/563) were
measured at the P20 code tip **`5794e30`**, before the report commit
`b20170c` existed. Commits between them — `git log --oneline 5794e30..b20170c`:

```text
b20170c docs: add notification kit low items fix report 2026-12-09
```

`b20170c` touches docs only (1 file: this report, 233 insertions; no code,
no tests). Because HEAD moved after the original measurement, the final
full suite was **re-run at HEAD `b20170c` in this corrections session**
(package `flutter test --coverage`, example `flutter test`): package
**171 passed, coverage 562/563**; example **37 passed** — identical numbers,
now measured at HEAD. The figures of record are therefore the HEAD reruns.

### 5. Single uncovered line (563 − 562)

`lib/src/core/local_notification_service.dart:364` — `    } on Exception {`
(the catch guarding `await android.getNotificationChannels();` at `:363`;
its body is `return;` at `:365`, inside `_warnIfExistingChannelsDiffer`).
It is intentionally defensive: the P18 warning check must never block or
fail `initialize()` if reading existing channels throws, so the failure is
swallowed and init proceeds. A test for it *was considered* during P18: the
fake plugin would need a throwing `getNotificationChannels` path; it was
not added because the branch is a one-line swallow with no observable
behaviour beyond "init still succeeds", which the matching/differing-channel
tests already imply for the non-throwing paths. Recorded here as a known
trivial uncovered branch, not a defect; adding the throwing-fake test later
would close it.

### 6. Analyze and format evidence (re-run at HEAD, this session)

Package:

```text
flutter analyze        → Analyzing flutter-notification-kit... / No issues found! (ran in 49.5s)   exit=0
dart format --set-exit-if-changed lib test
                       → Formatted 40 files (0 changed) in 0.22 seconds.                            exit=0
```

Example:

```text
flutter analyze        → Analyzing example... / No issues found! (ran in 22.0s)                     exit=0
dart format --set-exit-if-changed lib test
                       → Formatted 15 files (0 changed) in 0.10 seconds.                            exit=0
```

### 7. Example coverage of new/changed P11–P20 APIs

The example **does** exercise the curated barrel (P13): it imports
`package:flutter_notification_kit/flutter_notification_kit.dart` throughout
and now also direct `src/` imports for the hidden implementations
(`example/lib/main.dart:5-8`, `example/lib/demo_app.dart:8`,
`example/test/inbox_page_test.dart:5-6`,
`example/test/notification_demo_page_test.dart:4`) — all 37 example tests
passing is the proof. It exercises strict `fromJson` (P17) only on the
happy path: `AppNotification.fromJson` at
`example/lib/http_notification_remote_data_source.dart:49` parses valid
backend-shaped maps; no example test feeds a non-String field. It does
**not** exercise the `copyWith` sentinel (P16): the only example `copyWith`
calls are `copyWith(isRead: true)` in test fakes
(`example/test/helpers/fake_notification_repository.dart:50`,
`example/test/inbox_page_test.dart:313`). Recorded decision:
example-level tests for P16 clearing / P17 rejection are **intentionally
out of scope** — both behaviours are package-contract details fully covered
by package tests (§2), and the demo harness gains nothing from duplicating
them; revisit only if the example becomes a contract showcase.

### 8. Full test counts (final suite at HEAD, this session)

Counted from the machine reporter (`flutter test --coverage --machine` /
`flutter test --machine`, `testDone` events, hidden tests excluded):

| Suite | Passed | Failed | Skipped | Total |
| --- | --- | --- | --- | --- |
| Package | 171 | 0 | 0 | 171 |
| Example | 37 | 0 | 0 | 37 |

No code defect was found while gathering this evidence; nothing in this
addendum records a new finding beyond the known uncovered line in §5.

## Follow-up addendum (four remaining evidence gaps)

Report-only follow-up on this branch; no code or test change. Report size
before this follow-up: **29500 bytes / 471 lines**. After (measured after
the final edit):     35021 bytes /       565 lines.

### F1. Explicit HEAD SHA for the re-run metrics

Command and output (this follow-up session):

```text
git rev-parse HEAD
b4a505c4451630b2a91175400239ef58335fa131
git branch --show-current
fix/notification-kit-low-items-2026-12-09
```

Statement of ownership: the **171 passed / 562 of 563** figures were
measured by the re-run in the corrections session at HEAD
**`b20170cd34b2ed292fdb73b59cacffdec7bb957f`** (`b20170c`, the Low-fix
report commit). Current HEAD is `b4a505c4451630b2a91175400239ef58335fa131`
(the corrections commit). The only commit between the measurement SHA and
current HEAD is `b20170c..b4a505c`, which touches this report file only
(`git diff --stat b20170c..b4a505c` → 1 file, this report;
`git diff --stat b20170c..HEAD -- lib test example/lib example/test` →
empty). The `lib/` and `test/` trees are therefore byte-identical at the
measurement SHA and at current HEAD, so the 171 / 562-of-563 figures belong
to both SHAs' code state; no code changed between measurement and HEAD.

### F2. Line-364 deferral reason (quoted verbatim) and reversal trigger

The exact reason already recorded in §5 above, quoted verbatim:

> "A test for it *was considered* during P18: the fake plugin would need a throwing `getNotificationChannels` path; it was not added because the branch is a one-line swallow with no observable behaviour beyond "init still succeeds", which the matching/differing-channel tests already imply for the non-throwing paths. Recorded here as a known trivial uncovered branch, not a defect; adding the throwing-fake test later would close it."

What would change that decision: (a) the catch gains behaviour beyond the
swallow (logging, retry, rethrow, or a fallback channel read) — then a
throwing-fake test becomes mandatory; (b) a coverage gate or review
requires 100% line coverage — then the throwing-fake test is added even
without behaviour change; (c) a defect is ever traced to this catch
(e.g. a platform `getNotificationChannels` failure masking a real init
problem). Until one of those fires, the deferral stands as recorded.

### F3. Per-item evidence (P11–P20) and example API coverage — actual citations

One concrete shown citation per item (fuller lists in §2 above):

- **P11:** `warning with an error appends it in parentheses`
  (`test/core/notification_logger_test.dart:30`); also
  `supports value equality through props`
  (`test/models/notification_kit_config_test.dart:170`).
- **P12:** `CHANGELOG.md:7` breaking entry (quoted in full in §2):
  "Removed unused public surface: `NotificationPermissionStatus.isGranted`, `NotificationLogger.debug`, `GetUnreadCount`, and `NotificationLinkResolver`…"
- **P13:** `rg -c '^export' lib/flutter_notification_kit.dart` → `17` at HEAD
  (23 at `afa0f59`, 21 after P12).
- **P14:** after-line `README.md:420` — "Send a non-empty title when you can. An empty title is coerced to null…"
- **P15:** `rg -n 'extends NotificationsLoaded' lib test example` → single hit
  `notifications_state.dart:57` (`NotificationsMarkAsReadFailed`); reverse grep → no output.
- **P16:** `copyWith clears title, relatedId and payload when passed null`
  (`test/models/app_notification_test.dart:238`).
- **P17:** `throws FormatException when title is not a string`
  (`test/models/app_notification_test.dart:102`), body `:121`, relatedId `:140`.
- **P18:** dartdoc `local_notification_service.dart:29-33` ("Android channels
  are created once… the adapter logs a warning… during initialization") +
  test `warns when an existing channel was created differently` (`:229`).
- **P19:** `serializes concurrent schedules at the iOS pending limit`
  (`test/core/local_notification_service_test.dart:731`).
- **P20:** `does not log the route when it is not absolute`
  (`test/models/notification_link_test.dart:71`) and
  `defaults to a noop logger` (`test/core/local_notification_service_test.dart:262`);
  default diff: `DebugNotificationLogger` (`afa0f59`) → `NoopNotificationLogger` (HEAD `:99`).

**Example APIs — explicit sentence:** The example exercises the curated
exports (P13; barrel + direct `src/` imports, all 37 example tests passing)
and strict `fromJson` (P17) only on valid payloads
(`example/lib/http_notification_remote_data_source.dart:49`), but it does
**not** exercise the `copyWith` sentinel clearing (P16) or `fromJson`
rejection (P17), and example tests for those two behaviours are
**intentionally out of scope** (package-contract details covered by the
package tests cited above; see §7).

### F4. Test-count meaning (suite names and the three numbers)

- **Package suite** = `flutter test --coverage` run in the repository root
  (`E:\old_flutter\flutter-notification-kit`, package `flutter_notification_kit`,
  tests under `test/`). **171 / 0 / 0** means: **171 passed, 0 failed,
  0 skipped** (total 171), counted from machine-reporter `testDone` events
  with hidden tests excluded (§8).
- **Example suite** = `flutter test` run in `example/` (tests under
  `example/test/`). **37 / 0 / 0** means: **37 passed, 0 failed, 0 skipped**
  (total 37), counted the same way.

No code defect was found while gathering this evidence.

## Final-evidence section (pasted raw outputs, self-verifying)

Report-only evidence-paste follow-up; no code or test change. Report size
before this section: **35021 bytes / 565 lines**. After (measured after
the final edit):     42598 bytes /       694 lines. Line numbers below refer
to this file's state at HEAD `d10ff2a` (before this section was appended);
the pasted blocks are the evidence, so they remain checkable regardless of
later line shifts.

### E1. Commit chain (raw outputs)

```text
$ git log --oneline b20170c..b4a505c
b4a505c docs: add low items fix report corrections evidence

$ git diff --stat b20170c..b4a505c -- lib test
(no output — empty)

$ git diff --stat b20170c..b4a505c
 ...fication-kit-low-items-fix-report-2026-12-09.md | 256 ++++++++++++++++++++-
 1 file changed, 247 insertions(+), 9 deletions(-)
```

Exactly one commit sits between `b20170c` and `b4a505c`, it touches this
report file only in the full diff, and the `lib test` diff is empty —
the docs-only claim, shown rather than asserted.

### E2. Direct parent (raw output)

```text
$ git log --oneline -2 b4a505c
b4a505c docs: add low items fix report corrections evidence
b20170c docs: add notification kit low items fix report 2026-12-09
```

`b20170c` is the direct parent of `b4a505c`; no intermediate commit exists
that could have touched code between them.

### E3. Line-364 quote, with surrounding report lines (verbatim checkable)

The source line (`lib/src/core/local_notification_service.dart:364`):
`    } on Exception {`

The deferral reason as recorded in §5 (this file, lines 411-419 at
`d10ff2a`), pasted verbatim:

> It is intentionally defensive: the P18 warning check must never block or
> fail `initialize()` if reading existing channels throws, so the failure is
> swallowed and init proceeds. A test for it *was considered* during P18: the
> fake plugin would need a throwing `getNotificationChannels` path; it was
> not added because the branch is a one-line swallow with no observable
> behaviour beyond "init still succeeds", which the matching/differing-channel
> tests already imply for the non-throwing paths. Recorded here as a known
> trivial uncovered branch, not a defect; adding the throwing-fake test later
> would close it.

Reversal triggers (this file, F2, lines 508-514 at `d10ff2a`), pasted
verbatim in substance: "(a) the catch gains behaviour beyond the swallow
(logging, retry, rethrow, or a fallback channel read) — then a
throwing-fake test becomes mandatory; (b) a coverage gate or review
requires 100% line coverage — then the throwing-fake test is added even
without behaviour change; (c) a defect is ever traced to this catch
(e.g. a platform `getNotificationChannels` failure masking a real init
problem). Until one of those fires, the deferral stands as recorded."

### E4. Citation list — all 11 items with report line numbers

Report line = line in this file at `d10ff2a` where the concrete citation
appears (§2 unless noted):

| # | Item | Report line | Citation shown there |
| --- | --- | --- | --- |
| 1 | P11 | 314 | `warning without an error omits the suffix`, `warning with an error appends it in parentheses`, `discards warning messages` (`test/core/notification_logger_test.dart:22,30,40`) |
| 2 | P12 | 326 | `CHANGELOG.md:5-8` breaking entry quoted verbatim (entry at `:7`) |
| 3 | P13 | 332 | export counts 23 (`afa0f59`) → 21 (after P12) → 17 (`rg -c '^export'`) |
| 4 | P14 | 337 | before `afa0f59:README.md:410` vs after `README.md:420`, both quoted |
| 5 | P15 | 341 | `rg -n 'extends NotificationsLoaded' …` single hit `notifications_state.dart:57`; reverse grep no output |
| 6 | P16 | 345 | `copyWith clears title, relatedId and payload when passed null` (`test/models/app_notification_test.dart:238`) |
| 7 | P17 | 348 | `throws FormatException when title is not a string` (`:102`), body `:121`, relatedId `:140` |
| 8 | P18 | 353 | README `:76-82`, limits row `:419`, dartdoc `local_notification_service.dart:29-33` quoted; warning possible via `getNotificationChannels()` `:363` |
| 9 | P19 | 365 | `serializes concurrent schedules at the iOS pending limit` (`test/core/local_notification_service_test.dart:731`) |
| 10 | P20 | 370 | logger diff `DebugNotificationLogger` (`afa0f59`) → `NoopNotificationLogger` (HEAD `:99`); tests at `notification_link_test.dart:71,87`, `local_notification_service_test.dart:262` |
| 11 | Example APIs | 545 | Explicit sentence: "The example exercises the curated exports (P13…) and strict `fromJson` (P17) only on valid payloads…, but it does **not** exercise the `copyWith` sentinel clearing (P16) or `fromJson` rejection (P17), and example tests for those two behaviours are **intentionally out of scope**…" (also §7, line 439) |

### E5. Suite meanings, with report line numbers

- **Package suite** (`flutter test --coverage`, repo root): numbers table at
  lines 465-468 ("171 passed, 0 failed, 0 skipped" per the column order
  Passed | Failed | Skipped | Total, heading line 460); meanings spelled
  out at lines 556-560 (F4): "**171 / 0 / 0** means: **171 passed, 0 failed, 0 skipped** (total 171)".
- **Example suite** (`flutter test` in `example/`): same table lines
  465-468; meanings spelled out at lines 561-563 (F4): "**37 / 0 / 0** means: **37 passed, 0 failed, 0 skipped** (total 37)".

### E6. Report-size baseline (which commit, with wc output)

The 29,500-byte / 471-line baseline refers to commit
**`b4a505c4451630b2a91175400239ef58335fa131`** (the corrections commit; the
size was recorded when that commit's tree was the working state before the
F1–F4 follow-up). Raw `wc` output (Git's `wc.exe`), path named
`docs/internal/notification-kit-low-items-fix-report-2026-12-09.md`:

```text
# at b4a505c (detached worktree at that commit):
$ wc -c docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
29500 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
$ wc -l docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
471 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md

# at current state before this section (HEAD d10ff2a tree):
$ wc -c docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
35021 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
$ wc -l docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
565 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
```

### E7. Gap-to-commit mapping

| Gap | Closed by commit |
| --- | --- |
| Original report with P11–P20 results (no addendum yet) | `b20170c` — "docs: add notification kit low items fix report 2026-12-09" |
| Corrections 1–8 (coverage diff, per-item evidence, device reword, SHA mapping, uncovered line, analyze/format, example APIs, full counts) | `b4a505c` — "docs: add low items fix report corrections evidence" |
| F1 — explicit HEAD SHA for re-run metrics | `d10ff2a` — "docs: close low items report evidence gaps F1-F4" |
| F2 — line-364 deferral reason verbatim + reversal triggers | `d10ff2a` (same commit) |
| F3 — per-item citations + example-APIs sentence shown | `d10ff2a` (same commit) |
| F4 — suite names and passed/failed/skipped meanings | `d10ff2a` (same commit) |
| E1–E7 — this pasted-evidence section (raw outputs in-file) | `f012a25` — "docs: paste raw evidence outputs into low items report" (see C2 below) |

No code defect was found while gathering this evidence.

## Closing-evidence section (final verification gates, pasted raw output)

Report-only closing check; no code or test change. Report size before this
section: **42598 bytes / 694 lines**. After (measured after the final
edit):     45315 bytes /       765 lines.

### C1. Literal parent of `b4a505c` (raw output)

```text
$ git cat-file -p b4a505c
tree e6add08daf710988d0d33b0c29b2d776cd13ce41
parent b20170cd34b2ed292fdb73b59cacffdec7bb957f
author Mustafa Sayed <mustafa_620125@oi.edu.eg> 1796825391 +0200
committer Mustafa Sayed <mustafa_620125@oi.edu.eg> 1796825391 +0200

docs: add low items fix report corrections evidence

$ git log --format=%P -1 b4a505c
b20170cd34b2ed292fdb73b59cacffdec7bb957f
```

The literal `parent` line of `b4a505c` is
`b20170cd34b2ed292fdb73b59cacffdec7bb957f` (`b20170c`) — the chain link
itself, not a log listing.

### C2. `f012a25` is docs-only; parent and chain position (raw output)

```text
$ git show --name-only f012a25
commit f012a25b801980a4881402c9d9a94950f02d729e
Author: Mustafa Sayed <mustafa_620125@oi.edu.eg>
Date:   Wed Dec 9 16:26:17 2026 +0200

    docs: paste raw evidence outputs into low items report

docs/internal/notification-kit-low-items-fix-report-2026-12-09.md

$ git log --format=%P -1 f012a25
d10ff2a9d71f679da73fc179382f05e785d89bcb
$ git rev-parse f012a25^
d10ff2a9d71f679da73fc179382f05e785d89bcb

$ git log --oneline b20170c..HEAD
f012a25 docs: paste raw evidence outputs into low items report
d10ff2a docs: close low items report evidence gaps F1-F4
b4a505c docs: add low items fix report corrections evidence
```

`git show --name-only f012a25` lists exactly one path, this report file —
docs-only. The parent SHA of `f012a25` is
`d10ff2a9d71f679da73fc179382f05e785d89bcb` (`d10ff2a`), so `d10ff2a` sits
between `b4a505c` and `f012a25` and the full chain spans
`b20170c → b4a505c → d10ff2a → f012a25` (three commits after `b20170c`,
all report-only by the name-only listings of each).

### C3. Final size at `f012a25` (raw `wc` output)

```text
$ wc -c docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
42598 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
$ wc -l docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
694 docs/internal/notification-kit-low-items-fix-report-2026-12-09.md
```

Run at HEAD `f012a25b801980a4881402c9d9a94950f02d729e` (`git rev-parse HEAD`
in the same session), confirming **42598 bytes / 694 lines** for
`docs/internal/notification-kit-low-items-fix-report-2026-12-09.md` at
`f012a25` — before this closing section was appended.

No code defect was found while gathering this evidence.
