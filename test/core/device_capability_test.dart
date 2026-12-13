import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/device_capability.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../helpers/fake_local_notification_service.dart';
import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

const MethodChannel _oemChannel = MethodChannel('test/oem_settings');
const MethodChannel _deviceInfoChannel = MethodChannel(
  'dev.fluttercommunity.plus/device_info',
);

DeviceCapabilityInfo _info({
  String brand = 'samsung',
  String manufacturer = 'Samsung',
  String model = 'SM-G991B',
  int? sdkInt = 34,
}) {
  return DeviceCapabilityInfo(
    brand: brand,
    manufacturer: manufacturer,
    model: model,
    sdkInt: sdkInt,
  );
}

Map<String, Object?> _androidDeviceInfoMap({
  String brand = 'Xiaomi',
  String manufacturer = 'Xiaomi',
  String model = '2201117TG',
  int sdkInt = 34,
}) {
  return <String, Object?>{
    'board': 'board',
    'bootloader': 'bootloader',
    'brand': brand,
    'device': 'device',
    'display': 'display',
    'fingerprint': 'fingerprint',
    'hardware': 'hardware',
    'host': 'host',
    'id': 'id',
    'manufacturer': manufacturer,
    'model': model,
    'product': 'product',
    'name': '',
    'supported32BitAbis': <String>[],
    'supported64BitAbis': <String>[],
    'supportedAbis': <String>[],
    'tags': 'tags',
    'time': 0,
    'type': 'user',
    'isPhysicalDevice': true,
    'freeDiskSize': 0,
    'totalDiskSize': 0,
    'isLowRamDevice': false,
    'physicalRamSize': 0,
    'availableRamSize': 0,
    'systemFeatures': <String>[],
    'version': <String, Object?>{
      'baseOS': null,
      'codename': 'REL',
      'incremental': 'incremental',
      'previewSdkInt': 0,
      'release': '14',
      'sdkInt': sdkInt,
      'securityPatch': '2026-01-01',
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeLocalNotificationService notifications;
  late TestNotificationLogger logger;
  late TestDefaultBinaryMessenger messenger;

  setUp(() {
    notifications = FakeLocalNotificationService();
    logger = TestNotificationLogger();
    messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_oemChannel, null);
    messenger.setMockMethodCallHandler(_deviceInfoChannel, null);
  });

  DefaultDeviceCapabilityService build({DeviceInfoProvider? provider}) {
    return DefaultDeviceCapabilityService(
      notifications: notifications,
      deviceInfoProvider: provider,
      channel: _oemChannel,
      logger: logger,
    );
  }

  group('snapshot', () {
    test('combines brand, permission, battery and exact state', () async {
      notifications.permission = NotificationPermissionStatus.denied;
      notifications.exactAllowed = false;
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        if (call.method == 'isIgnoringBatteryOptimizations') {
          return true;
        }
        return null;
      });
      final service = build(provider: () async => _info());

      final snapshot = await service.snapshot();

      expect(snapshot.brand, DeviceBrand.samsung);
      expect(snapshot.manufacturer, 'Samsung');
      expect(snapshot.model, 'SM-G991B');
      expect(snapshot.sdkInt, 34);
      expect(
        snapshot.notificationPermission,
        NotificationPermissionStatus.denied,
      );
      expect(snapshot.batteryOptimizationIgnored, isTrue);
      expect(snapshot.exactAlarmsAllowed, isFalse);
      expect(snapshot.exactAlarmFallbackUsed, isNull);
      expect(snapshot.deepLinkAttempts, isEmpty);
      expect(snapshot.schedulingEnabled, isTrue);
    });

    test('reports disabled scheduling explicitly in the snapshot', () async {
      notifications.schedulingEnabledValue = false;
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        if (call.method == 'isIgnoringBatteryOptimizations') {
          return true;
        }
        return null;
      });
      final service = build(provider: () async => _info());

      final snapshot = await service.snapshot();

      expect(snapshot.schedulingEnabled, isFalse);
    });

    test(
      'carries the recorded exact-alarm fallback, stickily, once recorded',
      () async {
        messenger.setMockMethodCallHandler(_oemChannel, (
          MethodCall call,
        ) async {
          return false;
        });
        final service = build(provider: () async => _info());

        service.recordExactAlarmFallbackUsed(false);
        expect((await service.snapshot()).exactAlarmFallbackUsed, isFalse);

        service.recordExactAlarmFallbackUsed(true);
        expect((await service.snapshot()).exactAlarmFallbackUsed, isTrue);

        service.recordExactAlarmFallbackUsed(false);
        expect((await service.snapshot()).exactAlarmFallbackUsed, isTrue);
      },
    );

    test('falls back to unknown identity when the provider throws', () async {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        return false;
      });
      final service = build(
        provider: () async => throw StateError('no device'),
      );

      final snapshot = await service.snapshot();

      expect(snapshot.brand, DeviceBrand.other);
      expect(snapshot.manufacturer, '');
      expect(snapshot.model, '');
      expect(snapshot.sdkInt, isNull);
      expect(snapshot.batteryOptimizationIgnored, isFalse);
      expect(
        logger.warnings.where(
          (warning) => warning.contains('Could not read device info'),
        ),
        hasLength(1),
      );
    });

    test(
      'reports battery state as unknown without a channel handler',
      () async {
        final service = build(provider: () async => _info());

        final snapshot = await service.snapshot();

        expect(snapshot.batteryOptimizationIgnored, isNull);
      },
    );

    test('reports battery state as unknown on a platform error', () async {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        throw PlatformException(code: 'battery_query_failed');
      });
      final service = build(provider: () async => _info());

      final snapshot = await service.snapshot();

      expect(snapshot.batteryOptimizationIgnored, isNull);
      expect(
        logger.warnings.where(
          (warning) => warning.contains('battery optimization state'),
        ),
        hasLength(1),
      );
    });

    test('reads the default device_info_plus provider', () async {
      messenger.setMockMethodCallHandler(_deviceInfoChannel, (
        MethodCall call,
      ) async {
        if (call.method == 'getDeviceInfo') {
          return _androidDeviceInfoMap();
        }
        return null;
      });
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        return true;
      });
      final service = build();

      final snapshot = await service.snapshot();

      expect(snapshot.brand, DeviceBrand.xiaomi);
      expect(snapshot.manufacturer, 'Xiaomi');
      expect(snapshot.model, '2201117TG');
      expect(snapshot.sdkInt, 34);
      expect(snapshot.batteryOptimizationIgnored, isTrue);
    });

    test(
      'falls back to unknown when device_info_plus is unavailable',
      () async {
        final service = build();

        final snapshot = await service.snapshot();

        expect(snapshot.brand, DeviceBrand.other);
        expect(snapshot.manufacturer, '');
        expect(snapshot.sdkInt, isNull);
      },
    );
  });

  group('fallback wiring', () {
    test(
      'snapshot stays null after an exact schedule and records a real fallback',
      () async {
        messenger.setMockMethodCallHandler(_oemChannel, (
          MethodCall call,
        ) async {
          return false;
        });
        final service = build(provider: () async => _info());
        final exactScheduler = NotificationRollingScheduler(
          service: notifications,
          onExactAlarmFallbackUsed: service.recordExactAlarmFallbackUsed,
        );
        final reminder = ScheduledAppNotification(
          notification: buildNotification(id: 'wire-1'),
          scheduledAt: DateTime.now().add(const Duration(days: 1)),
        );

        await exactScheduler.scheduleUpcoming(<ScheduledAppNotification>[
          reminder,
        ], isIOS: false);
        expect((await service.snapshot()).exactAlarmFallbackUsed, isNull);

        notifications.exactDenied = true;
        notifications.pendingIds.clear();
        final deniedScheduler = NotificationRollingScheduler(
          service: notifications,
          onExactAlarmFallbackUsed: service.recordExactAlarmFallbackUsed,
        );
        await deniedScheduler.scheduleUpcoming(<ScheduledAppNotification>[
          reminder,
        ], isIOS: false);
        expect((await service.snapshot()).exactAlarmFallbackUsed, isTrue);
      },
    );
  });

  group('openSettings', () {
    test('passes the destination and parses targeted attempts', () async {
      Object? destinationArgument;
      Object? brandArgument;
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        if (call.method == 'openOemSettingsDestination') {
          final arguments = call.arguments as Map<Object?, Object?>;
          brandArgument = arguments['brand'];
          destinationArgument = arguments['destination'];
          return <String, Object?>{
            'attempts': <Object?>[
              <String, Object?>{
                'step': 'battery_optimization_settings',
                'target':
                    'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
                'resolved': true,
                'launched': true,
              },
            ],
          };
        }
        return null;
      });
      final service = build(provider: () async => _info());

      final attempts = await service.openSettings(
        OemSettingsDestination.batteryOptimization,
      );

      expect(brandArgument, 'samsung');
      expect(destinationArgument, 'batteryOptimization');
      expect(attempts, hasLength(1));
      expect(attempts.single.step, 'battery_optimization_settings');
      expect(attempts.single.launched, isTrue);
      expect(service.lastDeepLinkAttempts, attempts);
      expect((await service.snapshot()).deepLinkAttempts, attempts);
    });

    test('synthesizes a failed attempt without a handler', () async {
      final service = build(provider: () async => _info());

      final attempts = await service.openSettings(
        OemSettingsDestination.appInfo,
      );

      expect(attempts, hasLength(1));
      expect(attempts.single.step, 'app_info');
      expect(
        attempts.single.target,
        'android.settings.APPLICATION_DETAILS_SETTINGS',
      );
      expect(attempts.single.error, 'platform channel unavailable');
    });

    test('synthesizes a failed attempt on a platform error', () async {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        throw PlatformException(code: 'dest_fail');
      });
      final service = build(provider: () async => _info());

      final attempts = await service.openSettings(
        OemSettingsDestination.oemAutostart,
      );

      expect(attempts.single.step, 'oem_component');
      expect(attempts.single.target, '');
      expect(attempts.single.error, 'dest_fail');
    });
  });

  group('openReliabilitySettings', () {
    test('parses recorded attempts and keeps them on the snapshot', () async {
      Object? brandArgument;
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        if (call.method == 'isIgnoringBatteryOptimizations') {
          return true;
        }
        if (call.method == 'openReliabilitySettings') {
          brandArgument = (call.arguments as Map<Object?, Object?>)['brand'];
          return <String, Object?>{
            'attempts': <Object?>[
              <String, Object?>{
                'step': 'oem_component',
                'target': 'com.miui.securitycenter/cls',
                'resolved': false,
                'launched': false,
                'error': 'not resolved',
              },
              <String, Object?>{
                'step': 'battery_optimization_settings',
                'target':
                    'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
                'resolved': true,
                'launched': true,
              },
              'junk-entry',
              <String, Object?>{'step': 'app_info'},
            ],
          };
        }
        return null;
      });
      final service = build(
        provider: () async => _info(brand: 'Xiaomi', manufacturer: 'Xiaomi'),
      );

      final attempts = await service.openReliabilitySettings();

      expect(brandArgument, 'xiaomi');
      expect(attempts, hasLength(3));
      expect(attempts.first.step, 'oem_component');
      expect(attempts.first.resolved, isFalse);
      expect(attempts.first.launched, isFalse);
      expect(attempts.first.error, 'not resolved');
      expect(attempts[1].launched, isTrue);
      expect(attempts[1].error, isNull);
      expect(attempts.last.step, 'app_info');
      expect(attempts.last.target, '');
      expect(attempts.last.resolved, isFalse);
      expect(attempts.last.launched, isFalse);
      expect(service.lastDeepLinkAttempts, attempts);
      expect(
        logger.warnings.where((warning) => warning.contains('did not launch')),
        hasLength(2),
      );

      final snapshot = await service.snapshot();
      expect(snapshot.deepLinkAttempts, attempts);
    });

    test('returns no attempts when the channel reports none', () async {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        return <String, Object?>{'attempts': 'not-a-list'};
      });
      final service = build(provider: () async => _info());

      expect(await service.openReliabilitySettings(), isEmpty);
      expect(service.lastDeepLinkAttempts, isEmpty);
    });

    test('records one failed app_info attempt without a handler', () async {
      final service = build(provider: () async => _info());

      final attempts = await service.openReliabilitySettings();

      expect(attempts, hasLength(1));
      expect(attempts.single.step, 'app_info');
      expect(
        attempts.single.target,
        'android.settings.APPLICATION_DETAILS_SETTINGS',
      );
      expect(attempts.single.resolved, isFalse);
      expect(attempts.single.launched, isFalse);
      expect(attempts.single.error, 'platform channel unavailable');
      expect(
        logger.warnings.where(
          (warning) => warning.contains('channel unavailable'),
        ),
        hasLength(1),
      );
    });

    test('records the platform error message when the channel fails', () async {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        throw PlatformException(code: 'oem_fail', message: 'kaput');
      });
      final service = build(provider: () async => _info());

      final attempts = await service.openReliabilitySettings();

      expect(attempts.single.error, 'kaput');
      expect(
        logger.warnings.where((warning) => warning.contains('channel failed')),
        hasLength(1),
      );
    });

    test(
      'records the platform error code when no message is present',
      () async {
        messenger.setMockMethodCallHandler(_oemChannel, (
          MethodCall call,
        ) async {
          throw PlatformException(code: 'oem_fail');
        });
        final service = build(provider: () async => _info());

        final attempts = await service.openReliabilitySettings();

        expect(attempts.single.error, 'oem_fail');
      },
    );
  });

  group('persisted exact-alarm fallback record (D5)', () {
    late Directory tempDir;
    var boxIndex = 0;
    final openBoxes = <Box<String>>[];

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'notification_kit_capability_',
      );
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      for (final box in openBoxes) {
        await box.close();
      }
      openBoxes.clear();
    });

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    Future<Box<String>> openFallbackBox(String name) async {
      final box = await Hive.openBox<String>(name);
      openBoxes.add(box);
      return box;
    }

    Future<String> freshBoxName() async {
      boxIndex++;
      return 'capability_fallback_$boxIndex';
    }

    DefaultDeviceCapabilityService buildPersisted(Box<String> box) {
      messenger.setMockMethodCallHandler(_oemChannel, (MethodCall call) async {
        if (call.method == 'isIgnoringBatteryOptimizations') {
          return true;
        }
        return null;
      });
      return DefaultDeviceCapabilityService(
        notifications: notifications,
        deviceInfoProvider: () async => _info(),
        channel: _oemChannel,
        logger: logger,
        capabilityBox: box,
      );
    }

    test('null until first recording against a fresh/empty store', () async {
      final box = await openFallbackBox(await freshBoxName());
      final service = buildPersisted(box);

      expect((await service.snapshot()).exactAlarmFallbackUsed, isNull);
    });

    test(
      'recorded fallback survives a fresh instance over the same store',
      () async {
        final name = await freshBoxName();
        final firstBox = await openFallbackBox(name);
        final first = buildPersisted(firstBox);
        first.recordExactAlarmFallbackUsed(true);
        expect((await first.snapshot()).exactAlarmFallbackUsed, isTrue);

        // Simulate a process restart: close the box, reopen from disk,
        // and build a brand-new service instance over it.
        await firstBox.close();
        openBoxes.remove(firstBox);
        final reopenedBox = await openFallbackBox(name);
        final second = buildPersisted(reopenedBox);

        expect((await second.snapshot()).exactAlarmFallbackUsed, isTrue);
      },
    );

    test('false recorded first is overwritten by a later true', () async {
      final box = await openFallbackBox(await freshBoxName());
      final service = buildPersisted(box);

      service.recordExactAlarmFallbackUsed(false);
      expect((await service.snapshot()).exactAlarmFallbackUsed, isFalse);

      final freshAfterFalse = buildPersisted(box);
      expect(
        (await freshAfterFalse.snapshot()).exactAlarmFallbackUsed,
        isFalse,
      );

      service.recordExactAlarmFallbackUsed(true);
      expect((await service.snapshot()).exactAlarmFallbackUsed, isTrue);

      final fresh = buildPersisted(box);
      expect((await fresh.snapshot()).exactAlarmFallbackUsed, isTrue);
    });

    test('true is never erased by a later false', () async {
      final box = await openFallbackBox(await freshBoxName());
      final service = buildPersisted(box);

      service.recordExactAlarmFallbackUsed(true);
      service.recordExactAlarmFallbackUsed(false);
      expect((await service.snapshot()).exactAlarmFallbackUsed, isTrue);

      final fresh = buildPersisted(box);
      expect((await fresh.snapshot()).exactAlarmFallbackUsed, isTrue);
    });

    test('an unrecognized stored value reads as unknown', () async {
      final box = await openFallbackBox(await freshBoxName());
      await box.put(
        DefaultDeviceCapabilityService.exactAlarmFallbackStorageKey,
        'garbage',
      );
      final service = buildPersisted(box);

      expect((await service.snapshot()).exactAlarmFallbackUsed, isNull);
    });
  });
}
