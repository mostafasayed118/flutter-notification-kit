import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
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
      ..initial = const NotificationLink(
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

    service.emitLink(const NotificationLink(route: '/cart'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationLinkPage), findsOneWidget);
    expect(find.text('/cart'), findsOneWidget);
  });

  testWidgets('does not push the same link page twice', (
    WidgetTester tester,
  ) async {
    const link = NotificationLink(route: '/orders/ORD-1042');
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

  testWidgets('shows a fallback page for an unknown route', (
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

    service.emitLink(const NotificationLink(route: '/missing'));
    await tester.pumpAndSettle();

    expect(find.byType(UnknownRoutePage), findsOneWidget);
    expect(find.text('No screen is registered for /missing.'), findsOneWidget);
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
}
