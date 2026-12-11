/// Shared notification-permission copy for the example app.
///
/// The home permission card (request path) and the inbox banner (status
/// path) both render these constants, so the two paths cannot drift apart
/// when the permission state changes. Example code only.
library;

/// Copy for the merely-denied state (`NotificationPermissionStatus.denied`,
/// the Dart counterpart of the Android USER_SET / denied-once flag): the
/// user can be asked again.
const String kDeniedPermissionCopy =
    'Notifications are off. Reminders will not arrive until they are '
    'turned on.';

/// Copy for the permanently-denied state
/// (`NotificationPermissionStatus.permanentlyDenied`, Android USER_FIXED):
/// the app cannot ask again; only Settings can re-enable notifications.
const String kPermanentlyDeniedPermissionCopy =
    'Notifications are blocked. The app cannot ask again — '
    'open Settings to turn them on.';
