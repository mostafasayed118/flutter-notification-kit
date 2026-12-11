# Changelog

## 0.2.0

### Breaking

- `NotificationKitConfig.timeZoneName` is now nullable and optional (`String?`). It is required only when scheduling is enabled; when `schedulingEnabled` is false it may be omitted and is not validated.

- Removed unused public surface: `NotificationPermissionStatus.isGranted`, `NotificationLogger.debug`, `GetUnreadCount`, and `NotificationLinkResolver` (including their barrel exports and files). Implementations of `NotificationLogger` no longer need a `debug` method.
- Barrel no longer exports implementation files: `FlutterLocalNotificationService`, `HiveNotificationLocalDataSource`, `MockNotificationRemoteDataSource`, `NotificationRepositoryImpl`, `NotificationSchedulePolicy`, and `toZonedWallClock` are no longer exported from `flutter_notification_kit.dart`. Import them directly from their `src/` files (for example `package:flutter_notification_kit/src/core/local_notification_service.dart`) if needed.

### Added

- `NotificationKitConfig.schedulingEnabled` (default `true`). Set it to `false` for apps that only show notifications and never schedule: initialization then skips the time zone database, `schedule()` throws a `StateError`, the exact alarm helpers return `false` because scheduling is disabled, and `pendingNotificationIds()` returns an empty list. Showing notifications, the cached inbox, badges, and `cancelAll()` are unaffected.

### Changed

- Public API change: `NotificationsLoaded` changed from a `final class` to a `class` so `NotificationsMarkAsReadFailed` can extend it in the same library.
