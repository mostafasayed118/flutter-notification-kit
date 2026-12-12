import 'dart:async';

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
      when(() => getNotifications())
          .thenAnswer((_) async => fetchResult(<AppNotification>[]));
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
      when(() => getNotifications())
          .thenThrow(const NotificationFetchException('offline'));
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
    'markAsRead derives the unread count from the updated list',
    seed: () => NotificationsLoaded(
      notifications: List<AppNotification>.unmodifiable(<AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ]),
      unreadCount: 99,
    ),
    build: () {
      when(() => markAsRead('1')).thenAnswer((_) async {});
      return cubit;
    },
    act: (NotificationsCubit cubit) => cubit.markAsRead('1'),
    expect: () => <Matcher>[
      isA<NotificationsLoaded>()
          .having(
            (NotificationsLoaded state) => state.notifications.first.isRead,
            'first read',
            isTrue,
          )
          .having(
            (NotificationsLoaded state) => state.unreadCount,
            'unread derived from list',
            1,
          ),
    ],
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
    'markAsRead emits a failure state when persistence fails',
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
      isA<NotificationsMarkAsReadFailed>()
          .having((NotificationsMarkAsReadFailed state) => state.id, 'id', '1')
          .having(
            (NotificationsMarkAsReadFailed state) => state.message,
            'message',
            'Could not mark the notification as read.',
          )
          .having(
            (NotificationsMarkAsReadFailed state) => state.unreadCount,
            'unread',
            2,
          )
          .having(
            (NotificationsMarkAsReadFailed state) =>
                state.notifications.first.isRead,
            'first read',
            isFalse,
          ),
    ],
    verify: (_) {
      expect(logger.warnings, hasLength(1));
    },
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead retries from the failure state',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[buildNotification(id: '1')]),
      );
      var attempts = 0;
      when(() => markAsRead('1')).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw Exception('disk full');
        }
      });
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.unreadCount,
        'unread',
        1,
      ),
      isA<NotificationsMarkAsReadFailed>(),
      isA<NotificationsLoaded>()
          .having(
            (NotificationsLoaded state) => state.notifications.single.isRead,
            'read',
            isTrue,
          )
          .having(
            (NotificationsLoaded state) => state.unreadCount,
            'unread',
            0,
          ),
    ],
  );

  blocTest<NotificationsCubit, NotificationsState>(
    'markAsRead surfaces the kit exception message on failure',
    build: () {
      when(() => getNotifications()).thenAnswer(
        (_) async => fetchResult(<AppNotification>[buildNotification(id: '1')]),
      );
      when(() => markAsRead('1'))
          .thenThrow(const NotificationKitException('storage unavailable'));
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      await cubit.load();
      await cubit.markAsRead('1');
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>(),
      isA<NotificationsMarkAsReadFailed>().having(
        (NotificationsMarkAsReadFailed state) => state.message,
        'message',
        'storage unavailable',
      ),
    ],
    verify: (_) {
      expect(logger.warnings, hasLength(1));
    },
  );

  final firstCompleter = Completer<NotificationFetchResult>();
  final secondCompleter = Completer<NotificationFetchResult>();
  var loadCalls = 0;

  blocTest<NotificationsCubit, NotificationsState>(
    'a slower earlier load does not overwrite a later load',
    build: () {
      when(() => getNotifications()).thenAnswer((_) {
        loadCalls++;
        return loadCalls == 1 ? firstCompleter.future : secondCompleter.future;
      });
      return cubit;
    },
    act: (NotificationsCubit cubit) async {
      final firstLoad = cubit.load();
      final secondLoad = cubit.load();
      secondCompleter.complete(
        fetchResult(<AppNotification>[buildNotification(id: 'second')]),
      );
      await secondLoad;
      firstCompleter.complete(
        fetchResult(<AppNotification>[buildNotification(id: 'first')]),
      );
      await firstLoad;
    },
    expect: () => <Matcher>[
      equals(const NotificationsLoading()),
      isA<NotificationsLoaded>().having(
        (NotificationsLoaded state) => state.notifications.single.id,
        'id',
        'second',
      ),
    ],
  );
}
