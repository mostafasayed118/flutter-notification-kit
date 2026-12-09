# Changelog

## Unreleased

### Breaking

- Removed unused public surface: `NotificationPermissionStatus.isGranted`, `NotificationLogger.debug`, `GetUnreadCount`, and `NotificationLinkResolver` (including their barrel exports and files). Implementations of `NotificationLogger` no longer need a `debug` method.

### Changed

- Public API change: `NotificationsLoaded` changed from a `final class` to a `class` so `NotificationsMarkAsReadFailed` can extend it in the same library.
