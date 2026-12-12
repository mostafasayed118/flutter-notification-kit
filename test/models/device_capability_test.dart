import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DeviceCapabilityInfo.unknown has empty identity', () {
    const info = DeviceCapabilityInfo.unknown();

    expect(info.brand, '');
    expect(info.manufacturer, '');
    expect(info.model, '');
    expect(info.sdkInt, isNull);
    expect(info, const DeviceCapabilityInfo.unknown());
  });

  test('DeviceCapabilityInfo equality includes sdkInt', () {
    const a = DeviceCapabilityInfo(
      brand: 'samsung',
      manufacturer: 'Samsung',
      model: 'SM-G991B',
      sdkInt: 34,
    );
    const b = DeviceCapabilityInfo(
      brand: 'samsung',
      manufacturer: 'Samsung',
      model: 'SM-G991B',
      sdkInt: 35,
    );

    expect(a, isNot(b));
    expect(
      a,
      const DeviceCapabilityInfo(
        brand: 'samsung',
        manufacturer: 'Samsung',
        model: 'SM-G991B',
        sdkInt: 34,
      ),
    );
  });

  test('OemDeepLinkAttempt equality', () {
    const a = OemDeepLinkAttempt(
      step: 'app_info',
      target: 'android.settings.APPLICATION_DETAILS_SETTINGS',
      resolved: true,
      launched: false,
      error: 'boom',
    );
    const b = OemDeepLinkAttempt(
      step: 'app_info',
      target: 'android.settings.APPLICATION_DETAILS_SETTINGS',
      resolved: true,
      launched: false,
      error: 'boom',
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('DeviceHealthSnapshot equality', () {
    DeviceHealthSnapshot build(bool exact, {bool? fallbackUsed = false}) =>
        DeviceHealthSnapshot(
          brand: DeviceBrand.samsung,
          manufacturer: 'Samsung',
          model: 'SM-G991B',
          sdkInt: 34,
          notificationPermission: NotificationPermissionStatus.granted,
          batteryOptimizationIgnored: true,
          exactAlarmsAllowed: exact,
          exactAlarmFallbackUsed: fallbackUsed,
          deepLinkAttempts: const <OemDeepLinkAttempt>[
            OemDeepLinkAttempt(
              step: 'samsung_deeplink',
              target:
                  'com.samsung.android.sm.ACTION_OPEN_CHECKABLE_LISTACTIVITY',
              resolved: true,
              launched: true,
            ),
          ],
        );

    expect(build(true), build(true));
    expect(build(true), isNot(build(false)));
    expect(
      build(true, fallbackUsed: null),
      isNot(build(true, fallbackUsed: false)),
    );
    expect(
      build(true, fallbackUsed: true),
      isNot(build(true, fallbackUsed: false)),
    );
  });
}
