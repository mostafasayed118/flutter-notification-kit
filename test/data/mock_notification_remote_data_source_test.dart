import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/notification_fixtures.dart';

void main() {
  test('returns the configured notifications', () async {
    final source = MockNotificationRemoteDataSource(
      notifications: <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ],
    );

    final result = await source.fetchNotifications();

    expect(result.map((AppNotification item) => item.id), <String>['1', '2']);
  });

  test('returns an unmodifiable copy of the seed list', () async {
    final seed = <AppNotification>[buildNotification(id: '1')];
    final source = MockNotificationRemoteDataSource(notifications: seed);

    final result = await source.fetchNotifications();

    expect(
      () => result.add(buildNotification(id: '2')),
      throwsUnsupportedError,
    );
    expect(seed, hasLength(1));
  });

  test('fails the configured number of times before succeeding', () async {
    final source = MockNotificationRemoteDataSource(
      notifications: <AppNotification>[buildNotification(id: '1')],
      failuresBeforeSuccess: 1,
    );

    await expectLater(
      source.fetchNotifications(),
      throwsA(isA<NotificationFetchException>()),
    );

    final result = await source.fetchNotifications();

    expect(result, hasLength(1));
  });

  test('returns an empty list when no notifications are configured', () async {
    final source = MockNotificationRemoteDataSource();

    expect(await source.fetchNotifications(), isEmpty);
  });
}
