import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';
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

  test(
    'fails at fetch time when failOnDemand is enabled after construction',
    () async {
      final source = MockNotificationRemoteDataSource(
        notifications: <AppNotification>[buildNotification(id: '1')],
      );

      expect(source.failOnDemand, isFalse);
      expect(await source.fetchNotifications(), hasLength(1));

      source.failOnDemand = true;

      await expectLater(
        source.fetchNotifications(),
        throwsA(isA<NotificationFetchException>()),
      );

      source.failOnDemand = false;

      expect(await source.fetchNotifications(), hasLength(1));
    },
  );

  test('waits for the configured delay before returning', () async {
    final source = MockNotificationRemoteDataSource(
      notifications: <AppNotification>[buildNotification(id: '1')],
      delay: const Duration(milliseconds: 1),
    );

    final result = await source.fetchNotifications();

    expect(result.map((AppNotification item) => item.id), <String>['1']);
  });
}
