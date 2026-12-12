/// Shared notification-permission copy for the example app.
///
/// The home permission card, the inbox banner, and the health-check tile
/// render these constants, so the paths cannot drift apart. Example code
/// only.
///
/// Passive status reads (for example `permissionStatus()` on screen open)
/// must stay neutral: on Android a status check cannot tell a permanent
/// denial from a plain denial, so passive surfaces show
/// [kDeniedPermissionCopy] and an enable action for every non-granted
/// status. Only a `requestPermission()` result may surface
/// [kPermanentlyDeniedPermissionCopy] and route to Settings.
///
/// See the D4-DETECT decision recorded in
/// `docs/internal/oem-notification-coverage-report-2026-12-10.md`.
library;

/// Neutral copy for a passive non-granted status: notifications are off
/// and the user can turn them on. Used for both the denied and the
/// permanently-denied passive readings, because a passive read cannot
/// distinguish them on Android.
const String kDeniedPermissionCopy =
    'Notifications are off. Reminders will not arrive until they are '
    'turned on.';

/// Copy for a permanently-denied `requestPermission()` result: the app
/// cannot ask again in the same flow, so Settings is the path. Never
/// shown from a passive status read alone.
const String kPermanentlyDeniedPermissionCopy =
    'Notifications are blocked. The app cannot ask again. '
    'Open Settings to turn them on.';
