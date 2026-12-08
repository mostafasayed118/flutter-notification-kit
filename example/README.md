# Notification kit example

Device harness for the `flutter_notification_kit` package in the parent
directory. It fires the 13 pharmacy notification types used as the demo
configuration: 10 pharmacist types and 3 patient types.

Everything here is local notification behavior. The example has no push
provider, no Firebase, no backend, and no network calls.

## Run it

```sh
flutter pub get
flutter run
```

The package is consumed with a path dependency on `../`, so edit the package
sources and hot restart the example to try a change.

## What the screen does

- Shows the current notification permission and explains why the app asks
  before triggering the Android 13 runtime request.
- Has a show button per type. Each tap sends one local notification with a new
  demo id, so two taps on the same type create two separate notifications. The
  iOS badge number is the repository unread count, not a press counter.
- Has a schedule button per type. It schedules the notification 10 seconds
  ahead, after checking the Android exact alarm permission, and forwards the
  same unread count as the badge number.
- Has a cancel button per card that cancels the last notification shown for
  that type, plus a cancel all action in the app bar.
- Opens the inbox from the app bar. The inbox reads through
  `NotificationsCubit` and `NotificationRepositoryImpl`, shows the 13 seeded
  types newest first, marks an item read and opens its link on tap, cancels one
  item at a time, and shows an offline line when the load came from the Hive
  cache after a remote failure.
- Opens a stand in page for the route carried in the notification payload when
  a notification is tapped, both on cold start and while the app runs. A route
  that is not one of the 13 demo routes shows a fallback page instead of
  throwing, and the same link is not pushed twice.

The permission explanation, permission states, scheduling behavior, and the
per-card cancel live in `lib/pages/notification_demo_page.dart`. The inbox lives
in `lib/pages/inbox_page.dart`. Link navigation, duplicate suppression, and the
unknown route fallback live in `lib/demo_app.dart`. `lib/main.dart` opens the
Hive box and seeds `MockNotificationRemoteDataSource` with the 13 types. The 13
types, their channels, routes, and payloads are in
`lib/demo_notification_catalog.dart`.

### Debug-only fail-remote toggle

The demo page has a `Fail remote fetch (demo only)` switch. It is off by
default. The switch flips `failOnDemand` on the live
`MockNotificationRemoteDataSource` that `lib/main.dart` injects into the
repository, so the next inbox load throws from the mock. The repository then
falls back to the Hive cache and the inbox shows
`Showing cached notifications. You are offline.` with the cached rows.

This control is for device verification of the cache fallback only. It is not
enabled by default and it does not change the production package behavior.

## Notification sounds

The package does not bundle sounds. The example app owns four short chimes:

| Channel sound name | iOS bundle file | Android raw resource |
| --- | --- | --- |
| `chime` | `ios/Runner/chime.wav` | `android/app/src/main/res/raw/chime.mp3` |
| `success` | `ios/Runner/success.wav` | `android/app/src/main/res/raw/success.mp3` |
| `alert` | `ios/Runner/alert.wav` | `android/app/src/main/res/raw/alert.mp3` |
| `error` | `ios/Runner/error.wav` | `android/app/src/main/res/raw/error.mp3` |

The wav files are listed in the Runner target resources in
`ios/Runner.xcodeproj/project.pbxproj`. The mp3 files are picked up by
filename from `res/raw`.

To regenerate them:

```sh
python3 tools/generate_sounds.py
ffmpeg -y -i example/ios/Runner/chime.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/chime.mp3
ffmpeg -y -i example/ios/Runner/success.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/success.mp3
ffmpeg -y -i example/ios/Runner/alert.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/alert.mp3
ffmpeg -y -i example/ios/Runner/error.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/error.mp3
```

The script lives in the repository root, not inside the example, because it is
a development tool for the demo assets.

## Android setup in this example

- `android/app/src/main/AndroidManifest.xml` declares `RECEIVE_BOOT_COMPLETED`
  and `SCHEDULE_EXACT_ALARM`, and registers the plugin scheduled notification
  receiver and boot receiver.
- `android/app/build.gradle.kts` enables core library desugaring, which
  `flutter_local_notifications` requires for scheduled notifications.
- The notification icon is `res/drawable/ic_stat_notification_kit.xml`, a white
  silhouette. Android status bar icons must be white on transparent.
- `compileSdk` is raised to 37 because the plugin's transitive
  `androidx.core 1.19.0` requires it. `targetSdk` stays at the Flutter default.

Android 13 and newer need the runtime `POST_NOTIFICATIONS` permission. The
screen explains the request before showing the system dialog, and offers a
button that opens system settings after a permanent denial.

Android 14 and newer restrict exact alarms. When
`canScheduleExactNotifications()` is false the example calls
`requestExactAlarmsPermission()`, which opens the system screen for the app.
If the user refuses, the schedule action stops and explains why. Devices that
deny exact alarms can still use inexact scheduling, but this demo intentionally
does not fall back silently.

## iOS setup in this example

- `ios/Runner/AppDelegate.swift` sets
  `UNUserNotificationCenter.current().delegate` so notifications are presented
  while the app is in the foreground. This is the documented plugin snippet for
  the current Flutter template, which uses the UIScene lifecycle.
- The four wav files are bundled as Runner resources.
- The example does not register notification actions, so it does not install
  the plugin registrant callback used for action isolates.

iOS keeps at most 64 pending local notifications per app. The package enforces
that limit through `NotificationSchedulePolicy` and throws
`NotificationKitException` when a schedule would exceed it. The demo schedules
one notification at a time, so it never reaches the limit.

The example is source reviewed on Windows. A real iOS build requires macOS and
Xcode and was not run here.

## Platform limits worth knowing

- Samsung devices cap pending alarms at 500 per app at the system level. The
  package policy caps iOS at 64 and does not enforce the Android device cap, so
  apps that schedule many notifications on Samsung must track their own budget.
- OEM battery managers can delay or drop scheduled notifications after the app
  is backgrounded or killed. Test on the target devices and tell users how to
  exempt the app from battery optimization when the app depends on reminders.
- The iOS app icon badge is driven by `badgeNumber`, which this example sends.
  The kit sends no numeric Android badge. On Android, the launcher shows its own
  badge driven by the active notifications and the channel `showBadge` flag. On
  the tested device (Infinix X6882), one posted notification showed badge `1`
  while the repository unread count was `0`: observed behavior on that device,
  not a kit defect, and not an unread badge. The in-app unread count still comes
  from the repository.

## Tests

```sh
flutter test
flutter analyze
dart format --set-exit-if-changed lib test
```

The widget tests use a fake `LocalNotificationService`, so they run on any
platform and never touch plugin channels.
