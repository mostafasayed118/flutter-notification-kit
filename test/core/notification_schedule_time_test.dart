import 'package:flutter_notification_kit/src/core/notification_schedule_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('keeps the wall clock fields in the configured zone', () {
    final cairo = tz.getLocation('Africa/Cairo');

    final result = toZonedWallClock(
      DateTime(2026, 4, 1, 9, 30, 15, 250),
      cairo,
    );

    expect(result.location.name, 'Africa/Cairo');
    expect(result.year, 2026);
    expect(result.month, 4);
    expect(result.day, 1);
    expect(result.hour, 9);
    expect(result.minute, 30);
    expect(result.second, 15);
    expect(result.millisecond, 250);
  });

  test('keeps the wall clock fields across a DST boundary', () {
    final newYork = tz.getLocation('America/New_York');

    final result = toZonedWallClock(DateTime(2026, 3, 8, 3, 30), newYork);

    expect(result.hour, 3);
    expect(result.minute, 30);
  });

  test('keeps 09:00 across the Egypt spring-forward boundary', () {
    final cairo = tz.getLocation('Africa/Cairo');

    final before = toZonedWallClock(DateTime(2026, 4, 23, 9, 0), cairo);
    expect(before.hour, 9);
    expect(before.timeZoneOffset, const Duration(hours: 2));
    expect(before.toUtc(), DateTime.utc(2026, 4, 23, 7, 0));

    final after = toZonedWallClock(DateTime(2026, 4, 24, 9, 0), cairo);
    expect(after.hour, 9);
    expect(after.timeZoneOffset, const Duration(hours: 3));
    expect(after.toUtc(), DateTime.utc(2026, 4, 24, 6, 0));
  });

  test('keeps 09:00 across the Egypt fall-back boundary', () {
    final cairo = tz.getLocation('Africa/Cairo');

    final before = toZonedWallClock(DateTime(2026, 10, 29, 9, 0), cairo);
    expect(before.hour, 9);
    expect(before.timeZoneOffset, const Duration(hours: 3));
    expect(before.toUtc(), DateTime.utc(2026, 10, 29, 6, 0));

    final after = toZonedWallClock(DateTime(2026, 10, 30, 9, 0), cairo);
    expect(after.hour, 9);
    expect(after.timeZoneOffset, const Duration(hours: 2));
    expect(after.toUtc(), DateTime.utc(2026, 10, 30, 7, 0));
  });

  test('does not throw for the nonexistent spring-forward hour', () {
    final cairo = tz.getLocation('Africa/Cairo');

    // 00:30 on 24 April 2026 does not exist in Cairo: clocks jump from
    // 00:00 to 01:00. The timezone package normalizes it with the
    // pre-transition offset (+02:00), so the UTC instant is 22:30 on
    // 23 April and the local time reads back as 01:30.
    final result = toZonedWallClock(DateTime(2026, 4, 24, 0, 30), cairo);

    expect(result.location.name, 'Africa/Cairo');
    expect(result.hour, 1);
    expect(result.minute, 30);
    expect(result.toUtc(), DateTime.utc(2026, 4, 23, 22, 30));
  });

  test('resolves the repeated fall-back hour to the second occurrence', () {
    final cairo = tz.getLocation('Africa/Cairo');

    // 23:30 on 29 October 2026 occurs twice in Cairo: clocks fall back
    // from 24:00 to 23:00. The timezone package resolves an ambiguous
    // wall-clock time to the second occurrence (post-transition offset
    // +02:00), so the UTC instant is 21:30. The reminder still fires
    // exactly once, at a valid 23:30 local time.
    final result = toZonedWallClock(DateTime(2026, 10, 29, 23, 30), cairo);

    expect(result.location.name, 'Africa/Cairo');
    expect(result.hour, 23);
    expect(result.minute, 30);
    expect(result.timeZoneOffset, const Duration(hours: 2));
    expect(result.toUtc(), DateTime.utc(2026, 10, 29, 21, 30));
  });
}
