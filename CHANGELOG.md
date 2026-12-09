# Changelog

## Unreleased

### Breaking

- Removed unused public surface: `NotificationPermissionStatus.isGranted`, `NotificationLogger.debug`, `GetUnreadCount`, and `NotificationLinkResolver` (including their barrel exports and files). Implementations of `NotificationLogger` no longer need a `debug` method.
- Barrel no longer exports implementation files: `FlutterLocalNotificationService`, `HiveNotificationLocalDataSource`, `MockNotificationRemoteDataSource`, `NotificationRepositoryImpl`, `NotificationSchedulePolicy`, and `toZonedWallClock` are no longer exported from `flutter_notification_kit.dart`. Import them directly from their `src/` files (for example `package:flutter_notification_kit/src/core/local_notification_service.dart`) if needed.

### Changed

- Public API change: `NotificationsLoaded` changed from a `final class` to a `class` so `NotificationsMarkAsReadFailed` can extend it in the same library.
