import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

class MockGetNotifications extends Mock implements GetNotifications {}

class MockMarkAsRead extends Mock implements MarkAsRead {}

NotificationFetchResult fetchResult(
  List<AppNotification> notifications, {
  bool isStale = false,
}) {
  return NotificationFetchResult(
    notifications: notifications,
    isStale: isStale,
  );
}

void main() {
  late MockGetNotifications getNotifications;
  late MockMarkAsRead markAsRead;
  late TestNotificationLogger logger;
  late NotificationsCubit cubit;

  setUp(() {
    getNotifications = MockGetNotifications();
    markAsRead = MockMarkAsRead();
    logger = TestNotificationLogger();
    cubit = NotificationsCubit(
      getNotifications: getNotifications,
      markAsRead: markAsRead,
      logger: logger,
    );
  });

  tearDown(() => cubit.close());

  test('starts in the initial state', () {
    expect(cubit.state, const NotificationsInitial());
  });

  blocTest<NotificationsCubit, NotificationsState>(
    'load emits loading then loaded with the unread count',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: '1'),
          buildNotification(id: '2', isRead: true),
          buildNotification(id: '3'),
        ]),
      );
      return cubit;
    },
    act: (NotificationsCubit cubit) => cubit.load(),
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>()
          .having(
            (NotificationsLoaded state) => state.notifications,
            'items',
            hasLength(3),
          )
          .having((NotificationsLoaded state) => state.unreadCount, 'unread', 2)
          .having(
            (NotificationsLoaded state) => state.isStale,
            'stale',
            isFalse,
          ),
    ],
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'load marks the loaded state stale when the cache served the data',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: 'cached'),
        ], isStale: true),
      );
      return cubit;
    },
    act: (NotificationsCubit cubit) => cubit.load(),
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.isStale,
        'stale',
        isTrue,
      ),
    ],
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'load emits loading then empty when there are no notifications',
    build: () {
      when(
        () => getNotifications(),
      ).thenAnswer((_) async => fetchResult(<AppNotification>[]));
      return cubit;
    },
    act: (NotificationsCubit cubit) => cubit.load(),
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      equals(const NotificationsEmpty()),
    ],
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'load emits loading then error when the use case fails',
    build: () {
      when(
        () => getNotifications(),
      ).thenThrow(const NotificationFetchException('offline'));
      return cubit;
    },
    act: (NotificationsCubit cubit) => cubit.load(),
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsError>().having(
        (NotificationsError state) => state.message,
        'message',
        'offline',
      ),
    ],
    verify: (_) {
      expect(logger.warnings, hasLength(1));
    },
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead updates the item and decrements the unread count',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: '1'),
          buildNotification(id: '2'),
        ]),
      );
      when(() => markAsRead('1')).thenAnswer((_) async {});
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.unreadCount,
        'unread',
        2,
      ),
      isA<NotificationsLoaded>()
          .having(
            (NotificationsLoaded state) => state.notifications.first.isRead,
            'first read',
            isTrue,
          )
          .having(
            (NotificationsLoaded state) => state.unreadCount,
            'unread',
            1,
          ),
    ],
    verify: (_) {
      verify(() => markAsRead('1')).called(1);
    },
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead preserves the stale flag',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: '1'),
        ], isStale: true),
      );
      when(() => markAsRead('1')).thenAnswer((_) async {});
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.isStale,
        'stale',
        isTrue,
      ),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.isStale,
        'stale',
        isTrue,
      ),
    ],
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead does nothing when the state is not loaded',
    build: () => cubit,
    act: (NotificationsCubit cubit) => cubit.markAsRead('1'),
    expect: () => <NotificationsState>[],
    verify: (_) {
      verifyNever(() => markAsRead('1'));
    },
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead ignores an already read notification',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: '1', isRead: true),
          buildNotification(id: '2'),
        ]),
      );
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.unreadCount,
        'unread',
        1,
      ),
    ],
    verify: (_) {
      verifyNever(() => markAsRead('1'));
    },
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead keeps the loaded state when persistence fails',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[
          buildNotification(id: '1'),
          buildNotification(id: '2'),
        ]),
      );
      when(() => markAsRead('1')).thenThrow(Exception('disk full'));
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.unreadCount,
        'unread',
        2,
      ),
    ],
    verify: (_) {
      expect(logger.warnings, hasLength(1));
    },
  );
}
