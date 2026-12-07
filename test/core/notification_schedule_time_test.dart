import 'package:flutter_notification_kit/flutter_notification_kit.dart';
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
}
