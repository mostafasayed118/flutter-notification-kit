# flutter_notification_kit

Package version: 0.4.0.

Reusable local notification toolkit for Flutter apps. It wraps
`flutter_local_notifications` behind one service interface, adds channel and
permission helpers, a schedule policy, rolling-window pre-scheduling with a
missed-reminder detector, device capability and OEM reliability helpers,
deep link parsing, an optional cached inbox, and a Cubit for the inbox screen.

Local notifications only. The package has no push provider, no Firebase, no
backend, and no network calls. Notification `type` is an application defined
string, so each app keeps its own vocabulary.

- Flutter >= 3.44
- Dart ^3.14.0
- Android and iOS

## Compatibility notes

- The Dart and Flutter floors above are the ones in `pubspec.yaml`. The bloc family is pinned to bloc 9.2.2, flutter_bloc 9.1.2, and bloc_test 10.0.1.
- http 1.6.0 appears in the resolved dependency graph as a transitive dependency through timezone 0.11.2. It is used only in timezone's browser.dart, a web-only path that is never compiled for Android or iOS. No package code imports http, and the package makes no network calls on the shipped mobile targets.

## Install

The package is not published on pub.dev yet. Depend on the repository:

```yaml
dependencies:
  flutter_notification_kit:
    git:
      url: https://github.com/mostafasayed118/flutter-notification-kit.git
```

For local development, use a path dependency:

```yaml
dependencies:
  flutter_notification_kit:
    path: ../flutter-notification-kit
```

## Quick start

### 1. Describe your channels and types

```dart
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

const config = NotificationKitConfig(
  androidIcon: 'ic_stat_notification',
  defaultChannelId: 'order_updates',
  timeZoneName: 'Africa/Cairo',
  channels: <NotificationChannelConfig>[
    NotificationChannelConfig(
      id: 'order_updates',
      name: 'Order updates',
      description: 'Order confirmations and status changes',
      soundName: 'chime',
      importance: NotificationImportance.high,
    ),
    NotificationChannelConfig(
      id: 'promotions',
      name: 'Promotions',
      description: 'Approved warehouse promotions',
      soundName: 'alert',
    ),
  ],
  channelByType: <String, String>{
    'order_confirmed': 'order_updates',
    'promotion': 'promotions',
  },
);
```

`channels` are created on Android during `initialize()`. Android creates each
channel once: changing a channel's settings in code after its id already
exists on a device does nothing. Ship a new channel id, or reinstall the app,
to apply changed channel settings. During initialization the adapter compares
existing Android channels with the configured ones and logs a warning through
its `NotificationLogger` when a channel id already exists with different
settings. `channelByType` picks a channel per notification type and falls
back to `defaultChannelId`. `knownTypes` is informational only: the kit
never filters or drops notifications by it, and it does not gate link
opening. Route allowlisting is the host router's job (see section 6).
`NotificationChannelConfig.visibility` defaults to
`NotificationLockScreenVisibility.private`, so lock screens redact
notification content unless a channel explicitly opts into `public`.
Keep channel ids stable across releases because Android treats a new
id as a new user visible channel.

`timeZoneName` must be an IANA name such as `Africa/Cairo`. `validate()` rejects
malformed names and unknown IANA regions, and initialization wraps an unknown
city name in a `NotificationKitException` that names the zone. It is required
only while scheduling is enabled; see "Apps that never schedule" below.

### 2. Create and initialize the service

```dart
import 'package:flutter_notification_kit/src/core/local_notification_service.dart';

final LocalNotificationService service = FlutterLocalNotificationService(
  config: config,
);

await service.initialize();
```

Initialization loads the time zone database, configures the platform plugin,
and creates the Android channels. It does not prompt for permission. The
adapter is idempotent, so calling it twice is safe. The service logger
defaults to `NoopNotificationLogger`, like the data and presentation
defaults; pass `DebugNotificationLogger()` to see warnings, including the
existing-channel mismatch warning described above.

### 3. Ask for permission at the right moment

```dart
final status = await service.permissionStatus();
if (status != NotificationPermissionStatus.granted) {
  // Passive status read (screen open, resume, refresh): show neutral
  // "notifications are off" copy with an enable button. Never claim a
  // permanent denial from this read, and never route to Settings from
  // it: on Android a status check cannot distinguish a permanent
  // denial from a plain denial (platform limit, see below).
  //
  // When the user taps your enable button, explain first, then ask:
  final updated = await service.requestPermission();
  if (updated == NotificationPermissionStatus.permanentlyDenied) {
    // Only a request result may route to Settings.
    await service.openNotificationSettings();
  }
  // granted: continue normally.
  // denied: keep the neutral copy and the enable button.
}
```

Android 13 and newer require the runtime notification permission. Always
explain why the app needs it before the system dialog, and offer a settings
button after a permanent denial. iOS permission is requested the same way
through the plugin.

Platform limit (decided 2026-12-12, D4-DETECT): a passive
`permissionStatus()` read must not be treated as a permanent-denial
verdict. On Android, `permission_handler_android` reports a permanently
denied POST_NOTIFICATIONS permission through the status path exactly like
a never-requested or just-denied one; only the `requestPermission()` path
resolves to `permanentlyDenied` (and returns it immediately, with no
dialog, when the permission is permanently denied). Do not persist a
permanently-denied verdict or an "asked before" flag to work around this:
a stored verdict goes stale when the user changes Settings or reinstalls
the app, and upstream guidance is never to persist the verdict. Keep the
passive copy neutral, call `requestPermission()` only from a user tap on
your enable action, and branch on that result: granted continues, denied
keeps the neutral explainer with retry, permanentlyDenied offers the
Settings path. Never call `requestPermission()` from screen open,
resume, or refresh.

### 4. Show a notification

```dart
final notification = AppNotification(
  id: 'order-1042',
  title: 'Order confirmed',
  body: 'Warehouse confirmed order ORD-1042.',
  type: 'order_confirmed',
  relatedId: 'ORD-1042',
  createdAt: DateTime.now(),
  payload: '{"route":"/orders/ORD-1042","arguments":{"orderId":"ORD-1042"}}',
);

await service.show(notification, badgeNumber: 1);
```

`badgeNumber` updates the iOS app icon badge. Omit it when the app does not use
badges. The notification id maps to a stable positive 31 bit integer, so showing
or cancelling the same notification id again targets the same platform
notification across restarts.

If the platform fails to show the notification, `show()` throws a
`NotificationKitException` (`Showing failed with <code>: <message>`), the same
platform-error translation `schedule()` applies.

Showing or scheduling the same `id` again replaces the existing platform
notification; it is not kept as a second entry. The demo screen appends a press
counter to its own ids so each double tap is a separate notification. A backend
that needs two visible notifications for the same record must send two
different ids, and a backend that wants replace and cancel semantics must keep
the id stable for that record.

### 5. Schedule a notification

```dart
await service.schedule(
  ScheduledAppNotification(
    notification: notification,
    scheduledAt: DateTime(2026, 12, 9, 9, 0),
    badgeNumber: 3,
  ),
);
```

`ScheduledAppNotification.badgeNumber` works like `show(..., badgeNumber: n)`
and updates the iOS icon badge when the notification fires.

The fields of `scheduledAt` are treated as wall clock fields in the configured
`timeZoneName`. A reminder requested for 09:00 fires at 09:00 in that zone even
when the device is set to another zone. A time in the past throws
`NotificationKitException`.

iOS keeps at most 64 pending notifications per app. The kit enforces that
limit with `NotificationSchedulePolicy` and throws
`NotificationScheduleLimitException` before the platform drops notifications.
The policy also caps non-iOS pending alarms at 500
(`NotificationSchedulePolicy.defaultMaxPendingAndroid`) and throws the same
limit exception there.

Android 14 and newer restrict exact alarms. Check and request the permission
before scheduling when the reminder must fire at an exact time:

```dart
if (!await service.canScheduleExactNotifications()) {
  final granted = await service.requestExactAlarmsPermission();
  if (!granted) {
    return; // Explain why the reminder cannot be exact.
  }
}
```

Direct `schedule()` is exact by default and fails when exact alarms are not
permitted. Pass `requireExactAlarm: false` to schedule inexactly instead (the
system may defer an inexact alarm); treat that fallback as the default path
when exact alarms are denied or revoked, not as an edge case.

### 5b. Pre-schedule a rolling window

A scheduled local notification fires without the app running and without
network, while a reminder that must first be pulled from an API needs the app
to run first. Pre-schedule locally while the app is open: schedule the soonest
reminders inside a 7-14 day rolling window and call again on every app launch
and foreground resume to top the window up. Treat the API pull as a refresh,
not as the delivery mechanism. Pre-scheduling reduces exposure to Doze and
OEM killers; it does not eliminate it - alarms can still be delayed or
dropped.

```dart
import 'package:flutter_notification_kit/src/core/device_capability.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';

final capabilities = DefaultDeviceCapabilityService(notifications: service);
final snapshot = await capabilities.snapshot();

final rolling = NotificationRollingScheduler(service: service);
final result = await rolling.scheduleUpcoming(
  reminders,
  isIOS: false,
  brand: snapshot.brand,
);
if (result.exactAlarmFallbackUsed) {
  // Exact alarms were denied; the affected reminders were scheduled
  // inexactly, the fallback was logged, and it is recorded here for a
  // health-check screen.
}
final missed = result.missedReminders; // Expected but never observed fired.
```

Wire the scheduler outcome into the capability snapshot so the health check
consumes it instead of guessing: pass
`onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed` when
constructing `NotificationRollingScheduler`. The callback fires only when a
`scheduleUpcoming()` pass actually fell back to inexact scheduling (exact
alarms denied) - never on a normal exact schedule and never on a failed
one - so until a real fallback happens
`snapshot().exactAlarmFallbackUsed` stays `null` (unknown - not "fallback never
used"); recording is sticky, so a later exact success does not erase an
earlier fallback. Supply a Hive string box as `capabilityBox` when
constructing `DefaultDeviceCapabilityService` to persist that recorded
value across process restarts (the example app does); without a box the
record is in memory only and resets on restart.

The scheduler audits the platform pending count on every call, so combined
reminder and non-reminder notifications stay within the kit ceiling: iOS 60
(a self-imposed margin under the hard 64 cap), Android 200 by default, and
Samsung Android 400 (a margin under the reported - not Samsung-official -
500 alarms per app/UID figure). Reminders beyond the horizon or the cap are
counted in the result, not silently dropped to the platform. Every scheduled
reminder records an expected delivery; call `recordFired(notificationId)`
when the app observes delivery (for example on tap handling) so the
missed-reminder detector reports only reminders that never fired. Supply a
`HiveReminderDeliveryStore` to keep those records across restarts; the
default store is in memory.

The honest queryable device signals are the notification permission status,
`canScheduleExactNotifications()`, and battery-optimization state - there is
no autostart-state API on any OEM, and no health screen may claim to report
autostart state. `snapshot()` reports all three without prompting (battery
state is `null` when it cannot be queried, which means unknown, not off),
plus the recorded exact-alarm fallback (`null` until a rolling-window call
is recorded, then `true`/`false`). `openReliabilitySettings()` runs the
deep-link fallthrough
chain for the detected brand - OEM autostart component when one is published
evidence (the Samsung Never-sleeping-apps deeplink is the only official OEM
deeplink), then battery optimization settings, then App Info - and returns
every recorded attempt as data. Attempts are the authoritative record; logs
are secondary. Transsion and OnePlus skip the component attempt entirely.
In the example app's brand checklist, the Transsion walkthrough steps that
map to system settings are tappable through the same targeted opener
(App Info for app management, battery-optimization settings for
background activity); the two steps inside Phone Master itself carry an
explicit reason instead, because no verified component opens Phone Master
and no settings page performs its in-app autostart toggle.
Build the health-check screen from the snapshot plus the recorded attempts:
render `null` battery/fallback states as unknown, and show which attempted
target actually launched (the first attempt with `launched == true`). The
example app's device-health page demonstrates this, including a rolling
top-up action whose outcome feeds the snapshot via the callback above.
Never declare `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` or `USE_EXACT_ALARM`;
the safe default is `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`.

### 6. Open a route when a notification is tapped

Notification payloads use one shape:

```json
{"route":"/orders/ORD-1042","arguments":{"orderId":"ORD-1042"}}
```

Parse with `NotificationLink.tryParse`, then let the host router allowlist
the route before pushing anything:

```dart
final link = NotificationLink.tryParse(notification.payload);
if (link != null && allowedRoutes.contains(link.route)) {
  navigatorKey.currentState?.pushNamed(link.route, arguments: link);
}
```

A link is returned only when the payload holds a valid strict absolute
route. An empty payload string means no link. Invalid JSON, a relative
route, a route with empty or parent (`..`) or dot (`.`) segments, a route
with a query or fragment, and a missing route all return null and log a
warning, so the inbox can still render the notification without navigation.
Keep privileged internal screens (health checks, inbox shells, settings)
out of the payload allowlist: payload routes are untrusted input, and only
catalog routes the app intends to open from a notification belong there.

Wire both entry points, the launch link and the runtime stream:

```dart
final launchLink = await service.initialLink();
if (launchLink != null) {
  openLink(launchLink);
}

service.links.listen(openLink);
```

`initialLink()` initializes the service first when `initialize()` was not called
yet, so it is safe to call on a cold start. Guard against pushing the same link
page twice when the launch link also arrives on the runtime stream; the example
app tracks the link page that is currently open.

Register `onUnknownRoute` on the navigator so a payload for a screen that no
longer exists shows a fallback page instead of throwing:

```dart
onUnknownRoute: (settings) => MaterialPageRoute<void>(
  settings: settings,
  builder: (context) => UnknownRoutePage(routeName: settings.name),
),
```

### 7. Optional cached inbox

The package includes a repository contract, an interface for a remote source,
in memory and Hive CE local sources, use cases, and a Cubit. The application
owns its backend and storage.

```dart
import 'package:flutter_notification_kit/src/data/datasources/notification_local_data_source.dart';
import 'package:flutter_notification_kit/src/data/notification_repository_impl.dart';

final repository = NotificationRepositoryImpl(
  remote: yourRemoteDataSource,
  local: HiveNotificationLocalDataSource(box: notificationsBox),
);
final cubit = NotificationsCubit(
  getNotifications: GetNotifications(repository),
  markAsRead: MarkAsRead(repository),
);
await cubit.load();
```

The repository reads remote first and falls back to the cache. A cached read
flag is overlaid on fresh remote data, so marking a notification as read
survives a refresh. `HiveNotificationLocalDataSource` accepts a
`Box<String>`; the app calls `Hive.init` or `Hive.initFlutter` itself because
the package does not decide where storage lives. `MockNotificationRemoteDataSource`
is available for demos and widget tests.

When the remote source fails and the cache still has rows, the returned
`NotificationFetchResult` sets `isStale: true`. The cubit carries that flag on
`NotificationsLoaded.isStale`, so an inbox can show an offline line next to
cached data instead of failing when there is no network:

```dart
if (state.isStale) {
  showOfflineLine();
}
```

The inbox screen belongs to the application, not the package. The example pairs
`InboxPage` with `NotificationsCubit`, `NotificationRepositoryImpl`,
`HiveNotificationLocalDataSource`, and `MockNotificationRemoteDataSource`. A
real app replaces the remote and storage implementations and keeps the same
cubit and repository wiring.

### Foreground pull triggers (example app, Session C)

The example app demonstrates the Phase 6 inbox pull triggers on top of the
existing cubit load path - there is no second fetch path and no new kit API.
`InboxPullTrigger` (example only) pulls on app open and on foreground resume,
then once per interval while the app stays foregrounded; `paused`/`hidden`/
`detached` cancel the timer entirely, so there is no background polling.
After 3 consecutive failures the interval backs off to 5 minutes, never
beyond the 5-minute ceiling, and any success resets it to the poll interval.
A failed pull keeps the last good data with `isStale` set (existing
repository/cubit semantics); the pull itself only refreshes the inbox load
and never fires OEM deep-link attempts - any user action from the inbox
still routes through the existing paths. Badge and sound fire on sync, not
per notification (the example inbox copy states this).

The four timings are named constants in the example app, not magic numbers
and not kit API: `kInboxPollInterval` (60s), `kInboxBackoffInterval` (5m),
`kInboxBackoffFailureThreshold` (3), `kInboxMaxPollInterval` (5m ceiling).
These are proposed defaults pending senior approval of the exact interval
(J-P1-20); changing a value never touches the trigger logic.

### Badge source

Use the repository unread count as `badgeNumber` so the iOS icon badge matches
the inbox:

```dart
final unread = await repository.getUnreadCount();
await service.show(notification, badgeNumber: unread);
```

`getUnreadCount` counts unread cached notifications. The in-app unread badge
comes from that count.

The kit sends a numeric badge only through the iOS `badgeNumber`. On Android,
launchers show their own badge driven by the active notifications and the
channel `showBadge` flag; the kit sets no numeric Android badge.

On the tested device (Infinix X6882), one posted notification showed badge `1`
on the launcher while the repository unread count was `0`. That is observed
behavior on that device, not a kit defect, and it is not a general rule that
the launcher badge equals the unread count. The Android launcher badge is not
an unread badge, so the app must not read it as one.

### Sign out

The cache and the platform notifications are separate stores, so sign out
clears both:

```dart
await repository.clear();
await service.cancelAll();
```

`repository.clear()` removes the cached inbox rows and `service.cancelAll()`
removes displayed and pending notifications. Calling only one of them leaves
either stale rows on the next sign in or notifications the signed out user
should no longer see.

## Apps that never schedule

Some apps only show notifications sent by their backend and never schedule a
local reminder. Set `schedulingEnabled: false` and omit `timeZoneName`:

```dart
const config = NotificationKitConfig(
  androidIcon: 'ic_stat_notification',
  defaultChannelId: 'order_updates',
  schedulingEnabled: false,
  channels: <NotificationChannelConfig>[
    NotificationChannelConfig(id: 'order_updates', name: 'Order updates'),
  ],
);
```

With scheduling disabled, initialization does not load the time zone database
or resolve a location, `timeZoneName` is not validated, and `schedule()` throws
a `StateError` ("Scheduling is disabled (schedulingEnabled is false).").
`canScheduleExactNotifications()` and `requestExactAlarmsPermission()` return
`false` - that false means scheduling is turned off, not that the user denied
permission - and `pendingNotificationIds()` returns an empty list. Showing
notifications, the cached inbox, badges, and `cancelAll()` work as before.
`DeviceHealthSnapshot.schedulingEnabled` and
`NotificationRollingScheduler.scheduleUpcoming` also respect the flag:
health surfaces can say scheduling is disabled instead of blaming
permission, and `scheduleUpcoming` returns a skipped result (every
in-window reminder counted beyond cap) instead of throwing.

Because the app never schedules, its `AndroidManifest.xml` does not need the
exact alarm permission or the scheduled notification receivers. Omit all of:

```xml
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>

<receiver
    android:exported="false"
    android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
<receiver
    android:exported="false"
    android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED"/>
        <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
        <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
        <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
    </intent-filter>
</receiver>
```

Also omit `android.permission.RECEIVE_BOOT_COMPLETED` if nothing else in your
app uses it. Keep `POST_NOTIFICATIONS` (supplied by the plugin) for showing
notifications on Android 13 and newer.

## Platform setup

### Android

Enable core library desugaring in `android/app/build.gradle.kts`:

```kotlin
android {
    compileOptions {
        isCoreLibraryDesugaringEnabled = true
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
```

Add the permissions and receivers to `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>

<application ...>
    <receiver
        android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
    <receiver
        android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
        <intent-filter>
            <action android:name="android.intent.action.BOOT_COMPLETED"/>
            <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
            <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
            <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
        </intent-filter>
    </receiver>
</application>
```

For the OEM reliability helpers, copy the `flutter_notification_kit/oem_settings`
channel handler from the example app's `MainActivity.kt` into your host
activity and add its `<queries>` block (OEM packages and settings actions) to
the manifest; Android 11+ package visibility otherwise hides the components.
Without the handler, `snapshot().batteryOptimizationIgnored` is `null` and
`openReliabilitySettings()` returns one recorded failed App Info attempt -
it never throws. The handler guards every launch with `resolveActivity` and
records each attempt. Do not declare
`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` or `USE_EXACT_ALARM`.

The plugin supplies `POST_NOTIFICATIONS` and `VIBRATE`. Put a white silhouette
status bar icon in `android/app/src/main/res/drawable/` and pass its name as
`androidIcon`. Android does not accept a colored launcher icon there.

`flutter_local_notifications` pulls a recent `androidx.core`, which may require
compiling against a newer SDK than the Flutter template default. If Gradle
fails with an `androidx.core` compileSdk error, raise `compileSdk` for the app
and leave `targetSdk` alone. The example app in this repository compiles with
`compileSdk = 37` for that reason.

### iOS

Set the notification center delegate so notifications are presented while the
app is in the foreground. Add this to `ios/Runner/AppDelegate.swift`:

```swift
import UserNotifications

// In didFinishLaunchingWithOptions, before the super call:
UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
```

The current Flutter template uses the UIScene lifecycle. If your app uses the
plugin's notification actions, also register the plugin registrant callback in
`didInitializeImplicitFlutterEngine`, exactly as the
`flutter_local_notifications` README shows. This package does not use actions
itself.

## Sounds

The package bundles no sounds. A channel `soundName` is a resource name without
an extension:

- Android: `android/app/src/main/res/raw/<soundName>.mp3`
- iOS: `<soundName>.wav` in the Runner target resources

The example app shows the full setup for four chimes.

## Limits and caveats

| Topic | Behavior |
| --- | --- |
| iOS pending notifications | 64 per app hard cap, enforced by `NotificationSchedulePolicy` for direct `schedule()`. The rolling scheduler caps itself at 60. |
| Samsung pending alarms | 500 per app/UID is reported (not Samsung-official). The rolling scheduler caps Samsung at 400; direct `schedule()` does not enforce a Samsung budget. |
| Android rolling ceiling | 200 pending by default in the rolling scheduler. |
| OEM battery managers | Scheduled notifications can be delayed or dropped after the app is killed or the device reboots. Pre-scheduling reduces that exposure; it does not eliminate it. Test on target devices and explain battery exemptions to users. |
| Android 13 permission | Runtime `POST_NOTIFICATIONS` request with an explanation before the system dialog. |
| Android 14 exact alarms | Declare `SCHEDULE_EXACT_ALARM` and check `canScheduleExactNotifications()` before exact scheduling. |
| iOS badge | `show(..., badgeNumber: n)` and `ScheduledAppNotification.badgeNumber` update the icon badge. |
| Android launcher badge | The kit sends no numeric Android badge. The launcher shows its own badge driven by active notifications and the channel `showBadge` flag. On the tested Infinix X6882, badge `1` appeared while the repository unread count was `0`, so it is not an unread badge. |
| Notification id collisions | The platform id is a 31 bit FNV-1a hash, so two different backend ids can map to the same platform id. A collision makes one notification replace the other. Show two records with different ids to keep both. |
| DST transitions | Wall clock times are resolved in the configured IANA zone. A local time that does not exist or occurs twice when DST changes is normalized by the timezone database; verify reminders that land in that window. |
| Service lifetime | The application owns one service instance. Call `dispose()` at shutdown; it closes the links stream and the service cannot be reused. |
| Android notification channels | Created once per channel id. Changed channel settings have no effect on an existing id; use a new channel id or reinstall the app. Initialization warns through the logger when an existing channel differs from the config. |
| Backend title contract | Send a non-empty title when you can. An empty title is coerced to null: the plugin receives a null title, and list rows should fall back to a per-type display title (the example inbox does). |

Direct `schedule()` is exact by default and fails with a
`NotificationKitException` when an exact alarm cannot be granted - for
example the user denies or revokes the exact-alarm permission; check
`canScheduleExactNotifications()` and ask for the permission first. Pass
`requireExactAlarm: false` to schedule inexactly instead. The rolling-window
scheduler uses that fallback automatically when exact alarms are denied,
logs it, and records it in its result.

`show()` and `cancel()` platform failures are translated the same way: a
platform error surfaces as a `NotificationKitException`
(`Showing failed with <code>: <message>` /
`Canceling failed with <code>: <message>`) instead of leaking the raw platform
exception past the kit exception path.

## Tests

The platform seam is `LocalNotificationService`. Unit and widget tests inject a
fake implementation, so plugin channels never run in tests. The package suite
runs on CI with `flutter analyze`, `dart format --set-exit-if-changed`, and
`flutter test --coverage`, and CI fails below 80 percent line coverage.

```sh
flutter test --coverage
flutter analyze
dart format --set-exit-if-changed lib test
```

## Example

See [`example/`](example/README.md) for a device harness with 13 demo types,
Arabic content, six channels, permission and exact alarm flows, scheduling, and
link navigation. The 13 types are example configuration only. The package
itself is generic.

## License

[MIT](LICENSE)
