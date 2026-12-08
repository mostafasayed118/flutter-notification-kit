import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final notification = AppNotification(
    id: '1',
    title: 'Reminder',
    body: 'Take your medicine',
    type: 'reminder',
    createdAt: DateTime.utc(2026, 12, 8),
  );

  test('defaults to a single occurrence', () {
    final scheduled = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
    );

    expect(scheduled.repeat, NotificationRepeat.none);
  });

  test('supports value equality', () {
    final first = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
      repeat: NotificationRepeat.daily,
    );
    final second = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
      repeat: NotificationRepeat.daily,
    );

    expect(first, second);
  });

  test('stores the badge number', () {
    final scheduled = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
      badgeNumber: 4,
    );

    expect(scheduled.badgeNumber, 4);
  });

  test('includes the badge number in equality', () {
    final first = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
      badgeNumber: 4,
    );
    final second = ScheduledAppNotification(
      notification: notification,
      scheduledAt: DateTime.utc(2026, 12, 9, 9),
      badgeNumber: 5,
    );

    expect(first, isNot(second));
  });
}
