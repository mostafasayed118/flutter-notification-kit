import 'package:timezone/timezone.dart' as tz;

/// Interprets [wallClock] as a wall clock time in [location].
///
/// The fields of [wallClock] are copied as is, so a reminder requested for
/// 09:00 fires at 09:00 in the configured zone even when the device uses a
/// different time zone.
/// Ambiguous DST-end times use the second occurrence (post-transition offset).
tz.TZDateTime toZonedWallClock(DateTime wallClock, tz.Location location) {
  return tz.TZDateTime(
    location,
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
    wallClock.second,
    wallClock.millisecond,
    wallClock.microsecond,
  );
}
