import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/demo_app.dart';
import 'package:notification_kit_example/pages/notification_link_page.dart';

import 'helpers/fake_local_notification_service.dart';

void main() {
  testWidgets('initializes the service and opens the launch link', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..initial = const NotificationLink(
        route: '/orders/ORD-1042',
        arguments: <String, Object?>{'orderId': 'ORD-1042'},
      );

    await tester.pumpWidget(
      NotificationKitDemoApp(notificationService: service),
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
      NotificationKitDemoApp(notificationService: service),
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
      NotificationKitDemoApp(notificationService: service),
    );
    await tester.pumpAndSettle();

    service.emitLink(const NotificationLink(route: '/cart'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationLinkPage), findsOneWidget);
    expect(find.text('/cart'), findsOneWidget);
  });

  testWidgets('shows a message when initialization fails', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()
      ..initializeError = const NotificationKitException(
        'Initialization failed.',
      );

    await tester.pumpWidget(
      NotificationKitDemoApp(notificationService: service),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not initialize local notifications'),
      findsOneWidget,
    );
  });
}
