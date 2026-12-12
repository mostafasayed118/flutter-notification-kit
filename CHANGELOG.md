# Changelog

## 0.4.0 - 2026-12-12

### Added

- Lock-screen visibility on `NotificationChannelConfig` (`visibility`, default `NotificationLockScreenVisibility.private`): hosts opt in to revealing content on the lock screen per channel, and the value reaches Android notification details.
- `schedulingEnabled` on `DeviceHealthSnapshot` and on the `LocalNotificationService` interface, so health surfaces can distinguish a scheduling opt-out from denied exact alarms. `NotificationRollingScheduler.scheduleUpcoming` now returns a skipped result when scheduling is disabled instead of throwing.
- Background tap delivery: the service registers an `onDidReceiveBackgroundNotificationResponse` entry point that parses the payload and forwards valid links onto the same broadcast stream as foreground taps.

### Changed

- `AppNotification.fromJson` also accepts the snake_case `created_at` key (the documented backend shape), preferring `createdAt` when both are present.
- `NotificationRepositoryImpl` validates retention inputs in its constructor (cache max items at least 1, cache max age not negative); retention defaults are now single named constants shared by config and repository. The schedule policy pending limits are likewise named constants, and the rolling iOS ceiling derives from the policy cap.
- `NotificationLink` rejects non-strict routes (empty, dot, or parent segments, query or fragment) and precomputes its arguments signature, so equality never encodes JSON and never throws for non-encodable values. Host routers should allowlist payload routes before pushing.
- The example app binds the home unread counter to cubit state, drops the duplicate cold-start prime fetch, wires the Hive delivery store and `recordFired` on tap handling, resets cubit state on cancel-all, shares one permission controller and SnackBar helper across surfaces, unifies health permission copy on the shared constants, excludes backups in its manifest, and names its demo schedule/top-up values.
- `markAsRead` unread count is derived from the updated list instead of decrementing a captured count, and the health snapshot queries run concurrently.

### Fixed

- Docs truth pass: corrected the package version and Dart floor, the Android pending-limit enforcement text, the removed link resolver and `knownTypes` gating claims, and quick-start snippet imports.

## 0.3.0 - 2026-12-12

### Added

- Configurable cache retention on `NotificationKitConfig`: `cacheMaxAge` (default 30 days) and `cacheMaxItems` (default 100), validated (items at least 1, age not negative) and included in equality.
- The OEM notification coverage work (device capability and health-check helpers, rolling-window scheduling, and the D1/D5 reliability fixes listed under 0.2.0 below) rebased onto 0.2.0, preserving the scheduling opt-out (`schedulingEnabled`, nullable `timeZoneName`) and the platform-exception translation in `show`/`cancel`.

### Changed

- Example permission surfaces follow the D4-DETECT decision (2026-12-12): passive status copy is neutral, permission is requested only from an explicit enable tap, and only that request result can route to Settings.

## 0.2.0

### Added

- Rolling-window pre-scheduling (`NotificationRollingScheduler`, imported from `src/core/notification_rolling_scheduler.dart`): schedules the soonest reminders inside a 7-14 day window under kit pending ceilings (iOS 60, Android 200, Samsung 400), falls back to inexact scheduling when exact alarms are denied, and records expected/fired deliveries so missed reminders can be detected.
- Device capability and OEM reliability helpers (`DeviceCapabilityService` interface, `DeviceBrand` detection over `device_info_plus`, `DeviceHealthSnapshot`, and recorded `OemDeepLinkAttempt`s): query permission, exact-alarm and battery-optimization state without prompting, and run the OEM component -> battery settings -> App Info deep-link fallthrough. Host Android activities implement the `flutter_notification_kit/oem_settings` channel (see the example app); without it the helpers degrade to recorded failures instead of throwing.
- `schedule()` gained `requireExactAlarm` (default `true`): pass `false` to schedule inexactly when exact alarms are denied or revoked.
- New dependency: `device_info_plus` 13.3.0.
- Health-check wiring (Session B): `DeviceHealthSnapshot` gained the required `exactAlarmFallbackUsed` field (`null` = not recorded yet, never silently "never used"); `DeviceCapabilityService.recordExactAlarmFallbackUsed` records scheduler outcomes stickily; `NotificationRollingScheduler` gained the `onExactAlarmFallbackUsed` callback (wire it to the recorder; it fires only when a pass actually falls back to inexact scheduling). `DeviceCapabilityService.openSettings(OemSettingsDestination)` opens one targeted reliability destination (OEM component/Samsung deeplink, battery settings, or App Info) for per-item health-screen buttons. The example app ships a device-health page consuming the snapshot, recorded attempts, and missed reminders, a per-brand Arabic reliability checklist, and an inbox banner shown when notification permission is denied or permanently denied.
- `NotificationKitConfig.schedulingEnabled` (default `true`). Set it to `false` for apps that only show notifications and never schedule: initialization then skips the time zone database, `schedule()` throws a `StateError`, the exact alarm helpers return `false` because scheduling is disabled, and `pendingNotificationIds()` returns an empty list. Showing notifications, the cached inbox, badges, and `cancelAll()` are unaffected.

### Breaking

- `NotificationKitConfig.timeZoneName` is now nullable and optional (`String?`). It is required only when scheduling is enabled; when `schedulingEnabled` is false it may be omitted and is not validated.
- `DeviceHealthSnapshot` construction now requires `exactAlarmFallbackUsed`, and implementations of `DeviceCapabilityService` must implement `recordExactAlarmFallbackUsed` and `openSettings`.
- Removed unused public surface: `NotificationPermissionStatus.isGranted`, `NotificationLogger.debug`, `GetUnreadCount`, and `NotificationLinkResolver` (including their barrel exports and files). Implementations of `NotificationLogger` no longer need a `debug` method.
- Barrel no longer exports implementation files: `FlutterLocalNotificationService`, `HiveNotificationLocalDataSource`, `MockNotificationRemoteDataSource`, `NotificationRepositoryImpl`, `NotificationSchedulePolicy`, and `toZonedWallClock` are no longer exported from `flutter_notification_kit.dart`. Import them directly from their `src/` files (for example `package:flutter_notification_kit/src/core/local_notification_service.dart`) if needed.

### Changed

- Public API change: `NotificationsLoaded` changed from a `final class` to a `class` so `NotificationsMarkAsReadFailed` can extend it in the same library.
