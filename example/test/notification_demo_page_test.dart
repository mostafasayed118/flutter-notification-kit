import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/demo_notification_catalog.dart';
import 'package:notification_kit_example/pages/notification_demo_page.dart';

import 'helpers/fake_local_notification_service.dart';
import 'helpers/fake_notification_repository.dart';

Future<void> pumpDemoPage(
  WidgetTester tester,
  FakeLocalNotificationService service, {
  FakeNotificationRepository? repository,
  MockNotificationRemoteDataSource? mockRemote,
}) async {
  final effectiveRepository = repository ?? FakeNotificationRepository();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: BlocProvider<NotificationsCubit>(
        create: (_) => NotificationsCubit(
          getNotifications: GetNotifications(effectiveRepository),
          markAsRead: MarkAsRead(effectiveRepository),
          clearNotifications: ClearNotifications(effectiveRepository),
        ),
        child: NotificationDemoPage(
          service: service,
          repository: effectiveRepository,
          mockRemote: mockRemote,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the 13 types grouped by audience', (
    WidgetTester tester,
  ) async {
    await pumpDemoPage(tester, FakeLocalNotificationService());

    expect(find.text('Pharmacist types (10)'), findsOneWidget);
    expect(find.text('Patient types (3)'), findsOneWidget);
    for (final spec in DemoNotificationCatalog.specs) {
      expect(find.text(spec.type), findsOneWidget, reason: spec.type);
      expect(find.text(spec.label), findsOneWidget, reason: spec.type);
    }
  });

  testWidgets('fail remote toggle flips the live mock flag', (
    WidgetTester tester,
  ) async {
    final mockRemote = MockNotificationRemoteDataSource();
    await pumpDemoPage(
      tester,
      FakeLocalNotificationService(),
      mockRemote: mockRemote,
    );

    expect(mockRemote.failOnDemand, isFalse);

    final toggle = find.byKey(const Key('fail-remote-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(mockRemote.failOnDemand, isTrue);
  });

  testWidgets('showing the same type twice uses two different ids', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await pumpDemoPage(tester, service);

    final showButton = find.byKey(
      const ValueKey<String>('show-order_confirmed'),
    );
    await tester.ensureVisible(showButton);
    await tester.tap(showButton);
    await tester.pumpAndSettle();
    await tester.tap(showButton);
    await tester.pumpAndSettle();

    expect(service.shown, hasLength(2));
    expect(service.shown.first.id, isNot(service.shown.last.id));
  });

  testWidgets('cancels one notification from its card', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await pumpDemoPage(tester, service);

    final showButton = find.byKey(
      const ValueKey<String>('show-order_confirmed'),
    );
    await tester.ensureVisible(showButton);
    await tester.tap(showButton);
    await tester.pumpAndSettle();

    final cancelButton = find.byKey(
      const ValueKey<String>('cancel-order_confirmed'),
    );
    await tester.ensureVisible(cancelButton);
    await tester.tap(cancelButton);
    await tester.pumpAndSettle();

    expect(service.shown, hasLength(1));
    expect(service.cancelled, <int>[service.shown.single.notificationId]);
  });

  testWidgets('shows notifications with the current unread count', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final repository = FakeNotificationRepository(unreadCount: 2);
    await pumpDemoPage(tester, service, repository: repository);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('show-order_confirmed')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('show-order_confirmed')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('show-order_rejected')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('show-order_rejected')));
    await tester.pumpAndSettle();

    expect(service.shown.map((AppNotification item) => item.type), <String>[
      'order_confirmed',
      'order_rejected',
    ]);
    expect(service.badgeNumbers, <int?>[2, 2]);
    expect(find.text('Order rejected shown.'), findsOneWidget);
  });

  testWidgets('resets the unread count after cancel all', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final repository = FakeNotificationRepository(unreadCount: 7);
    await pumpDemoPage(tester, service, repository: repository);

    final showButton = find.byKey(
      const ValueKey<String>('show-order_confirmed'),
    );
    await tester.ensureVisible(showButton);
    await tester.tap(showButton);
    await tester.pumpAndSettle();
    expect(service.badgeNumbers, <int?>[7]);

    await tester.tap(find.byKey(const Key('cancel-all')));
    await tester.pumpAndSettle();
    expect(repository.clearCalls, 1);

    await tester.tap(showButton);
    await tester.pumpAndSettle();
    expect(service.badgeNumbers, <int?>[7, 0]);
  });

  testWidgets('explains and requests the Android 13 permission', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.denied,
      requestResult: NotificationPermissionStatus.granted,
    );
    await pumpDemoPage(tester, service);

    expect(
      find.text(
        'Notifications are off. Reminders will not arrive until they are '
        'turned on.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Notifications are local only. Allow them so status updates and '
        'reminders can reach this device.',
      ),
      findsOneWidget,
    );

    expect(service.requestCalls, 0);

    await tester.tap(find.byKey(const Key('request-permission')));
    await tester.pumpAndSettle();

    expect(service.requestCalls, 1);
    expect(find.text('Notifications are allowed'), findsOneWidget);
  });

  testWidgets(
    'passive permanent denial stays neutral until request returns it',
    (WidgetTester tester) async {
      final service = FakeLocalNotificationService(
        permission: NotificationPermissionStatus.permanentlyDenied,
        requestResult: NotificationPermissionStatus.permanentlyDenied,
      );
      await pumpDemoPage(tester, service);

      expect(
        find.text(
          'Notifications are off. Reminders will not arrive until they are '
          'turned on.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Notifications are blocked'), findsNothing);
      expect(find.byKey(const Key('open-settings')), findsNothing);
      expect(service.requestCalls, 0);
      expect(service.openSettingsCalls, 0);

      await tester.tap(find.byKey(const Key('request-permission')));
      await tester.pumpAndSettle();

      expect(service.requestCalls, 1);
      expect(service.openSettingsCalls, 0);
      expect(
        find.text(
          'Notifications are blocked. The app cannot ask again. '
          'Open Settings to turn them on.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('open-settings')));
      await tester.pumpAndSettle();

      expect(service.openSettingsCalls, 1);
    },
  );

  testWidgets('schedules a notification ten seconds ahead', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await pumpDemoPage(tester, service);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('schedule-order_rejected')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('schedule-order_rejected')),
    );
    await tester.pumpAndSettle();

    expect(service.scheduled, hasLength(1));
    final scheduled = service.scheduled.single;
    expect(scheduled.notification.type, 'order_rejected');
    final delay = scheduled.scheduledAt.difference(DateTime.now());
    expect(delay.inSeconds, inInclusiveRange(8, 10));
    expect(service.exactRequestCalls, 0);
    expect(
      find.text('Order rejected scheduled in 10 seconds.'),
      findsOneWidget,
    );
  });

  testWidgets('asks for the exact alarm permission when it is disabled', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..exactAllowed = false
      ..exactRequestResult = true;
    await pumpDemoPage(tester, service);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('schedule-order_confirmed')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('schedule-order_confirmed')),
    );
    await tester.pumpAndSettle();

    expect(service.exactRequestCalls, 1);
    expect(service.scheduled, hasLength(1));
  });

  testWidgets('does not schedule when the exact alarm permission is refused', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..exactAllowed = false
      ..exactRequestResult = false;
    await pumpDemoPage(tester, service);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('schedule-order_confirmed')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('schedule-order_confirmed')),
    );
    await tester.pumpAndSettle();

    expect(service.exactRequestCalls, 1);
    expect(service.scheduled, isEmpty);
    expect(find.textContaining('Exact alarms are disabled'), findsOneWidget);
  });

  testWidgets('cancels every notification from the app bar', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await pumpDemoPage(tester, service);

    await tester.tap(find.byKey(const Key('cancel-all')));
    await tester.pumpAndSettle();

    expect(service.cancelAllCalls, 1);
    expect(find.text('All notifications cancelled.'), findsOneWidget);
  });

  testWidgets('logout cancels local notifications and clears the cache', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final repository = FakeNotificationRepository();
    await pumpDemoPage(tester, service, repository: repository);

    await tester.tap(find.byKey(const Key('logout')));
    await tester.pumpAndSettle();

    expect(service.cancelAllCalls, 1);
    expect(repository.clearCalls, 1);
    expect(find.text('Signed out. Notifications cleared.'), findsOneWidget);
  });

  testWidgets('logout still clears the cache when cancelAll fails', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..cancelAllError = const NotificationKitException('plugin unavailable');
    final repository = FakeNotificationRepository();
    await pumpDemoPage(tester, service, repository: repository);

    await tester.tap(find.byKey(const Key('logout')));
    await tester.pumpAndSettle();

    expect(service.cancelAllCalls, 1);
    expect(repository.clearCalls, 1);
    expect(find.text('Could not sign out.'), findsOneWidget);
  });

  testWidgets('reports a notification failure without crashing', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..showError = const NotificationKitException(
        'Notifications are not allowed.',
      );
    await pumpDemoPage(tester, service);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('show-account_status')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('show-account_status')));
    await tester.pumpAndSettle();

    expect(service.shown, isEmpty);
    expect(find.text('Notifications are not allowed.'), findsOneWidget);
  });
}
