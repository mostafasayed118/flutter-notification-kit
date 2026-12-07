import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/demo_notification_catalog.dart';
import 'package:notification_kit_example/pages/notification_demo_page.dart';

import 'helpers/fake_local_notification_service.dart';

Future<void> pumpDemoPage(
  WidgetTester tester,
  FakeLocalNotificationService service,
) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: NotificationDemoPage(service: service),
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

  testWidgets('shows a notification and increments the iOS badge number', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    await pumpDemoPage(tester, service);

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
    expect(service.badgeNumbers, <int?>[1, 2]);
    expect(find.text('Order rejected shown.'), findsOneWidget);
  });

  testWidgets('explains and requests the Android 13 permission', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.denied,
      requestResult: NotificationPermissionStatus.granted,
    );
    await pumpDemoPage(tester, service);

    expect(find.text('Notifications are denied'), findsOneWidget);
    expect(
      find.text(
        'Notifications are local only. Allow them so status updates and '
        'reminders can reach this device.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('request-permission')));
    await tester.pumpAndSettle();

    expect(service.requestCalls, 1);
    expect(find.text('Notifications are allowed'), findsOneWidget);
  });

  testWidgets('opens the system settings after a permanent denial', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.permanentlyDenied,
    );
    await pumpDemoPage(tester, service);

    expect(find.text('Notifications are blocked'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();

    expect(service.openSettingsCalls, 1);
  });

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
