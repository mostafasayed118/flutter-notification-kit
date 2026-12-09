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

Device present and used (no NEEDS DEVICE outstanding for this session):
Infinix X6882, Android 14, serial `13372704AR007777`. Built the example debug
APK (195,452,548 bytes), `adb install -r` succeeded, launched
`.MainActivity`; `topResumedActivity` shows the example activity and the
pulled screenshot shows the demo rendered with "Notifications are allowed".
Filtered logcat had 0 lines matching fatal/unhandled/kit-warning patterns —
the P18 channel read runs at startup without crashing (its warning is silent
by default after P20's noop default, by design). No keyevent 26 was used (none
was needed). iOS/macOS on-device behaviour was not exercised in this session.

## Remaining work

- Nothing outstanding for P11–P20. Coverage stands at 562/563 (99.82%); the
  one uncovered line is the defensive catch `return` noted above.
- By instruction this session is local-only: branch
  `fix/notification-kit-low-items-2026-12-09` is unpushed with no PR. Next step
  when the owner decides: push window + PR (CI iOS/Android build jobs then
  provide the off-device gates not run here).
- NEEDS DEVICE: none for the fixes in this session; iOS/macOS device checks
  remain owner/CI-gated if wanted before release.
