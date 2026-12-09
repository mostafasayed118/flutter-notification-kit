import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('supports value equality for distinct instances', () {
    final notification = AppNotification(
      id: '1',
      title: 'Title',
      body: 'Body',
      type: 'system',
      createdAt: DateTime.utc(2026, 12, 8),
    );
    final first = NotificationFetchResult(
      notifications: <AppNotification>[notification],
    );
    final same = NotificationFetchResult(
      notifications: <AppNotification>[notification],
    );
    final stale = NotificationFetchResult(
      notifications: <AppNotification>[notification],
      isStale: true,
    );

    expect(first, same);
    expect(first.hashCode, same.hashCode);
    expect(first.isStale, isFalse);
    expect(first, isNot(stale));
  });
}
