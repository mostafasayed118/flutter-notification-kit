# Review fixes report, 2026-12-08

Branch: `feat/review-fixes-2026-12-08`
Base: `master` at `512f9c8`
Code commits: `d82cb91e6392615250224d67676b8945962d2e3a` (review fixes) and
`63f37237912652ab7db9acc78540ba0079b0539c` (demo fail-remote toggle)
CI-verified head: `4ed6558e8a0a6d55af2dbe6b9aae377eb4b1d591`
Draft PR: https://github.com/mostafasayed118/flutter-notification-kit/pull/6
Status: open draft, not merged. `master` was not changed. CI run #16 is green
on `4ed6558`. The toggle commit, the stale-cache device verification, and the
report cleanups are recorded below. Merge is not approved by this report; the
owner decides.

CI verdict: PASS on run #16 at `4ed6558`. Package gates, Example gates, and
Example Android build all succeeded. Any new head needs its own CI run before
merge; see the CI runs section for the job durations. This report does not
approve the merge.

## Diagnostic verdict

The review verdict was accepted: there is no package defect behind the reported
behavior. The gaps were in the demo surface and in the app integration boundary.
This branch closes those gaps without changing the stable package notification
id rule and without changing the bloc pins.

## Build and device

- Debug APK: `example/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `9F67533A312D4C65E42CBDC9C03CA6335855D5F643B0D6B4F10965D3F186A2F3`
- Size: 195,452,548 bytes, measured with `Get-Item` after the rebuild.
- Build: `flutter build apk --debug` in `example/`, after the toggle source and
  format changes. This is the APK used for the stale-cache device check.
- Device: Infinix X6882, serial `13372704AR007777`, Android 14, 1080x2460.
- Install: `adb -s 13372704AR007777 install -r example/build/app/outputs/flutter-apk/app-debug.apk`
- The device sequence started with `adb shell pm clear com.mostafasayed.notification_kit_example`
  so the Hive cache was seeded from scratch. The later checks continued on that
  state, and both the first inbox run and the stale-cache check used the same 13
  row seed.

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
  `props`, and `schedule()` forwards it to the iOS and macOS
  `DarwinNotificationDetails`. The Android details have no badge number field.
- The demo reads `repository.getUnreadCount()` for Show and Schedule instead of
  using a press counter. Cancel all resets the displayed count to zero.
- The service interface documents the badge behavior.

Focused tests:

```text
flutter test test/models/scheduled_app_notification_test.dart test/core/local_notification_service_test.dart
00:03 +39: All tests passed!
```

Badge forwarding evidence:

- `test/core/local_notification_service_test.dart:401` has the test
  `forwards the badge number on iOS`. The assertion at line 418 is
  `expect(details['badgeNumber'], 7);`. The `details` map is the
  `platformSpecifics` argument of the `zonedSchedule` call with the iOS plugin
  selected, so the expected value `7` is asserted on the iOS payload. This is
  not a generic passthrough check.
- `test/core/local_notification_service_test.dart:356` has
  `sends Darwin details, badge and sound on iOS`, with the same assertion at
  line 375 against the iOS `show` payload.
- Fresh run: `flutter test test/core/local_notification_service_test.dart`
  returned `00:00 +35: All tests passed!`

Phase 2 device status: forwarded in code (unit tested), not device-verified.
`badgeNumber` is an iOS-only Darwin field with no visible effect on Android, so
the Android device run cannot verify it. Device verification of `badgeNumber`
requires an iPhone, which is a known gap. The Android run does not verify it.

Docs: `README.md` and `example/README.md` state the badge facts:

1. The kit sends a numeric badge only through the iOS `badgeNumber`.
2. On Android, the launcher shows its own badge driven by the active
   notifications and the channel `showBadge` flag.
3. On the tested device (Infinix X6882), one posted notification showed badge
   `1` while the repository unread count was `0`. That is observed behavior on
   that device, not a kit defect, and the launcher badge is not an unread badge.

The in-app unread badge comes from the repository unread count.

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
The device check for this line is verified. See the 'Stale cache on a device,
verified' section below.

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

All gates ran after the last code change, which is
`63f37237912652ab7db9acc78540ba0079b0539c`.

| Gate | Command | Output | Result |
| --- | --- | --- | --- |
| Package analyze | `flutter analyze` | `No issues found! (ran in 22.9s)` | PASS |
| Package format | `dart format --set-exit-if-changed lib test` | `Formatted 40 files (0 changed)`, exit 0 | PASS |
| Package tests | `flutter test --coverage` | `00:08 +117: All tests passed!` | PASS |
| Example analyze | `flutter analyze` | `No issues found! (ran in 20.3s)` | PASS |
| Example format | `dart format --set-exit-if-changed lib test` | `Formatted 13 files (0 changed)`, exit 0 | PASS |
| Example tests | `flutter test` | `00:06 +33: All tests passed!` | PASS |

### Coverage

```text
lines_hit=429, lines_found=472, coverage=90.89%
```

The package coverage floor is 80 percent. The run passed all 117 tests. The
earlier report recorded 428/471 at 90.87 percent on the pre-toggle code; this
run records 429/472, one more covered line and one more found line. The count
is from a single run and clears the floor.

### Full suite field

```text
full suite run after last code change: yes
code commit tested: 63f37237912652ab7db9acc78540ba0079b0539c
package: 117 passed, 90.89 percent
example: 33 passed
```

No code changed after these runs. The report commit is docs only, and the APK
used for the device check was built from this same source state.

## CI runs

The workflow is `.github/workflows/ci.yml`. It runs three jobs on every push:
Package gates, Example gates, and Example Android build. The concurrency group
is `ci-${{ github.ref }}` with `cancel-in-progress: true` at lines 12 to 14, so
a new push cancels the previous run on the same branch. A cancelled run is not
a failure.

| Run | Head | Status | Result | Window (UTC) | URL |
| --- | --- | --- | --- | --- | --- |
| #10 | `d82cb91` | completed | cancelled by concurrency | 14:33:01 to 14:36:28 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48082727643 |
| #11 | `2ce8214` | completed | cancelled by concurrency | 14:36:12 to 14:39:11 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48083363461 |
| #12 | `c5d9c26` | completed | success | 14:38:54 to 14:43:51 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48083901253 |
| #13 | `708f82f` | completed | success | 14:58:59 to 15:03:24 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48087907471 |
| #14 | `98bb5c2` | completed | success | 15:45:07 to 15:49:35 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48097386673 |
| #15 | `0272143` | completed | success | 16:53:06 to 16:57:30 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48111459382 |
| #16 | `4ed6558` | completed | success | 17:04:15 to 17:08:16 | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48113753915 |

The CI job durations overlap, so the wall-clock total is authoritative, not the sum of the job durations.

Run #12 jobs:

| Job | Result | Duration | Window (UTC) |
| --- | --- | --- | --- |
| Package gates | success | 61s (1m 1s) | 14:39:13 to 14:40:14 |
| Example gates | success | 47s | 14:39:13 to 14:40:00 |
| Example Android build | success | 278s (4m 38s) | 14:39:13 to 14:43:51 |

Run #12 total: 4m 57s.

Run #13 jobs:

| Job | Result | Duration | Window (UTC) |
| --- | --- | --- | --- |
| Package gates | success | 52s | 14:59:02 to 14:59:54 |
| Example gates | success | 1m 3s | 14:59:02 to 15:00:05 |
| Example Android build | success | 4m 22s | 14:59:02 to 15:03:24 |

Run #13 total: 4m 25s. The three jobs overlap, so the wall-clock total is the
authoritative duration; adding the job durations counts the shared window three
times. The only warnings observed in the checked job logs are the Node.js 20
deprecation warnings for `actions/checkout@v4`. They are warnings, not
failures. The run result is success.

Run #14 jobs:

| Job | Result | Duration | Window (UTC) |
| --- | --- | --- | --- |
| Package gates | success | 57s | 15:45:09 to 15:46:06 |
| Example gates | success | 51s | 15:45:09 to 15:46:00 |
| Example Android build | success | 4m 26s | 15:45:09 to 15:49:35 |

Run #14 total: 4m 28s.

CI verdict: PASS on run #16 at `4ed6558`. Run #16 is recorded in the CI runs
section below. Confirm the latest run before merge.

## Docs-only commits after the first code commit

The full suite for the original fixes ran on `d82cb91`. These later commits
were checked from the diff, not from the messages:

```text
git show --stat --oneline 2ce8214
2ce8214 docs: add review fixes run report
 docs/internal/review-fixes-2026-12-08.md | 268 +++++++++++++++++++++++++++++++
 1 file changed, 268 insertions(+)

git show --stat --oneline c5d9c26
c5d9c26 docs: record coverage repeat in review report
 docs/internal/review-fixes-2026-12-08.md | 14 ++++++++------
 1 file changed, 8 insertions(+), 6 deletions(-)

git show --stat --oneline 708f82f
708f82f docs: correct review report and badge wording
 README.md                                |  18 +-
 docs/internal/review-fixes-2026-12-08.md | 274 +++++++++++++++++++++++++++---
 example/README.md                        |   8 +-
 3 files changed, 266 insertions(+), 34 deletions(-)
```

The first two commits touch only `docs/internal/review-fixes-2026-12-08.md`.
`708f82f` touches the two README files and the report. Zero package or example
source files changed in the three commits. The new code commit `63f3723` is the
last code change and is covered by the full gates above.

## Badge behavior and code search

Command and scope:

```text
rg -n -i "badge|groupkey|setasgroupsummary|showbadge" lib example\lib
```

Output, 32 lines:

```text
example\lib\main.dart:30:  // Prime the cache so the demo badge starts from the seeded unread count.
lib\src\models\scheduled_app_notification.dart:15:    this.badgeNumber,
lib\src\models\scheduled_app_notification.dart:27:  /// Optional iOS app icon badge number applied when the notification fires.
lib\src\models\scheduled_app_notification.dart:28:  final int? badgeNumber;
lib\src\models\scheduled_app_notification.dart:35:    badgeNumber,
example\lib\pages\notification_demo_page.dart:55:  Future<int> _readBadgeNumber() async {
example\lib\pages\notification_demo_page.dart:122:    final badgeNumber = await _readBadgeNumber();
example\lib\pages\notification_demo_page.dart:127:        badgeNumber: badgeNumber,
example\lib\pages\notification_demo_page.dart:142:      final badgeNumber = await _readBadgeNumber();
example\lib\pages\notification_demo_page.dart:162:          badgeNumber: badgeNumber,
example\lib\pages\notification_demo_page.dart:268:                'Unread notifications used for the iOS badge: $_unreadCount',
example\lib\pages\notification_demo_page.dart:301:                'Android launcher badges depend on the device launcher. Only '
example\lib\pages\notification_demo_page.dart:302:                'the iOS badge number is sent by the example.',
lib\src\models\notification_channel_config.dart:17:    this.showBadge = true,
lib\src\models\notification_channel_config.dart:43:  /// Whether the notification may update the app badge.
lib\src\models\notification_channel_config.dart:44:  final bool showBadge;
lib\src\models\notification_channel_config.dart:55:    showBadge,
lib\src\core\local_notification_service.dart:43:  /// [badgeNumber] updates the iOS app icon badge when provided.
lib\src\core\local_notification_service.dart:44:  Future<void> show(AppNotification notification, {int? badgeNumber});
lib\src\core\local_notification_service.dart:48:  /// [ScheduledAppNotification.badgeNumber] updates the iOS app icon badge
lib\src\core\local_notification_service.dart:140:        requestBadgePermission: false,
lib\src\core\local_notification_service.dart:145:        requestBadgePermission: false,
lib\src\core\local_notification_service.dart:165:  Future<void> show(AppNotification notification, {int? badgeNumber}) async {
lib\src\core\local_notification_service.dart:172:      notificationDetails: _detailsFor(channel, badgeNumber: badgeNumber),
lib\src\core\local_notification_service.dart:208:          badgeNumber: scheduled.badgeNumber,
lib\src\core\local_notification_service.dart:322:          showBadge: channel.showBadge,
lib\src\core\local_notification_service.dart:330:    int? badgeNumber,
lib\src\core\local_notification_service.dart:345:        channelShowBadge: channel.showBadge,
lib\src\core\local_notification_service.dart:349:        presentBadge: channel.showBadge,
lib\src\core\local_notification_service.dart:352:        badgeNumber: badgeNumber,
lib\src\core\local_notification_service.dart:356:        presentBadge: channel.showBadge,
lib\src\core\local_notification_service.dart:359:        badgeNumber: badgeNumber,
```

What the output shows:

- No `groupKey` and no `setAsGroupSummary` match in `lib/` or `example/lib/`.
  The kit does not set a group key and does not post a summary notification.
- `badgeNumber` appears in `lib/src/models/scheduled_app_notification.dart:15,
  28,35` and in `lib/src/core/local_notification_service.dart:43,44,48,165,
  172,208,330,352,359`. The only payload assignment is in
  `DarwinNotificationDetails` at lines 352 (iOS) and 359 (macOS). The Android
  `AndroidNotificationDetails` at lines 334 to 346 has `channelShowBadge` at
  line 345 and no numeric badge field.
- `showBadge` is the channel flag in
  `lib/src/models/notification_channel_config.dart:17,44,55`, used in channel
  creation at `lib/src/core/local_notification_service.dart:322`, as
  `channelShowBadge` at line 345, and as `presentBadge` at lines 349 and 356.
- No persistent or ongoing notification. The second command
  `rg -n -i "ongoing|persistent|setongoing|summary|setasgroupsummary|groupkey" lib example\lib`
  returned no matches (exit 1).

Dumpsys note: `notif.txt` at 2026-12-08T14:26:25Z contains one
`NotificationRecord` with `id=2147483647 tag=ranker_group` and
`groupKey=ranker_group` for the package. Its flags are `0x710`, which include
`FLAG_GROUP_SUMMARY` (0x200) and `FLAG_AUTOGROUP_SUMMARY` (0x400). This is
Android's notification ranker summary, not a kit notification. The kit code has
no group key or summary call, and the kit records in the same capture are
`id=1325152653 tag=null` on `account_updates` and `id=903697187 tag=null` on
`order_updates`. The system summary is platform behavior that groups the kit
notifications for ranking.

Badge wording sweep:

- `rg -n -i "device[- ]verified|verified on (a )?device|verified on the (tested )?device|badgeNumber[^\n]*(device|verified)|(device|verified)[^\n]*badgeNumber" README.md example\README.md docs lib example\lib test example\test`
  returned only the negative disclaimers in this report (`not device-verified`)
  and no positive claim that `badgeNumber` was verified on a device. The earlier
  `docs/internal/final-report.md` and `docs/internal/phase-2-report.md` are
  historical reports from passes without a device; they say the Android
  launcher badge was not tested in those passes and do not claim device
  verification.
- `git log -i --grep=badgeNumber --grep=verified --grep=device master..feat/review-fixes-2026-12-08`
  returned no commits, so no branch commit message claims device verification.
- There is no `CHANGELOG.md`.

## Device verification, Infinix X6882

Device: Infinix X6882, serial `13372704AR007777`, Android 14, 1080x2460.
Package: `com.mostafasayed.notification_kit_example`.
The timestamps below are UTC file times of the saved captures on the run
machine. The captures are not committed. The ids, `when` values, package, and
timestamps are recorded here so the observations can be audited from this
report.

| Check | Result | Evidence |
| --- | --- | --- |
| Double Show and per-item cancel | PASS | The session output recorded two Show taps on `Account activated now` with ids `1325152653` and `1274819796`, then `Order confirmed` added `903697187`, then `Cancel Account activated` left `1325152653` and `903697187`, 2 of 3. `notif.txt` at 14:26:25Z shows `1325152653` (`account_updates`, `tag=null`, `when=1796739962008`) and `903697187` (`order_updates`, `tag=null`, `when=1796739979723`); `1274819796` is absent. The pre-cancel capture that showed `1274819796` was not saved, so the existence of that id before the cancel rests on the session observation, not on a saved capture. |
| Inbox shows 13 and read updates the count | PASS | `inbox.xml` at 14:27:01Z shows `13 unread`. `link.xml` at 14:27:16Z shows `Notification link`, `/account/status`, and `status: active`. `inbox2.xml` at 14:27:20Z shows `12 unread` after returning. |
| Launcher badge and cancel all | CONTRACT RESULT | `final.txt` at 14:29:46Z shows `Unread notifications used for the iOS badge: 0` and `All notifications cancelled.` One notification was then posted. `home.png` at 14:32:01Z shows badge `1` on the `Notification Kit Demo` launcher icon while the repository unread count was `0`. `home2.png` at 14:32:22Z shows the badge gone, and `final2.txt` at 14:32:22Z shows no kit `NotificationRecord`. The badge tracked the active notification, not the repository unread count. This is observed launcher behavior on this device, not a kit defect and not a general rule that the launcher badge equals unread. |
| Schedule and same-id replacement | PASS | `before.txt` at 14:27:56Z shows one `1291597415` record on `account_updates` with `when=1796740073269`. `mid.txt` at 14:28:05Z still shows `when=1796740073269`. `after.txt` at 14:28:19Z shows the same single `1291597415` record with `when=1796740091025`, and no second `1291597415` record. The changed `when` and the single record show the schedule re-scheduled onto the same id; firing and display were not directly observed. Evidence that would upgrade the claim: a device log or a screenshot at fire time showing the scheduled notification posted. |
| Channel badge flag | PASS | `notif.txt` at 14:26:25Z, line 6436, shows `mId='account_updates'` with `mShowBadge=true`. The `order_updates` channel at line 80 also shows `mShowBadge=true`. |
| Cancel all | PASS | `cleared.txt` at 14:28:34Z has no kit `NotificationRecord`. `final2.txt` at 14:32:22Z also has no kit `NotificationRecord`. `final.txt` at 14:29:46Z shows `All notifications cancelled.` and unread `0`. |
| iOS badge | NOT RUN | No iOS device or macOS host. Phase 2 is forwarded in code (unit tested), not device-verified. Not verifiable on Android. |

The platform id mapping used in the table was computed with the package rule:

```text
demo-account_status-1 -> 1325152653
demo-account_status-2 -> 1274819796
demo-account_status-3 -> 1291597415
demo-order_confirmed-1 -> 903697187
```

## Stale cache on a device, verified

The device check ran on 2026-12-08 with the toggle in place and passes.

### Toggle implementation

- `MockNotificationRemoteDataSource.failOnDemand` defaults to false.
  `fetchNotifications` reads it at fetch time at
  `lib/src/data/datasources/mock_notification_remote_data_source.dart:37` and
  throws `NotificationFetchException('Mock failure requested.')`.
- `example/lib/main.dart` constructs one live mock instance and passes it to
  `NotificationKitDemoApp`, which passes it to `NotificationDemoPage`. The
  `Fail remote fetch (demo only)` switch with key `fail-remote-toggle` flips
  that instance, which is the same instance `NotificationRepositoryImpl` and
  `NotificationsCubit` use.
- The feature is demo only and off by default. `rg -n "failOnDemand" lib example\lib`
  returned only the mock definition and fetch read plus the demo switch setter:
  `lib/src/data/datasources/mock_notification_remote_data_source.dart:27` and
  `:37`, and `example/lib/pages/notification_demo_page.dart:267` and `:269`.
- Red first: the new mock test failed to compile before the flag existed
  (`The getter 'failOnDemand' isn't defined`). The new inbox test failed on the
  same missing setter before the implementation. The new demo page test failed
  with `No named parameter with the name 'mockRemote'` and the same missing
  getter. The tests passed after the implementation.
- New tests:
  - `test/data/mock_notification_remote_data_source_test.dart`: the flag is
    false by default, flips after construction, throws on fetch, and recovers
    when flipped back.
  - `example/test/inbox_page_test.dart`: the real repository returns 13 rows
    with `isStale` false, then 13 identical rows with `isStale` true after the
    flag flips, and the inbox renders the offline line and 13 list tiles.
  - `example/test/notification_demo_page_test.dart`: tapping the demo switch
    flips the same live mock instance to true.

### Device evidence

Package: `com.mostafasayed.notification_kit_example`.
Device: Infinix X6882, serial `13372704AR007777`, Android 14, 1080x2460.
Install and cache reset: the APK above was installed with `adb install -r`,
then `adb shell pm clear` returned `Success`. The app was launched with
`adb shell monkey -p com.mostafasayed.notification_kit_example -c android.intent.category.LAUNCHER 1`.
The 13 seed rows come from `example/lib/main.dart`, which primes the Hive cache
at startup. Captures are saved under
`C:\Users\ASUS\AppData\Local\Temp\stale-cache-2026-12-08\` and are not
committed.

| Case | Result | Evidence |
| --- | --- | --- |
| Toggle off, first inbox load | PASS | `inbox_off.xml` at 15:39:53Z shows `13 unread`, the first 8 of 13 rows, and no offline line. `inbox_off_bottom.xml` at 15:40:15Z adds the remaining 5 rows; the top and bottom dumps union to 13 unique rows. |
| Toggle on flips the live mock | PASS | The switch dump `demo_on.xml` at 15:40:31Z shows `checked=true` on the `Fail remote fetch (demo only)` switch. |
| Toggle on, refetch | PASS | `inbox_on.xml` at 15:40:36Z shows `Showing cached notifications. You are offline.`, `13 unread`, and the same first 8 rows. `inbox_on_bottom.xml` at 15:40:50Z shows the same remaining 5 rows and the offline line. The off and on row sets are equal: 13 unique rows each, zero symmetric difference. |
| Toggle off again, refetch | PASS | The switch dump `demo_off_again.xml` at 15:41:04Z shows `checked=false`. `inbox_off_again.xml` at 15:41:10Z shows `13 unread`, the same first 8 rows, and zero offline lines. |

Dump excerpt from `inbox_on.xml` (content descriptions):

```text
desc=[Showing cached notifications. You are offline.] bounds=[48,336][1032,396]
desc=[13 unread] bounds=[48,444][1032,504]
desc=[تم تفعيل حساب الصيدلية
حساب صيدلية النور اتفعل. تقدر تبدأ تستقبل طلبات المرضى.] bounds=[0,552][1080,810]
desc=[تم تأكيد الطلب ORD-1042
المخزن أكد طلبك. جاري تجهيز الأصناف.] bounds=[0,810][1080,1026]
```

The off and on capture files differ in bytes but the extracted row sets are
identical: 13 unique titles and bodies each. The inbox lists 8 rows at the top
and 5 more after scrolling; the union of the two captures per case is the full
13 row cache. The offline line appears only in the toggle-on case and
disappears after the toggle is turned off again.

No stale-cache blocker remains on this device. A first attempt earlier on
2026-12-08 was blocked because adb did not see the device; after the device was
connected, the check above ran to completion.

## Known gaps

- iOS badge and any iOS build: NOT RUN. There is no macOS host or iOS device.
  Phase 2 `badgeNumber` is forwarded in code (unit tested), not
  device-verified.
- Android launcher numeric badge as an unread indicator: not provided by the
  kit. On the tested Infinix X6882, badge `1` appeared with unread `0`; this is
  platform behavior described in the badge section. The launcher badge is not
  an unread badge.
- Schedule firing and display: not directly observed. The saved captures show
  same-id replacement with one record and a changed `when`. A device log or a
  fire-time screenshot would upgrade the claim.
- The pre-cancel dumpsys capture for `1274819796` was not saved. The
  post-cancel capture at 14:26:25Z is saved and shows the two remaining ids.
  The per-item cancel verdict rests on the session observation plus that
  capture.
- Notification id collisions: documented in the README, not forced on a device.
  Finding a real FNV collision is out of scope for this pass.
- DST normalization: documented in the README, not exercised with a changing
  device time zone.
- Service lifetime `dispose()`: documented, not device exercised.
- Empty title backend contract: documented, not device exercised.
- Exact alarm refusal: not re-run in this pass. The schedule check ran with
  exact alarms allowed and the same-id replacement was observed. The earlier
  device report covers the refusal path.
- Release APK and store packaging: not built. This run used a debug APK only.

## PR status

- PR: #6, open draft, base `master`, CI-verified head `4ed6558` (run #16).
- CI: PASS on run #14 at `98bb5c2` (48097386673), on run #15 at `0272143`
  (48111459382), and on run #16 at `4ed6558` (48113753915). The PR body records
  the latest run.
- Merge: not approved by this report. The owner merges. The stale cache device
  check is verified on 2026-12-08 and no longer blocks the merge.
This report is verified through run #16; the PR body is authoritative for the latest run.
