// ignore_for_file: implementation_imports

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/pages/device_health_page.dart';
import 'package:notification_kit_example/permission_copy.dart';

import 'helpers/fake_device_capability_service.dart';
import 'helpers/fake_local_notification_service.dart';

Future<void> pumpHealth(
  WidgetTester tester,
  FakeDeviceCapabilityService capabilities, {
  NotificationRollingScheduler? rollingScheduler,
  LocalNotificationService? notificationService,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DeviceHealthPage(
        capabilities: capabilities,
        rollingScheduler: rollingScheduler,
        notificationService: notificationService,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Finder textIn(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(Text));

void main() {
  testWidgets('shows snapshot rows including unknown battery state', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(batteryIgnored: null);

    await pumpHealth(tester, capabilities);

    expect(find.text('Device health'), findsOneWidget);
    expect(textIn(const Key('health-brand')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('health-brand')),
        matching: find.textContaining('xiaomi'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('health-permission')),
        matching: find.text('Notifications allowed'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('health-exact')),
        matching: find.text('Exact alarms allowed'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('health-battery')),
        matching: find.text('Battery optimization state unknown'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('health-attempts-empty')), findsOneWidget);
    expect(find.byKey(const Key('health-topup')), findsNothing);
  });

  testWidgets('fallback tile shows the used state when recorded', (
    WidgetTester tester,
  ) async {
    await pumpHealth(tester, FakeDeviceCapabilityService(fallbackUsed: true));

    expect(
      find.descendant(
        of: find.byKey(const Key('health-fallback')),
        matching: find.text('Exact-alarm fallback was used'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('fallback tile shows no fallback when recorded false', (
    WidgetTester tester,
  ) async {
    await pumpHealth(tester, FakeDeviceCapabilityService(fallbackUsed: false));

    expect(
      find.descendant(
        of: find.byKey(const Key('health-fallback')),
        matching: find.text('No exact-alarm fallback recorded'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('fallback tile shows not recorded when unknown', (
    WidgetTester tester,
  ) async {
    await pumpHealth(tester, FakeDeviceCapabilityService());

    expect(
      find.descendant(
        of: find.byKey(const Key('health-fallback')),
        matching: find.text('Exact-alarm fallback not recorded yet'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows an error and retries the snapshot', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService()
      ..snapshotError = const NotificationKitException('health offline');

    await pumpHealth(tester, capabilities);

    expect(find.text('health offline'), findsOneWidget);
    expect(find.byKey(const Key('health-retry')), findsOneWidget);

    capabilities.snapshotError = null;
    await tester.tap(find.byKey(const Key('health-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('health-brand')), findsOneWidget);
    expect(capabilities.snapshotCalls, 2);
  });

  testWidgets('renders recorded attempts and which target opened', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService()
      ..attempts = <OemDeepLinkAttempt>[
        const OemDeepLinkAttempt(
          step: 'oem_component',
          target: 'com.miui.securitycenter/cls',
          resolved: false,
          launched: false,
          error: 'not resolved',
        ),
        const OemDeepLinkAttempt(
          step: 'battery_optimization_settings',
          target: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
          resolved: true,
          launched: true,
        ),
      ];

    await pumpHealth(tester, capabilities);

    expect(find.byKey(const Key('health-attempts-empty')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('health-attempt-oem_component')),
        matching: find.textContaining('did not open'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(
          const Key('health-attempt-battery_optimization_settings'),
        ),
        matching: find.textContaining('opened'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('open reliability settings records attempts and refreshes', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService()
      ..attempts = <OemDeepLinkAttempt>[
        const OemDeepLinkAttempt(
          step: 'app_info',
          target: 'android.settings.APPLICATION_DETAILS_SETTINGS',
          resolved: true,
          launched: true,
        ),
      ];

    await pumpHealth(tester, capabilities);
    await tapVisible(tester, const Key('health-open-reliability'));

    expect(capabilities.openCalls, 1);
    expect(capabilities.snapshotCalls, greaterThanOrEqualTo(2));
    expect(find.byKey(const Key('health-attempt-app_info')), findsOneWidget);
  });

  testWidgets('top-up wires the scheduler fallback into the snapshot', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService()..exactDenied = true;
    final capabilities = FakeDeviceCapabilityService();
    final store = InMemoryReminderDeliveryStore();
    final now = DateTime.now();
    await store.upsert(
      ReminderDeliveryRecord(
        notificationId: 999001,
        reminderId: 'health-missed-one',
        expectedAt: now.subtract(const Duration(hours: 2)),
      ),
    );
    final scheduler = NotificationRollingScheduler(
      service: service,
      store: store,
      onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed,
    );

    await pumpHealth(tester, capabilities, rollingScheduler: scheduler);

    expect(find.byKey(const Key('health-topup')), findsOneWidget);
    expect(capabilities.recordedFallback, isNull);

    await tapVisible(tester, const Key('health-topup'));

    expect(capabilities.recordedFallbackCalls, <bool>[true]);
    expect(capabilities.recordedFallback, isTrue);
    expect(
      find.descendant(
        of: find.byKey(const Key('health-fallback')),
        matching: find.text('Exact-alarm fallback was used'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('health-rolling-summary')), findsOneWidget);
    expect(
      find.textContaining('scheduled 2, beyond window 1, beyond cap 0'),
      findsOneWidget,
    );
    expect(service.scheduleRequireExact, <bool>[true, false, false]);
    expect(find.text('Missed reminders: 1'), findsOneWidget);
    expect(
      find.byKey(const Key('health-missed-health-missed-one')),
      findsOneWidget,
    );
  });

  testWidgets('exact tile says scheduling disabled when opted out', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(
      exactAllowed: false,
      schedulingEnabled: false,
    );
    final service = FakeLocalNotificationService()
      ..schedulingEnabledValue = false;

    await pumpHealth(tester, capabilities, notificationService: service);

    expect(
      find.descendant(
        of: find.byKey(const Key('health-exact')),
        matching: find.text('Scheduling disabled'),
      ),
      findsOneWidget,
    );
    expect(find.text('Exact alarms not allowed'), findsNothing);
    expect(find.byKey(const Key('health-open-exact')), findsNothing);
    expect(find.byKey(const Key('health-guidance')), findsNothing);
  });

  testWidgets('per-item settings buttons open their destinations', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(
      permission: NotificationPermissionStatus.denied,
    );
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.denied,
      requestResult: NotificationPermissionStatus.granted,
    );

    await pumpHealth(tester, capabilities, notificationService: service);

    expect(
      find.descendant(
        of: find.byKey(const Key('health-permission')),
        matching: find.text(kDeniedPermissionCopy),
      ),
      findsOneWidget,
    );
    expect(service.requestCalls, 0);
    expect(service.openSettingsCalls, 0);

    await tapVisible(tester, const Key('health-enable-permission'));
    expect(service.requestCalls, 1);
    expect(service.openSettingsCalls, 0);

    await tapVisible(tester, const Key('health-open-exact'));
    expect(service.exactRequestCalls, 1);

    await tapVisible(tester, const Key('health-open-battery'));
    expect(
      capabilities.openedDestinations,
      contains(OemSettingsDestination.batteryOptimization),
    );

    await tapVisible(tester, const Key('health-open-autostart'));
    expect(
      capabilities.openedDestinations,
      contains(OemSettingsDestination.oemAutostart),
    );
  });

  testWidgets('passive permanent denial is neutral until request returns it', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(
      permission: NotificationPermissionStatus.permanentlyDenied,
    );
    final service = FakeLocalNotificationService(
      permission: NotificationPermissionStatus.permanentlyDenied,
      requestResult: NotificationPermissionStatus.permanentlyDenied,
    );

    await pumpHealth(tester, capabilities, notificationService: service);

    expect(
      find.descendant(
        of: find.byKey(const Key('health-permission')),
        matching: find.text(kDeniedPermissionCopy),
      ),
      findsOneWidget,
    );
    expect(find.text(kPermanentlyDeniedPermissionCopy), findsNothing);
    expect(find.byKey(const Key('health-open-permission')), findsNothing);
    expect(service.requestCalls, 0);
    expect(service.openSettingsCalls, 0);

    await tapVisible(tester, const Key('health-enable-permission'));

    expect(service.requestCalls, 1);
    expect(service.openSettingsCalls, 0);
    expect(
      find.descendant(
        of: find.byKey(const Key('health-permission')),
        matching: find.text(kPermanentlyDeniedPermissionCopy),
      ),
      findsOneWidget,
    );

    await tapVisible(tester, const Key('health-open-permission'));
    expect(service.openSettingsCalls, 1);
  });

  testWidgets('permission and exact buttons hidden without the service', (
    WidgetTester tester,
  ) async {
    await pumpHealth(tester, FakeDeviceCapabilityService());

    expect(find.byKey(const Key('health-open-permission')), findsNothing);
    expect(find.byKey(const Key('health-enable-permission')), findsNothing);
    expect(find.byKey(const Key('health-open-exact')), findsNothing);
    expect(find.byKey(const Key('health-open-battery')), findsOneWidget);
    expect(find.byKey(const Key('health-open-autostart')), findsOneWidget);
  });

  testWidgets('transsion autostart button goes to App Info', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(
      brand: DeviceBrand.transsion,
      manufacturer: 'TECNO',
    );
    final service = FakeLocalNotificationService();

    await pumpHealth(tester, capabilities, notificationService: service);

    await tapVisible(tester, const Key('health-open-autostart'));

    expect(capabilities.openedDestinations, <OemSettingsDestination>[
      OemSettingsDestination.appInfo,
    ]);
  });

  testWidgets('guidance re-surfaces when permission is revoked later', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService();

    await pumpHealth(tester, capabilities);
    expect(find.byKey(const Key('health-guidance')), findsNothing);

    capabilities.permission = NotificationPermissionStatus.denied;
    await tapVisible(tester, const Key('health-refresh'));

    expect(find.byKey(const Key('health-guidance')), findsOneWidget);
    expect(find.byKey(const Key('health-open-checklist')), findsOneWidget);
  });

  testWidgets('a detected miss surfaces the checklist guidance', (
    WidgetTester tester,
  ) async {
    final service = FakeLocalNotificationService();
    final capabilities = FakeDeviceCapabilityService();
    final store = InMemoryReminderDeliveryStore();
    await store.upsert(
      ReminderDeliveryRecord(
        notificationId: 999002,
        reminderId: 'missed-checklist-one',
        expectedAt: DateTime.now().subtract(const Duration(hours: 3)),
      ),
    );
    final scheduler = NotificationRollingScheduler(
      service: service,
      store: store,
      onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed,
    );

    await pumpHealth(
      tester,
      capabilities,
      rollingScheduler: scheduler,
      notificationService: service,
    );

    expect(find.byKey(const Key('health-guidance')), findsOneWidget);
    expect(find.byKey(const Key('health-open-checklist')), findsOneWidget);
    expect(find.text('Missed reminders: 1'), findsOneWidget);
    expect(
      find.byKey(const Key('health-missed-missed-checklist-one')),
      findsOneWidget,
    );

    await tapVisible(tester, const Key('health-open-checklist'));
    expect(find.text('قائمة موثوقية الجهاز'), findsOneWidget);
  });
}
