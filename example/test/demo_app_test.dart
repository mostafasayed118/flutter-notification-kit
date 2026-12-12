// ignore_for_file: implementation_imports

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/demo_app.dart';
import 'package:notification_kit_example/pages/device_health_page.dart';
import 'package:notification_kit_example/pages/inbox_page.dart';
import 'package:notification_kit_example/pages/notification_link_page.dart';
import 'package:notification_kit_example/pages/unknown_route_page.dart';

import 'helpers/fake_device_capability_service.dart';
import 'helpers/fake_local_notification_service.dart';
import 'helpers/fake_notification_repository.dart';

void main() {
  late FakeNotificationRepository repository;

  setUp(() {
    repository = FakeNotificationRepository();
  });

  testWidgets('initializes the service and opens the launch link', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..initial = NotificationLink(
        route: '/orders/ORD-1042',
        arguments: <String, Object?>{'orderId': 'ORD-1042'},
      );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(service.initializeCalls, 1);
    expect(find.byType(NotificationLinkPage), findsOneWidget);
    expect(find.text('/orders/ORD-1042'), findsOneWidget);
    expect(find.text('orderId: ORD-1042'), findsOneWidget);
  });

  testWidgets('stays on the demo page when there is no launch link', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notification kit demo'), findsOneWidget);
    expect(find.byType(NotificationLinkPage), findsNothing);
  });

  testWidgets('opens a link that arrives while the app is running', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    service.emitLink(NotificationLink(route: '/cart'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationLinkPage), findsOneWidget);
    expect(find.text('/cart'), findsOneWidget);
  });

  testWidgets('does not push the same link page twice', (
    WidgetTester tester,
  ) async {
    final link = NotificationLink(route: '/orders/ORD-1042');
    final service = FakeLocalNotificationService()..initial = link;
    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    service.emitLink(link);
    await tester.pumpAndSettle();

    expect(
      find.byType(NotificationLinkPage, skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('does not navigate for an unknown route link', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    service.emitLink(NotificationLink(route: '/missing'));
    await tester.pumpAndSettle();

    expect(find.byType(UnknownRoutePage), findsNothing);
    expect(find.byType(NotificationLinkPage), findsNothing);
    expect(find.text('Notification kit demo'), findsOneWidget);
  });

  testWidgets('does not open privileged screens from a payload link', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        capabilities: FakeDeviceCapabilityService(),
      ),
    );
    await tester.pumpAndSettle();

    service.emitLink(NotificationLink(route: '/device-health'));
    await tester.pumpAndSettle();

    expect(find.byType(DeviceHealthPage), findsNothing);
    expect(find.text('Notification kit demo'), findsOneWidget);
  });

  testWidgets('records a rolling firing when a shade link is tapped', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final store = InMemoryReminderDeliveryStore();
    final scheduler = NotificationRollingScheduler(
      service: service,
      store: store,
    );
    await store.upsert(
      ReminderDeliveryRecord(
        notificationId: stableNotificationId('demo-record-1'),
        reminderId: 'demo-record-1',
        expectedAt: DateTime.now(),
      ),
    );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        rollingScheduler: scheduler,
      ),
    );
    await tester.pumpAndSettle();

    service.emitLink(
      NotificationLink(
        route: '/cart',
        arguments: <String, Object?>{'notificationId': 'demo-record-1'},
      ),
    );
    await tester.pumpAndSettle();

    final records = await store.readAll();
    expect(records, hasLength(1));
    expect(records.single.firedAt, isNotNull);
  });

  testWidgets('home unread count follows cubit pulls', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    repository.notifications = <AppNotification>[
      AppNotification(
        id: 'home-item',
        title: 'Home item',
        body: 'Body',
        type: 'order_confirmed',
        createdAt: DateTime.utc(2026, 12, 8),
      ),
    ];

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('badge: 1'), findsOneWidget);

    repository.notifications = <AppNotification>[
      AppNotification(
        id: 'home-item',
        title: 'Home item',
        body: 'Body',
        type: 'order_confirmed',
        isRead: true,
        createdAt: DateTime.utc(2026, 12, 8),
      ),
    ];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('badge: 0'), findsOneWidget);
    expect(find.textContaining('badge: 1'), findsNothing);
  });

  testWidgets('cancel all resets the home count and inbox state', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    repository.notifications = <AppNotification>[
      AppNotification(
        id: 'cancel-item',
        title: 'Cancel item',
        body: 'Body',
        type: 'order_confirmed',
        createdAt: DateTime.utc(2026, 12, 8),
      ),
    ];

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('badge: 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-all')));
    await tester.pumpAndSettle();

    expect(find.textContaining('badge: 0'), findsOneWidget);
    expect(find.textContaining('badge: 1'), findsNothing);

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('opens the inbox from the demo app bar', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.byType(InboxPage), findsOneWidget);
    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('opens the device health page when capabilities are wired', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final capabilities = FakeDeviceCapabilityService();

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        capabilities: capabilities,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-health')));
    await tester.pumpAndSettle();

    expect(find.byType(DeviceHealthPage), findsOneWidget);
    expect(find.text('Device health'), findsOneWidget);
  });

  testWidgets('hides the health action when capabilities are not wired', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open-health')), findsNothing);
  });

  testWidgets('shows a message when initialization fails', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..initializeError = const NotificationKitException(
        'Initialization failed.',
      );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not initialize local notifications'),
      findsOneWidget,
    );
  });

  testWidgets('pull triggers fire on open, resume, and interval, and '
      'stop in background', (WidgetTester tester) async {
    final service = FakeLocalNotificationService();

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.getNotificationsCalls, 1);

    // Repeated foreground resumes pull each time but must not stack
    // timers: one interval later exactly one periodic pull fires.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repository.getNotificationsCalls, 3);

    await tester.pump(const Duration(seconds: 30));
    expect(repository.getNotificationsCalls, 3);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(repository.getNotificationsCalls, 4);

    // Background stops polling entirely.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 5));
    expect(repository.getNotificationsCalls, 4);

    // Foreground again pulls immediately.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repository.getNotificationsCalls, 5);

    // Disposing the app cancels the pending timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
    expect(repository.getNotificationsCalls, 5);
  });

  testWidgets('first pull shows the empty state when the inbox is empty', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.getNotificationsCalls, 1);

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.text('No notifications yet.'), findsOneWidget);
    expect(repository.getNotificationsCalls, greaterThan(1));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('first pull failure with no data shows an error and retry', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    repository.fetchError = const NotificationFetchException('offline');

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.getNotificationsCalls, 1);

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.text('offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('first pull with cached data shows the stale offline line', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    repository
      ..stale = true
      ..notifications = <AppNotification>[
        AppNotification(
          id: 'first-pull',
          title: 'Title first-pull',
          body: 'Body first-pull',
          type: 'order_updates',
          isRead: false,
          createdAt: DateTime.utc(2026, 12, 8),
        ),
      ];

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.getNotificationsCalls, 1);

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(
      find.text('Showing cached notifications. You are offline.'),
      findsOneWidget,
    );
    expect(find.text('Title first-pull'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('pulls do not clear the denied banner', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.denied,
    );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);

    final callsBefore = repository.getNotificationsCalls;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(repository.getNotificationsCalls, greaterThan(callsBefore));
    expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('pulls do not clear the permanently denied banner', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.permanentlyDenied,
    );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(find.textContaining('Notifications are blocked'), findsNothing);
    expect(service.requestCalls, 0);
    expect(service.openSettingsCalls, 0);

    final callsBefore = repository.getNotificationsCalls;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(repository.getNotificationsCalls, greaterThan(callsBefore));
    expect(find.byKey(const Key('inbox-permission-banner')), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(find.textContaining('Notifications are blocked'), findsNothing);
    expect(service.requestCalls, 0);
    expect(service.openSettingsCalls, 0);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('pulls do not clear the missed-reminder checklist guidance', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final capabilities = FakeDeviceCapabilityService();
    final store = InMemoryReminderDeliveryStore();
    await store.upsert(
      ReminderDeliveryRecord(
        notificationId: 999003,
        reminderId: 'pull-preserve-miss',
        expectedAt: DateTime.now().subtract(const Duration(hours: 3)),
      ),
    );
    final scheduler = NotificationRollingScheduler(
      service: service,
      store: store,
      onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed,
    );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
        capabilities: capabilities,
        rollingScheduler: scheduler,
        enableInboxPullTriggers: true,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('open-health')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('health-guidance')), findsOneWidget);
    expect(find.byKey(const Key('health-open-checklist')), findsOneWidget);
    expect(find.text('Missed reminders: 1'), findsOneWidget);

    final callsBefore = repository.getNotificationsCalls;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(repository.getNotificationsCalls, greaterThan(callsBefore));
    expect(find.byKey(const Key('health-guidance')), findsOneWidget);
    expect(find.byKey(const Key('health-open-checklist')), findsOneWidget);
    expect(find.text('Missed reminders: 1'), findsOneWidget);
    expect(
      find.byKey(const Key('health-missed-pull-preserve-miss')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets(
    'home card and inbox show neutral copy for passive permanent denial',
    (WidgetTester tester) async {
      final service = FakeLocalNotificationService(
        permission: NotificationPermissionStatus.permanentlyDenied,
      );

      await tester.pumpWidget(
        NotificationKitDemoApp(
          notificationService: service,
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Notifications are off. Reminders will not arrive '
          'until they are turned on.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Notifications are blocked'), findsNothing);
      expect(service.requestCalls, 0);
      expect(service.openSettingsCalls, 0);

      await tester.tap(find.byKey(const Key('open-inbox')));
      await tester.pumpAndSettle();

      expect(find.byType(InboxPage), findsOneWidget);
      expect(
        find.text(
          'Notifications are off. Reminders will not arrive '
          'until they are turned on.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Notifications are blocked'), findsNothing);
      expect(service.requestCalls, 0);
      expect(service.openSettingsCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home card and inbox show the same denied copy', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.denied,
    );

    await tester.pumpWidget(
      NotificationKitDemoApp(
        notificationService: service,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Notifications are off. Reminders will not arrive '
        'until they are turned on.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('open-inbox')));
    await tester.pumpAndSettle();

    expect(find.byType(InboxPage), findsOneWidget);
    expect(
      find.text(
        'Notifications are off. Reminders will not arrive '
        'until they are turned on.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
