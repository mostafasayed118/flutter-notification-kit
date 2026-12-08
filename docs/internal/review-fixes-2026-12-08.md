# Review fixes report, 2026-12-08

Branch: `feat/review-fixes-2026-12-08`
Base: `master` at `512f9c8`
Code commit: `d82cb91e6392615250224d67676b8945962d2e3a`
Draft PR: https://github.com/mostafasayed118/flutter-notification-kit/pull/6
Status: open draft, not merged. `master` was not changed.

## Diagnostic verdict

The review verdict was accepted: there is no package defect behind the reported
behavior. The gaps were in the demo surface and in the app integration boundary.
This branch closes those gaps without changing the stable package notification
id rule and without changing the bloc pins.

## Build and device

- Debug APK: `example/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `8E957CCB16C04B96D65172127B274E4D9F8D9E658430D863402023CD3DEDAA8F`
- Size: 195,452,548 bytes, measured with `Get-Item` after the run.
- Build: `flutter build apk --debug` in `example/`, after the final source and
  format changes, before the code commit.
- Device: Infinix X6882, serial `13372704AR007777`, Android 14, 1080x2460.
- Install: `adb -s 13372704AR007777 install -r example/build/app/outputs/flutter-apk/app-debug.apk`
- The device sequence started with `adb shell pm clear com.mostafasayed.notification_kit_example`
  so the Hive cache was seeded from scratch. The later checks continued on that
  state, and the inbox read check used the same 13 row seed.

## Red first

Each code fix had a failing test before the implementation. Representative red
outputs from this branch:

- `test/models/notification_kit_config_test.dart`: the IANA region test expected
  `validate` to throw for `Mars/Olympus`, but it returned normally.
- `test/core/local_notification_service_test.dart`: `initialLink` expected
  `isInitialized` to be true, actual `false`.
- `test/core/local_notification_service_test.dart`: `Africa/Nowhere` threw
  `LocationNotFoundException` instead of a `NotificationKitException` naming the
  zone.
- `example/test/demo_app_test.dart`: the unknown route test found 0
  `UnknownRoutePage` widgets.
- `example/test/demo_app_test.dart`: the duplicate link test failed before the
  `_activeLink` guard was added.

The green runs for each area are listed below.

## Phase 1: unique demo ids and per-item cancel

Changes:

- `example/lib/pages/notification_demo_page.dart` keeps a press counter per type
  and shows `demo-<type>-<n>`, so two Show taps on the same type create two
  records. The last id per type is kept for schedule and cancel.
- Each card has a cancel control that resolves the same stable platform id.
- Cancel all also calls `repository.clear()` so the demo unread count returns to
  zero with the platform notifications.
- `lib/src/models/app_notification.dart` was not changed. The package stable id
  remains the FNV-1a 31 bit value from `stableNotificationId(id)`.

Focused test:

```text
flutter test test/notification_demo_page_test.dart
00:03 +12: All tests passed!
```

The file includes `showing the same type twice uses two different ids` and
`cancels one notification from its card`.

Docs: `README.md` now states that repeating the same backend id replaces the
record, that two visible notifications need two ids, and that the demo appends a
press counter to its own ids.

## Phase 2: badge from the unread count

Changes:

- `ScheduledAppNotification` has an optional `badgeNumber`, included in
  `props`, and `schedule()` forwards it to the notification details.
- The demo reads `repository.getUnreadCount()` for Show and Schedule instead of
  using a press counter. Cancel all resets the displayed count to zero.
- The service interface documents the badge behavior.

Focused tests:

```text
flutter test test/models/scheduled_app_notification_test.dart test/core/local_notification_service_test.dart
00:03 +39: All tests passed!
```

Docs: `README.md` explains that the iOS badge should use the repository unread
count, that the iOS badge is the only numeric badge the package sends, and that
the Android launcher badge is controlled by the launcher and the channel
`showBadge` flag. The limits table also lists the iOS badge support.

iOS badge: NOT RUN on this pass, because there is no iOS device or macOS host.

## Phase 3: example inbox

Changes:

- `example/lib/pages/inbox_page.dart` shows the notification list newest first,
  the unread count, a per-item cancel control, and a tap action that marks the
  item read and opens its payload link.
- `example/lib/main.dart` opens the Hive box and seeds 13 demo notifications with
  stable ids `seed-<type>`, so the demo starts with 13 unread rows.
- `example/lib/demo_app.dart` owns `NotificationsCubit`, serves `/inbox`, and
  adds the app bar entry.
- `example/lib/demo_notification_catalog.dart` exposes the set of demo routes so
  link navigation only opens registered screens.
- `example/test/helpers/fake_notification_repository.dart` supports the inbox
  tests.

Focused tests:

```text
flutter test test/inbox_page_test.dart
00:00 +7: All tests passed!

flutter test test/demo_app_test.dart
00:02 +7: All tests passed!
```

Docs: `README.md` and `example/README.md` state that the inbox screen belongs to
the application, not the package, and describe the example wiring.

## Phase 4: stale cache signal and sign out

Changes:

- New public model `NotificationFetchResult` with `notifications` and `isStale`.
- `NotificationRepository.getNotifications()`, `GetNotifications`, and
  `NotificationRepositoryImpl` return the result. The repository sets
  `isStale: true` when the remote fails and the cache serves the rows.
- `NotificationsLoaded` carries `isStale` (default false). `load()` copies it
  from the result, and `markAsRead()` preserves it.
- The inbox shows `Showing cached notifications. You are offline.` when
  `isStale` is true.

Focused tests:

```text
flutter test test/data/notification_repository_impl_test.dart test/presentation/notifications_cubit_test.dart test/domain/usecases_test.dart
00:03 +21: All tests passed!
```

The inbox offline line is covered by
`example/test/inbox_page_test.dart: shows the offline line when the data came from the cache`.

Docs: `README.md` describes the stale flag and the sign out sequence:

```dart
await repository.clear();
await service.cancelAll();
```

The README also explains that calling only one of them leaves stale rows or
signed out notifications behind.

## Phase 5: hardening and limits

Changes:

- `initialLink()` calls `_ensureInitialized()` before reading the launch details,
  so a cold start without an explicit `initialize()` still works.
- `NotificationKitConfig.validate()` rejects a time zone whose region is not in
  the IANA list and names the zone in the error. The city itself is checked by
  the timezone database after `initializeTimeZones()`, and the service wraps
  `LocationNotFoundException` in a `NotificationKitException` that names the
  zone.
- `example/lib/demo_app.dart` tracks the link page that is currently open, so the
  same link is not pushed twice, and it pushes `link.route` so the router can
  reject unknown screens.
- New `example/lib/pages/unknown_route_page.dart` is wired through
  `onUnknownRoute` and shows a fallback page naming the missing route.
- `README.md` adds the unknown route snippet, the `initialLink()` note, and the
  limits table entries for hash collisions, DST normalization, service lifetime,
  and the non-empty title contract.

Focused tests:

```text
flutter test test/models/notification_kit_config_test.dart
00:00 +11: All tests passed!

flutter test test/core/local_notification_service_test.dart --plain-name "initializes the service before reading the launch details"
00:00 +1: All tests passed!

flutter test test/demo_app_test.dart
00:02 +7: All tests passed!
```

## Full gates

All gates ran on the code commit `d82cb91e6392615250224d67676b8945962d2e3a`
after the last code change.

| Gate | Command | Output | Result |
| --- | --- | --- | --- |
| Package analyze | `flutter analyze` | `No issues found! (ran in 13.8s)` | PASS |
| Package format | `dart format --set-exit-if-changed lib test` | `Formatted 40 files (0 changed)`, exit 0 | PASS |
| Package tests | `flutter test --coverage` | `00:11 +116: All tests passed!` | PASS |
| Example analyze | `flutter analyze` | `No issues found! (ran in 8.6s)` | PASS |
| Example format | `dart format --set-exit-if-changed lib test` | `Formatted 13 files (0 changed)`, exit 0 | PASS |
| Example tests | `flutter test` | `00:05 +31: All tests passed!` | PASS |

### Coverage

```text
gate run:   lines_hit=428, lines_found=471, coverage=90.87%
repeat run: lines_hit=427, lines_found=471, coverage=90.66%
```

The package coverage floor is 80 percent. Both runs passed all 116 tests. The
one line difference is nondeterministic coverage collection in the suite, and
both values clear the floor.

### Full suite field

```text
full suite run after last code change: yes
code commit tested: d82cb91e6392615250224d67676b8945962d2e3a
package: 116 passed, 90.87 percent (repeat 90.66 percent)
example: 31 passed
```

No code changed after these runs. The only later commits are docs updates to
this report.

## Device verification, Infinix X6882

| Check | Result | Evidence |
| --- | --- | --- |
| Double Show gives two records and ids | PASS | Two taps on `Show Account activated now` produced `NotificationRecord` ids `1325152653` and `1274819796` on `account_updates`, with the same title and body. These are the stable ids for `demo-account_status-1` and `demo-account_status-2` under the package `stableNotificationId` rule. |
| Per-item cancel leaves the other two | PASS | Added `Order confirmed` as `903697187` on `order_updates`, then tapped `Cancel Account activated`. `1274819796` disappeared; `1325152653` and `903697187` remained, so 2 of 3 stayed. |
| Inbox shows 13 and read updates the count | PASS | Fresh state showed `Unread notifications used for the iOS badge: 13` and the inbox showed `13 unread`. Tapping the first item opened the link page with route `/account/status` and argument `status: active`. Back returned to `12 unread`. |
| Launcher badge and cancel all | CONTRACT RESULT | With repository unread `0`, showing one notification put a numeric badge `1` on the `Notification Kit Demo` icon. Cancel all removed every kit `NotificationRecord` and the badge. The badge reflected the one active notification while the unread count was `0`. The kit sends only the iOS badge; the Android launcher badge is launcher controlled, as the README states. |
| Schedule fires and same-id schedule replaces shown | PASS | Showed `Account activated` as `demo-account_status-3` (`1291597415`, `when=1796740073269`), then scheduled the same type. After 10 seconds the record was still one `1291597415` entry with `when=1796740091025`, and there was no second record. The changed `when` and the single record show the scheduled notification fired onto the existing id. |
| Cancel all | PASS | No `NotificationRecord` for the package remained after tapping cancel all, and the demo unread count was `0`. |
| Channel badge flag | PASS | `dumpsys notification` showed `mId='account_updates'` with `mShowBadge=true`. |
| iOS badge | NOT RUN | No iOS device or macOS host. Not verifiable on Android. |

The platform id mapping used in the table was computed with the package rule:

```text
demo-account_status-1 -> 1325152653
demo-account_status-2 -> 1274819796
demo-account_status-3 -> 1291597415
demo-order_confirmed-1 -> 903697187
```

## Known gaps

- iOS badge and any iOS build: NOT RUN. There is no macOS host or iOS device.
- Android launcher numeric badge: not sent by the kit. The launcher showed `1`
  while the repository unread count was `0`, so the launcher badge cannot be
  used as an unread badge. The README already states this boundary.
- Stale cache offline line on a device: covered by the inbox widget test only.
  The example uses a mock remote that does not fail on demand, so the device run
  did not force a remote failure.
- Notification id collisions: documented in the README, not forced on a device.
  Finding a real FNV collision is out of scope for this pass.
- DST normalization: documented in the README, not exercised with a changing
  device time zone.
- Service lifetime `dispose()`: documented, not device exercised.
- Empty title backend contract: documented, not device exercised.
- Exact alarm refusal: not re-run in this pass. The schedule check ran with exact
  alarms allowed and fired. The earlier device report covers the refusal path.
- Release APK and store packaging: not built. This run used a debug APK only.
