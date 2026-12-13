import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';
import 'package:flutter_notification_kit/src/data/notification_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/pages/inbox_page.dart';

import 'helpers/fake_local_notification_service.dart';
import 'helpers/fake_notification_repository.dart';

AppNotification buildItem(
  String id, {
  String? title,
  String type = 'order_updates',
  bool isRead = false,
  DateTime? createdAt,
  String? payload,
}) {
  return AppNotification(
    id: id,
    title: title ?? 'Title $id',
    body: 'Body $id',
    type: type,
    isRead: isRead,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 8),
    payload: payload,
  );
}

void main() {
  late FakeNotificationRepository repository;
  late FakeLocalNotificationService service;
  late NotificationsCubit cubit;
  late List<NotificationLink> opened;

  setUp(() {
    repository = FakeNotificationRepository();
    service = FakeLocalNotificationService();
    cubit = NotificationsCubit(
      getNotifications: GetNotifications(repository),
      markAsRead: MarkAsRead(repository),
    );
    opened = <NotificationLink>[];
  });

  tearDown(() async {
    await cubit.close();
    await service.dispose();
  });

  Future<void> pumpInbox(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: InboxPage(cubit: cubit, service: service, onOpenLink: opened.add),
      ),
    );
  }

  testWidgets('shows a loading indicator while the fetch is pending', (
    WidgetTester tester,
  ) async {
    final pending = Completer<List<AppNotification>>();
    repository.pendingFetch = pending;

    await pumpInbox(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.complete(<AppNotification>[]);
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('shows items newest first and the unread count', (
    WidgetTester tester,
  ) async {
    repository
      ..unreadCount = 1
      ..notifications = <AppNotification>[
        buildItem(
          'older',
          title: 'Older item',
          isRead: true,
          createdAt: DateTime.utc(2026, 12, 7),
        ),
        buildItem(
          'newer',
          title: 'Newer item',
          createdAt: DateTime.utc(2026, 12, 8),
        ),
      ];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(find.text('1 unread'), findsOneWidget);
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(tiles, hasLength(2));
    expect((tiles.first.title! as Text).data, 'Newer item');
    expect((tiles.last.title! as Text).data, 'Older item');
  });

  testWidgets('shows an empty state when there are no notifications', (
    WidgetTester tester,
  ) async {
    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('shows an error and retries the fetch', (
    WidgetTester tester,
  ) async {
    repository.fetchError = const NotificationFetchException('offline');

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(find.text('offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    repository
      ..fetchError = null
      ..notifications = <AppNotification>[buildItem('retry')];

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Title retry'), findsOneWidget);
  });

  testWidgets('marks an item read and opens its link', (
    WidgetTester tester,
  ) async {
    repository.notifications = <AppNotification>[
      buildItem('n1', payload: '{"route":"/orders/1"}'),
    ];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Title n1'));
    await tester.pumpAndSettle();

    expect(repository.markedRead, <String>['n1']);
    expect(find.text('0 unread'), findsOneWidget);
    expect(opened, hasLength(1));
    expect(opened.single.route, '/orders/1');
  });

  testWidgets('cancels one notification from the inbox', (
    WidgetTester tester,
  ) async {
    repository.notifications = <AppNotification>[buildItem('n1')];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('inbox-cancel-n1')));
    await tester.pumpAndSettle();

    expect(service.cancelled, <int>[buildItem('n1').notificationId]);
  });

  testWidgets('shows a message when cancelling a notification fails', (
    WidgetTester tester,
  ) async {
    repository.notifications = <AppNotification>[buildItem('n1')];
    service.cancelError = Exception('platform busy');

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('inbox-cancel-n1')));
    await tester.pumpAndSettle();

    expect(service.cancelled, isEmpty);
    expect(find.text('Could not cancel notification.'), findsOneWidget);
    expect(find.text('Title n1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a type based fallback when the title is empty', (
    WidgetTester tester,
  ) async {
    repository.notifications = <AppNotification>[
      buildItem('no-title', title: '', type: 'order_confirmed'),
    ];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(find.text('Order confirmed'), findsOneWidget);
    expect(find.text(''), findsNothing);
  });

  testWidgets('shows a 10 second SnackBar with Retry when markAsRead fails', (
    WidgetTester tester,
  ) async {
    repository.notifications = <AppNotification>[buildItem('n1')];
    repository.markAsReadError = Exception('disk full');

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Title n1'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.duration, const Duration(seconds: 10));
    expect(find.byType(SnackBarAction), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.text('Could not mark the notification as read.'),
      findsOneWidget,
    );

    repository.markAsReadError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(repository.markedRead, <String>['n1', 'n1']);
    expect(find.text('0 unread'), findsOneWidget);
  });

  testWidgets('shows a banner when notifications are denied', (
    WidgetTester tester,
  ) async {
    service.permission = NotificationPermissionStatus.denied;
    service.requestResult = NotificationPermissionStatus.granted;
    repository.notifications = <AppNotification>[buildItem('n1')];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    // Passive display must not request permission or route to settings.
    expect(service.requestCalls, 0);
    expect(service.openSettingsCalls, 0);
    expect(find.byKey(const Key('inbox-open-settings')), findsNothing);

    await tester.tap(find.byKey(const Key('inbox-enable-notifications')));
    await tester.pumpAndSettle();
    expect(service.requestCalls, 1);
    expect(service.openSettingsCalls, 0);
    expect(find.byKey(const Key('inbox-permission-banner')), findsNothing);
  });

  testWidgets(
    'passive permanent denial shows neutral copy until request returns it',
    (WidgetTester tester) async {
      service.permission = NotificationPermissionStatus.permanentlyDenied;
      service.requestResult = NotificationPermissionStatus.permanentlyDenied;
      repository.notifications = <AppNotification>[buildItem('n1')];

      await pumpInbox(tester);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
      expect(find.textContaining('Notifications are off'), findsOneWidget);
      expect(find.textContaining('Notifications are blocked'), findsNothing);
      expect(find.textContaining('cannot ask again'), findsNothing);
      expect(service.requestCalls, 0);
      expect(service.openSettingsCalls, 0);
      expect(find.byKey(const Key('inbox-open-settings')), findsNothing);

      await tester.tap(find.byKey(const Key('inbox-enable-notifications')));
      await tester.pumpAndSettle();

      expect(service.requestCalls, 1);
      expect(service.openSettingsCalls, 0);
      expect(find.textContaining('Notifications are blocked'), findsOneWidget);
      expect(find.textContaining('cannot ask again'), findsOneWidget);

      await tester.tap(find.byKey(const Key('inbox-open-settings')));
      await tester.pumpAndSettle();
      expect(service.openSettingsCalls, 1);
    },
  );

  testWidgets('shows the offline line when the data came from the cache', (
    WidgetTester tester,
  ) async {
    repository
      ..stale = true
      ..notifications = <AppNotification>[buildItem('cached')];

    await pumpInbox(tester);
    await tester.pumpAndSettle();

    expect(
      find.text('Showing cached notifications. You are offline.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'shows the cached rows and offline line when the remote fails on demand',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seed = <AppNotification>[
        for (var index = 0; index < 13; index++)
          buildItem(
            'seed-$index',
            title: 'Seed $index',
            createdAt: DateTime.utc(
              2026,
              12,
              8,
            ).subtract(Duration(minutes: index)),
          ),
      ];
      final remote = MockNotificationRemoteDataSource(notifications: seed);
      final local = InMemoryNotificationLocalDataSource();
      final realRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
      );

      final first = await realRepository.getNotifications();
      expect(first.notifications, hasLength(13));
      expect(first.isStale, isFalse);

      remote.failOnDemand = true;

      final second = await realRepository.getNotifications();
      expect(second.notifications, hasLength(13));
      expect(second.isStale, isTrue);
      expect(
        second.notifications.map((AppNotification item) => item.id),
        seed.map((AppNotification item) => item.id),
      );

      final staleCubit = NotificationsCubit(
        getNotifications: GetNotifications(realRepository),
        markAsRead: MarkAsRead(realRepository),
      );
      addTearDown(staleCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: InboxPage(
            cubit: staleCubit,
            service: service,
            onOpenLink: opened.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Showing cached notifications. You are offline.'),
        findsOneWidget,
      );
      expect(find.byType(ListTile), findsNWidgets(13));
    },
  );
}

class InMemoryNotificationLocalDataSource
    implements NotificationLocalDataSource {
  List<AppNotification> _items = <AppNotification>[];

  @override
  Future<List<AppNotification>> readAll() async =>
      List<AppNotification>.of(_items);

  @override
  Future<void> writeAll(List<AppNotification> notifications) async {
    _items = List<AppNotification>.of(notifications);
  }

  @override
  Future<void> markAsRead(String id) async {
    _items = <AppNotification>[
      for (final item in _items)
        item.id == id ? item.copyWith(isRead: true) : item,
    ];
  }

  @override
  Future<void> clear() async {
    _items = <AppNotification>[];
  }
}
