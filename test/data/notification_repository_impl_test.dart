import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

class MockRemoteDataSource extends Mock
    implements NotificationRemoteDataSource {}

class MockLocalDataSource extends Mock implements NotificationLocalDataSource {}

void main() {
  late MockRemoteDataSource remote;
  late MockLocalDataSource local;
  late TestNotificationLogger logger;
  late NotificationRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(<AppNotification>[]);
  });

  setUp(() {
    remote = MockRemoteDataSource();
    local = MockLocalDataSource();
    logger = TestNotificationLogger();
    repository = NotificationRepositoryImpl(
      remote: remote,
      local: local,
      logger: logger,
    );
  });

  group('getNotifications', () {
    test('returns remote data and caches it when the cache is empty', () async {
      final remoteItems = <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ];
      when(
        () => remote.fetchNotifications(),
      ).thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenAnswer((_) async {});

      final result = await repository.getNotifications();

      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
      verify(() => local.writeAll(remoteItems)).called(1);
    });

    test('keeps cached read state on top of fresh remote data', () async {
      final remoteItems = <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ];
      when(
        () => remote.fetchNotifications(),
      ).thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer(
        (_) async => <AppNotification>[
          buildNotification(id: '2', isRead: true),
        ],
      );
      when(() => local.writeAll(any())).thenAnswer((_) async {});

      final result = await repository.getNotifications();

      final items = result.notifications;
      expect(items.firstWhere((item) => item.id == '1').isRead, isFalse);
      expect(items.firstWhere((item) => item.id == '2').isRead, isTrue);
      expect(result.isStale, isFalse);
    });

    test('falls back to the cache when the remote source fails', () async {
      final cached = <AppNotification>[
        buildNotification(id: 'cached', isRead: true),
      ];
      when(
        () => remote.fetchNotifications(),
      ).thenThrow(const NotificationFetchException('offline'));
      when(() => local.readAll()).thenAnswer((_) async => cached);

      final result = await repository.getNotifications();

      expect(result.notifications, cached);
      expect(result.isStale, isTrue);
      expect(logger.warnings, hasLength(1));
    });

    test('rethrows when the remote fails and the cache is empty', () async {
      when(
        () => remote.fetchNotifications(),
      ).thenThrow(const NotificationFetchException('offline'));
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);

      await expectLater(
        repository.getNotifications(),
        throwsA(isA<NotificationFetchException>()),
      );
    });

    test('still returns remote data when the cache write fails', () async {
      final remoteItems = <AppNotification>[buildNotification(id: '1')];
      when(
        () => remote.fetchNotifications(),
      ).thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenThrow(Exception('disk full'));

      final result = await repository.getNotifications();

      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
      expect(logger.warnings, hasLength(1));
    });
  });

  test('markAsRead delegates to the local cache', () async {
    when(() => local.markAsRead('1')).thenAnswer((_) async {});

    await repository.markAsRead('1');

    verify(() => local.markAsRead('1')).called(1);
  });

  test('getUnreadCount counts unread cached notifications', () async {
    when(() => local.readAll()).thenAnswer(
      (_) async => <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2', isRead: true),
        buildNotification(id: '3'),
      ],
    );

    expect(await repository.getUnreadCount(), 2);
  });

  test('clear delegates to the local cache', () async {
    when(() => local.clear()).thenAnswer((_) async {});

    await repository.clear();

    verify(() => local.clear()).called(1);
  });
}
