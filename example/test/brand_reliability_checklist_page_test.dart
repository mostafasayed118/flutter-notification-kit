import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/brand_reliability_checklist.dart';
import 'package:notification_kit_example/pages/brand_reliability_checklist_page.dart';

import 'helpers/fake_device_capability_service.dart';

Future<void> pumpChecklist(
  WidgetTester tester,
  FakeDeviceCapabilityService capabilities,
) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: BrandReliabilityChecklistPage(capabilities: capabilities),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Arabic steps contain no inline English technical terms', () {
    final english = RegExp(r'[A-Za-z]{3,}');
    for (final entry in brandChecklistEntries) {
      for (final step in entry.stepsAr) {
        expect(
          english.hasMatch(step),
          isFalse,
          reason: '${entry.brand.name}: $step',
        );
      }
      expect(entry.termsEn, isNotEmpty);
    }
  });

  test('Transsion is the sole priority entry and skips OEM buttons', () {
    final transsion = brandChecklistEntries.singleWhere(
      (BrandChecklistEntry entry) => entry.brand == DeviceBrand.transsion,
    );
    expect(transsion.priority, isTrue);
    expect(transsion.researchOnly, isFalse);
    expect(transsion.hasOemComponent, isFalse);
    expect(transsion.leadsWithManualWalkthrough, isTrue);
    expect(
      brandChecklistEntries.where(
        (BrandChecklistEntry entry) => entry.priority,
      ),
      hasLength(1),
    );
    expect(
      brandChecklistEntries
          .where(
            (BrandChecklistEntry entry) => entry.brand == DeviceBrand.oneplus,
          )
          .single
          .hasOemComponent,
      isFalse,
    );
    expect(
      brandChecklistEntries
          .where(
            (BrandChecklistEntry entry) => entry.brand == DeviceBrand.samsung,
          )
          .single
          .hasSamsungDeeplink,
      isTrue,
    );
  });

  testWidgets('detected brand entry is shown first', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(brand: DeviceBrand.xiaomi);

    await pumpChecklist(tester, capabilities);

    final firstEntry = tester.widget<Card>(
      find.byKey(const Key('checklist-entry-xiaomi')),
    );
    expect(firstEntry.key, const Key('checklist-entry-xiaomi'));
    final xiaomiY = tester
        .getTopLeft(find.byKey(const Key('checklist-entry-xiaomi')))
        .dy;
    final transsionY = tester
        .getTopLeft(find.byKey(const Key('checklist-entry-transsion')))
        .dy;
    expect(xiaomiY, lessThan(transsionY));
  });

  testWidgets('transsion entry has no OEM button, samsung has deeplink', (
    WidgetTester tester,
  ) async {
    await pumpChecklist(tester, FakeDeviceCapabilityService());

    expect(find.byKey(const Key('checklist-open-oem-transsion')), findsNothing);
    expect(find.byKey(const Key('checklist-open-oem-oneplus')), findsNothing);
    expect(
      find.byKey(const Key('checklist-open-samsung-samsung')),
      findsOneWidget,
    );
    expect(find.text('Research only'), findsWidgets);
    expect(find.text('Priority'), findsOneWidget);
  });

  testWidgets('checklist buttons open targeted destinations', (
    WidgetTester tester,
  ) async {
    final capabilities = FakeDeviceCapabilityService(brand: DeviceBrand.xiaomi)
      ..attempts = <OemDeepLinkAttempt>[
        const OemDeepLinkAttempt(
          step: 'battery_optimization_settings',
          target: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
          resolved: true,
          launched: true,
        ),
      ];

    await pumpChecklist(tester, capabilities);

    await tester.tap(find.byKey(const Key('checklist-open-battery-xiaomi')));
    await tester.pumpAndSettle();
    expect(capabilities.openedDestinations, <OemSettingsDestination>[
      OemSettingsDestination.batteryOptimization,
    ]);

    await tester.tap(find.byKey(const Key('checklist-open-oem-xiaomi')));
    await tester.pumpAndSettle();
    expect(
      capabilities.openedDestinations,
      contains(OemSettingsDestination.oemAutostart),
    );

    await tester.tap(find.byKey(const Key('checklist-open-appinfo-xiaomi')));
    await tester.pumpAndSettle();
    expect(
      capabilities.openedDestinations,
      contains(OemSettingsDestination.appInfo),
    );
  });
}
