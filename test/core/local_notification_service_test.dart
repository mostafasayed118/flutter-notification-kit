import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/local_notification_service.dart';
import 'package:flutter_notification_kit/src/core/notification_schedule_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

const MethodChannel _notificationsChannel = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);
const MethodChannel _permissionsChannel = MethodChannel(
  'flutter.baseflow.com/permissions/methods',
);

const NotificationKitConfig _config = NotificationKitConfig(
  androidIcon: 'ic_stat_kit',
  channels: <NotificationChannelConfig>[
    NotificationChannelConfig(
      id: 'orders',
      name: 'Orders',
      description: 'Order updates',
      soundName: 'chime',
      importance: NotificationImportance.high,
    ),
    NotificationChannelConfig(
      id: 'alerts',
      name: 'Alerts',
      soundName: 'alert',
      importance: NotificationImportance.max,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    ),
  ],
  defaultChannelId: 'orders',
  timeZoneName: 'Africa/Cairo',
  channelByType: <String, String>{'low_stock': 'alerts'},
);

const NotificationKitConfig _disabledConfig = NotificationKitConfig(
  androidIcon: 'ic_stat_kit',
  channels: <NotificationChannelConfig>[
    NotificationChannelConfig(id: 'orders', name: 'Orders'),
  ],
  defaultChannelId: 'orders',
  schedulingEnabled: false,
);

Map<Object?, Object?> _arguments(MethodCall call) {
  return Map<Object?, Object?>.from(call.arguments as Map);
}

class _FakePlugin {
  final List<MethodCall> calls = <MethodCall>[];
  List<Map<String, Object?>> pending = <Map<String, Object?>>[];
  Map<String, Object?>? launchDetails;
  Object? initializeResult = true;
  List<Object?>? notificationChannels;
  Object? notificationChannelsError;
  bool? exactAlarmPermission = true;
  Object? zonedScheduleError;
  Object? showError;
  Object? cancelError;
  Completer<void>? zonedScheduleGate;
  Completer<void>? zonedScheduleEntered;
  int zonedScheduleCount = 0;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'initialize':
        return initializeResult;
      case 'getNotificationChannels':
        final channelsError = notificationChannelsError;
        if (channelsError != null) {
          throw channelsError;
        }
        return notificationChannels;
      case 'pendingNotificationRequests':
        return pending;
      case 'getNotificationAppLaunchDetails':
        return launchDetails;
      case 'canScheduleExactNotifications':
      case 'requestExactAlarmsPermission':
        return exactAlarmPermission;
      case 'show':
        final showError = this.showError;
        if (showError != null) {
          throw showError;
        }
        return null;
      case 'cancel':
        final cancelError = this.cancelError;
        if (cancelError != null) {
          throw cancelError;
        }
        return null;
      case 'zonedSchedule':
        zonedScheduleCount++;
        final entered = zonedScheduleEntered;
        if (entered != null && !entered.isCompleted) {
          entered.complete();
        }
        final gate = zonedScheduleGate;
        if (gate != null) {
          await gate.future;
        }
        final error = zonedScheduleError;
        if (error != null) {
          throw error;
        }
        final arguments = Map<Object?, Object?>.from(call.arguments as Map);
        pending.add(<String, Object?>{'id': arguments['id']});
        return null;
      default:
        return null;
    }
  }

  MethodCall? lastCall(String method) {
    for (final call in calls.reversed) {
      if (call.method == method) {
        return call;
      }
    }
    return null;
  }

  int count(String method) {
    return calls.where((MethodCall call) => call.method == method).length;
  }
}

/// Platform-layer stub for errors that must cross the service boundary
/// unwrapped. The mock method channel used by [_FakePlugin] re-encodes any
/// handler error that is not a [PlatformException] as
/// `PlatformException(code: 'error', …)`, which would hide whether the
/// service itself translates non-platform errors.
class _ThrowingAndroidPlugin extends AndroidFlutterLocalNotificationsPlugin {
  Object? showError;
  Object? cancelError;

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    AndroidNotificationDetails? notificationDetails,
    String? payload,
  }) async {
    final error = showError;
    if (error != null) {
      throw error;
    }
    await super.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: notificationDetails,
      payload: payload,
    );
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    final error = cancelError;
    if (error != null) {
      throw error;
    }
    await super.cancel(id: id, tag: tag);
  }
}

class _FakePermissions {
  int status = 1;
  Map<int, int> requestResult = <int, int>{17: 1};
  bool openSettingsResult = true;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return status;
      case 'requestPermissions':
        return requestResult;
      case 'openAppSettings':
        return openSettingsResult;
      default:
        return null;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePlugin plugin;
  late _FakePermissions permissions;
  late TestNotificationLogger logger;
  late FlutterLocalNotificationService service;

  setUp(() {
    plugin = _FakePlugin();
    permissions = _FakePermissions();
    logger = TestNotificationLogger();
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notificationsChannel, plugin.handle);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissionsChannel, permissions.handle);
    service = FlutterLocalNotificationService(config: _config, logger: logger);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await service.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notificationsChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissionsChannel, null);
  });

  group('initialize', () {
    test('configures the plugin and creates every channel', () async {
      await service.initialize();

      expect(service.isInitialized, isTrue);
      expect(plugin.count('initialize'), 1);
      final initialization = _arguments(plugin.lastCall('initialize')!);
      expect(initialization['defaultIcon'], 'ic_stat_kit');

      final created = plugin.calls
          .where(
            (MethodCall call) => call.method == 'createNotificationChannel',
          )
          .toList();
      expect(created, hasLength(2));

      final orders = _arguments(created.first);
      expect(orders['id'], 'orders');
      expect(orders['name'], 'Orders');
      expect(orders['description'], 'Order updates');
      expect(orders['importance'], Importance.high.value);
      expect(orders['playSound'], isTrue);
      expect(orders['sound'], 'chime');

      final alerts = _arguments(created.last);
      expect(alerts['id'], 'alerts');
      expect(alerts['playSound'], isFalse);
      expect(alerts['enableVibration'], isFalse);
      expect(alerts['showBadge'], isFalse);
    });

    test('still creates channels when reading existing ones fails', () async {
      plugin.notificationChannelsError = PlatformException(code: 'boom');

      await service.initialize();

      expect(service.isInitialized, isTrue);
      expect(plugin.count('createNotificationChannel'), 2);
      expect(logger.warnings, isEmpty);
    });

    test('is idempotent', () async {
      await service.initialize();
      await service.initialize();

      expect(plugin.count('initialize'), 1);
      expect(plugin.count('createNotificationChannel'), 2);
    });

    Map<String, Object?> existingChannel({
      String id = 'orders',
      String name = 'Orders',
      String description = 'Order updates',
      int importance = 4,
      bool playSound = true,
      String? sound = 'chime',
      bool enableVibration = true,
      bool showBadge = true,
    }) {
      return <String, Object?>{
        'id': id,
        'name': name,
        'description': description,
        'groupId': null,
        'showBadge': showBadge,
        'importance': importance,
        'bypassDnd': false,
        'playSound': playSound,
        'soundSource': sound == null ? null : 0,
        'sound': sound,
        'enableLights': false,
        'enableVibration': enableVibration,
        'vibrationPattern': null,
        'ledColor': 0,
        'audioAttributesUsage': 5,
      };
    }

    test('warns when an existing channel was created differently', () async {
      plugin.notificationChannels = <Object?>[
        existingChannel(name: 'Old orders'),
      ];

      await service.initialize();

      expect(logger.warnings, hasLength(1));
      expect(logger.warnings.single, contains('orders'));
      expect(logger.warnings.single, contains('new channel id'));
      expect(logger.warnings.single, contains('reinstall'));
    });

    test('does not warn when existing channels match the config', () async {
      plugin.notificationChannels = <Object?>[
        existingChannel(),
        existingChannel(
          id: 'alerts',
          name: 'Alerts',
          description: '',
          importance: 5,
          playSound: false,
          sound: null,
          enableVibration: false,
          showBadge: false,
        ),
      ];

      await service.initialize();

      expect(logger.warnings, isEmpty);
    });

    test('defaults to a noop logger', () async {
      final messages = <String?>[];
      final originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        messages.add(message);
      };
      addTearDown(() => debugPrint = originalDebugPrint);
      plugin.notificationChannels = <Object?>[
        existingChannel(name: 'Old orders'),
      ];
      final quiet = FlutterLocalNotificationService(config: _config);
      addTearDown(quiet.dispose);

      await quiet.initialize();

      expect(
        messages.where(
          (String? message) =>
              message?.contains('[flutter_notification_kit]') ?? false,
        ),
        isEmpty,
      );
      expect(plugin.count('createNotificationChannel'), 2);
    });

    test('fails when the plugin refuses to initialize', () async {
      plugin.initializeResult = false;

      await expectLater(
        service.initialize(),
        throwsA(isA<NotificationKitException>()),
      );
      expect(service.isInitialized, isFalse);
    });

    test('fails when the plugin returns no result', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();
      plugin.initializeResult = null;

      await expectLater(
        service.initialize(),
        throwsA(isA<NotificationKitException>()),
      );
    });

    test(
      'rejects an invalid configuration before touching the plugin',
      () async {
        final invalid = FlutterLocalNotificationService(
          config: const NotificationKitConfig(
            androidIcon: 'x',
            channels: <NotificationChannelConfig>[],
            defaultChannelId: 'missing',
            timeZoneName: 'Etc/UTC',
          ),
          logger: logger,
        );

        await expectLater(invalid.initialize(), throwsStateError);
        expect(plugin.count('initialize'), 0);
      },
    );

    test('rejects an unknown time zone with a kit error naming it', () async {
      final invalid = FlutterLocalNotificationService(
        config: const NotificationKitConfig(
          androidIcon: 'x',
          channels: <NotificationChannelConfig>[
            NotificationChannelConfig(id: 'orders', name: 'Orders'),
          ],
          defaultChannelId: 'orders',
          timeZoneName: 'Africa/Nowhere',
        ),
        logger: logger,
      );
      addTearDown(invalid.dispose);

      await expectLater(
        invalid.initialize(),
        throwsA(
          isA<NotificationKitException>().having(
            (NotificationKitException error) => error.message,
            'message',
            contains('Africa/Nowhere'),
          ),
        ),
      );
      expect(plugin.count('initialize'), 0);
    });

    test('maps every importance and a channel without a sound', () async {
      final rich = FlutterLocalNotificationService(
        config: const NotificationKitConfig(
          androidIcon: 'ic_stat_kit',
          channels: <NotificationChannelConfig>[
            NotificationChannelConfig(
              id: 'min',
              name: 'Min',
              importance: NotificationImportance.min,
            ),
            NotificationChannelConfig(
              id: 'low',
              name: 'Low',
              importance: NotificationImportance.low,
            ),
            NotificationChannelConfig(id: 'normal', name: 'Normal'),
            NotificationChannelConfig(
              id: 'high',
              name: 'High',
              importance: NotificationImportance.high,
            ),
            NotificationChannelConfig(
              id: 'max',
              name: 'Max',
              importance: NotificationImportance.max,
            ),
          ],
          defaultChannelId: 'normal',
          timeZoneName: 'Etc/UTC',
        ),
        logger: logger,
      );

      await rich.initialize();

      final importances = <Object?>[
        for (final call in plugin.calls)
          if (call.method == 'createNotificationChannel')
            _arguments(call)['importance'],
      ];
      expect(importances, <Object?>[
        Importance.min.value,
        Importance.low.value,
        Importance.defaultImportance.value,
        Importance.high.value,
        Importance.max.value,
      ]);
      await rich.dispose();
    });

    test('rejects reuse after dispose', () async {
      await service.initialize();
      await service.dispose();

      expect(service.isInitialized, isFalse);
      await expectLater(service.initialize(), throwsStateError);
    });

    test('dispose is idempotent', () async {
      await service.initialize();
      await service.dispose();
      await service.dispose();
    });
  });

  group('show', () {
    test('initializes lazily and forwards the notification', () async {
      final notification = buildNotification(
        id: '1',
        type: 'low_stock',
        payload: '{"route":"/inventory/2"}',
      );

      await service.show(notification, badgeNumber: 3);

      expect(plugin.count('initialize'), 1);
      final arguments = _arguments(plugin.lastCall('show')!);
      expect(arguments['id'], notification.notificationId);
      expect(arguments['title'], 'Title');
      expect(arguments['body'], 'Body');
      expect(arguments['payload'], '{"route":"/inventory/2"}');

      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['channelId'], 'alerts');
      expect(details['importance'], Importance.max.value);
      expect(details['priority'], Priority.max.value);
      expect(details['playSound'], isFalse);
      expect(details['enableVibration'], isFalse);
      expect(details['channelShowBadge'], isFalse);
      expect(details['sound'], 'alert');
    });

    test('rejects showing when the permission is denied', () async {
      permissions.status = 0;

      await expectLater(
        service.show(buildNotification(id: 'denied-show')),
        throwsA(isA<NotificationKitException>()),
      );
      expect(plugin.lastCall('show'), isNull);
    });

    test('uses the default channel for unknown types', () async {
      await service.show(
        buildNotification(id: '2', type: 'unexpected', payload: '  '),
      );

      final arguments = _arguments(plugin.lastCall('show')!);
      expect(arguments['payload'], '');
      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['channelId'], 'orders');
      expect(details['importance'], Importance.high.value);
      expect(details['priority'], Priority.high.value);
      expect(details['sound'], 'chime');
    });

    test('passes a null title to the plugin when the title is empty', () async {
      await service.show(buildNotification(id: '4', title: ''));

      final arguments = _arguments(plugin.lastCall('show')!);
      expect(arguments['title'], isNull);
    });

    test('sends the configured lock-screen visibility on Android', () async {
      await service.show(
        buildNotification(id: 'visibility-default', type: 'orders'),
      );

      final arguments = _arguments(plugin.lastCall('show')!);
      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['visibility'], NotificationVisibility.private.index);
    });

    test('sends Darwin details, badge and sound on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();

      await service.show(
        buildNotification(id: '3', type: 'orders', payload: null),
        badgeNumber: 7,
      );

      final arguments = _arguments(plugin.lastCall('show')!);
      expect(arguments['payload'], '');
      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['presentAlert'], isTrue);
      expect(details['presentBadge'], isTrue);
      expect(details['presentSound'], isTrue);
      expect(details['sound'], 'chime.wav');
      expect(details['badgeNumber'], 7);
    });

    test('translates unrelated platform errors to a kit error', () async {
      plugin.showError = PlatformException(code: 'boom', message: 'kaput');

      await expectLater(
        service.show(buildNotification(id: 'show-boom')),
        throwsA(
          isA<NotificationKitException>()
              .having(
                (NotificationKitException error) => error.message,
                'message',
                contains('boom'),
              )
              .having(
                (NotificationKitException error) => error.message,
                'message',
                contains('kaput'),
              ),
        ),
      );
    });

    test('propagates non-platform errors unchanged', () async {
      final throwing = _ThrowingAndroidPlugin()..showError = StateError('nope');
      FlutterLocalNotificationsPlatform.instance = throwing;

      await expectLater(
        service.show(buildNotification(id: 'show-state')),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('schedule', () {
    test(
      'schedules a one shot notification without repeat components',
      () async {
        final scheduledAt = DateTime.now().add(const Duration(days: 1));
        final notification = buildNotification(id: '10', type: 'orders');

        await service.schedule(
          ScheduledAppNotification(
            notification: notification,
            scheduledAt: scheduledAt,
          ),
        );

        final arguments = _arguments(plugin.lastCall('zonedSchedule')!);
        expect(arguments['id'], notification.notificationId);
        expect(arguments['title'], 'Title');
        expect(arguments['payload'], '');
        expect(arguments.containsKey('matchDateTimeComponents'), isFalse);
      },
    );

    test('forwards the badge number on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();

      await service.schedule(
        ScheduledAppNotification(
          notification: buildNotification(id: '16', type: 'orders'),
          scheduledAt: DateTime.now().add(const Duration(days: 1)),
          badgeNumber: 7,
        ),
      );

      final arguments = _arguments(plugin.lastCall('zonedSchedule')!);
      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['badgeNumber'], 7);
    });

    test('maps daily and weekly repeats', () async {
      final scheduledAt = DateTime.now().add(const Duration(days: 1));

      await service.schedule(
        ScheduledAppNotification(
          notification: buildNotification(id: '11'),
          scheduledAt: scheduledAt,
          repeat: NotificationRepeat.daily,
        ),
      );
      expect(
        _arguments(
          plugin.lastCall('zonedSchedule')!,
        )['matchDateTimeComponents'],
        DateTimeComponents.time.index,
      );

      await service.schedule(
        ScheduledAppNotification(
          notification: buildNotification(id: '12'),
          scheduledAt: scheduledAt,
          repeat: NotificationRepeat.weekly,
        ),
      );
      expect(
        _arguments(
          plugin.lastCall('zonedSchedule')!,
        )['matchDateTimeComponents'],
        DateTimeComponents.dayOfWeekAndTime.index,
      );
    });

    test('schedules inexactly when exact alarms are not required', () async {
      final scheduledAt = DateTime.now().add(const Duration(days: 1));

      await service.schedule(
        ScheduledAppNotification(
          notification: buildNotification(id: 'inexact-one'),
          scheduledAt: scheduledAt,
        ),
        requireExactAlarm: false,
      );

      final arguments = _arguments(plugin.lastCall('zonedSchedule')!);
      final details = _arguments(
        MethodCall('platformSpecifics', arguments['platformSpecifics']),
      );
      expect(details['scheduleMode'], 'inexactAllowWhileIdle');
    });

    test('rejects a time in the past', () async {
      await expectLater(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: '13'),
            scheduledAt: DateTime(2000),
          ),
        ),
        throwsA(isA<NotificationKitException>()),
      );
      expect(plugin.lastCall('zonedSchedule'), isNull);
    });

    test('rejects scheduling when the permission is denied', () async {
      permissions.status = 0;

      await expectLater(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: 'denied-schedule'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(isA<NotificationKitException>()),
      );
      expect(plugin.lastCall('zonedSchedule'), isNull);
    });

    test(
      'rejects scheduling when the permission is permanently denied',
      () async {
        permissions.status = 2;

        await expectLater(
          service.schedule(
            ScheduledAppNotification(
              notification: buildNotification(id: 'permanently-denied'),
              scheduledAt: DateTime.now().add(const Duration(days: 1)),
            ),
          ),
          throwsA(isA<NotificationKitException>()),
        );
        expect(plugin.lastCall('zonedSchedule'), isNull);
      },
    );

    test('translates the exact alarm platform error', () async {
      plugin.zonedScheduleError = PlatformException(
        code: 'exact_alarms_not_permitted',
      );

      await expectLater(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: '14'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(
          isA<NotificationKitException>().having(
            (NotificationKitException error) => error.message,
            'message',
            contains('Exact alarms'),
          ),
        ),
      );
    });

    test('translates unrelated platform errors to a kit error', () async {
      plugin.zonedScheduleError = PlatformException(
        code: 'boom',
        message: 'kaput',
      );

      await expectLater(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: '15'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(
          isA<NotificationKitException>().having(
            (NotificationKitException error) => error.message,
            'message',
            contains('boom'),
          ),
        ),
      );
    });

    test('enforces the iOS pending limit', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();
      plugin.pending = <Map<String, Object?>>[
        for (var index = 0; index < 64; index++) <String, Object?>{'id': index},
      ];

      await expectLater(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: '16'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(isA<NotificationScheduleLimitException>()),
      );
      expect(plugin.lastCall('zonedSchedule'), isNull);
    });

    test('does not apply the iOS limit on Android', () async {
      plugin.pending = <Map<String, Object?>>[
        for (var index = 0; index < 100; index++)
          <String, Object?>{'id': index},
      ];

      await service.schedule(
        ScheduledAppNotification(
          notification: buildNotification(id: '17'),
          scheduledAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );

      expect(plugin.lastCall('zonedSchedule'), isNotNull);
    });

    test('enforces the Android pending alarm limit', () async {
      final limitedService = FlutterLocalNotificationService(
        config: _config,
        logger: logger,
        schedulePolicy: NotificationSchedulePolicy.forTesting(
          maxPendingAndroid: 2,
        ),
      );
      addTearDown(limitedService.dispose);
      plugin.pending = <Map<String, Object?>>[
        <String, Object?>{'id': 0},
        <String, Object?>{'id': 1},
      ];

      await expectLater(
        limitedService.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: 'android-limit'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(isA<NotificationScheduleLimitException>()),
      );
      expect(plugin.lastCall('zonedSchedule'), isNull);
    });

    test('serializes concurrent schedules at the iOS pending limit', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();
      plugin.pending = <Map<String, Object?>>[
        for (var index = 0; index < 63; index++) <String, Object?>{'id': index},
      ];
      final gate = Completer<void>();
      final entered = Completer<void>();
      plugin.zonedScheduleGate = gate;
      plugin.zonedScheduleEntered = entered;
      await service.initialize();

      Future<String> outcome(Future<void> future) async {
        try {
          await future;
          return 'ok';
        } catch (error) {
          return error.runtimeType.toString();
        }
      }

      final scheduledAt = DateTime.now().add(const Duration(days: 1));
      final first = outcome(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: 'race-a'),
            scheduledAt: scheduledAt,
          ),
        ),
      );
      await entered.future;
      final second = outcome(
        service.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: 'race-b'),
            scheduledAt: scheduledAt,
          ),
        ),
      );
      for (var index = 0; index < 10; index++) {
        await Future<void>.delayed(Duration.zero);
      }
      try {
        expect(plugin.zonedScheduleCount, 1);
      } finally {
        if (!gate.isCompleted) {
          gate.complete();
        }
      }

      expect(await first, 'ok');
      expect(await second, 'NotificationScheduleLimitException');
      expect(plugin.pending, hasLength(64));
      expect(plugin.count('zonedSchedule'), 1);
    });
  });

  group('cancel and pending', () {
    test('cancels one notification', () async {
      await service.cancel(42);

      expect(_arguments(plugin.lastCall('cancel')!)['id'], 42);
    });

    test('cancels everything', () async {
      await service.cancelAll();

      expect(plugin.lastCall('cancelAll'), isNotNull);
    });

    test('translates unrelated platform errors to a kit error', () async {
      plugin.cancelError = PlatformException(code: 'boom', message: 'kaput');

      await expectLater(
        service.cancel(42),
        throwsA(
          isA<NotificationKitException>()
              .having(
                (NotificationKitException error) => error.message,
                'message',
                contains('boom'),
              )
              .having(
                (NotificationKitException error) => error.message,
                'message',
                contains('kaput'),
              ),
        ),
      );
    });

    test('propagates non-platform errors unchanged', () async {
      final throwing = _ThrowingAndroidPlugin()
        ..cancelError = StateError('nope');
      FlutterLocalNotificationsPlatform.instance = throwing;

      await expectLater(service.cancel(42), throwsA(isA<StateError>()));
    });

    test('returns the pending ids', () async {
      plugin.pending = <Map<String, Object?>>[
        <String, Object?>{'id': 11},
        <String, Object?>{'id': 22},
      ];

      expect(await service.pendingNotificationIds(), <int>[11, 22]);
    });
  });

  group('links', () {
    test('initializes the service before reading the launch details', () async {
      expect(service.isInitialized, isFalse);

      await service.initialLink();

      expect(service.isInitialized, isTrue);
      expect(plugin.count('initialize'), 1);
    });

    test('returns no launch link when the app was not launched', () async {
      expect(await service.initialLink(), isNull);
    });

    test('parses the launch payload', () async {
      plugin.launchDetails = <String, Object?>{
        'notificationLaunchedApp': true,
        'notificationResponse': <String, Object?>{
          'notificationId': 1,
          'payload': '{"route":"/orders/42"}',
          'notificationResponseType': 0,
        },
      };

      final link = await service.initialLink();

      expect(link?.route, '/orders/42');
    });

    test('treats an empty launch payload as no link', () async {
      plugin.launchDetails = <String, Object?>{
        'notificationLaunchedApp': true,
        'notificationResponse': <String, Object?>{
          'notificationId': 1,
          'payload': '',
          'notificationResponseType': 0,
        },
      };

      expect(await service.initialLink(), isNull);
    });

    test('emits taps that arrive while the app is running', () async {
      await service.initialize();
      final linkFuture = service.links.first;

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _notificationsChannel.name,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(
                'didReceiveNotificationResponse',
                <String, Object?>{
                  'notificationId': 5,
                  'actionId': null,
                  'input': null,
                  'payload': '{"route":"/orders/5"}',
                  'notificationResponseType': 0,
                },
              ),
            ),
            null,
          );

      final link = await linkFuture;
      expect(link.route, '/orders/5');
    });

    test('forwards background taps onto the links stream', () async {
      await service.initialize();
      final linkFuture = service.links.first;

      notificationKitBackgroundNotificationTap(
        NotificationResponse(
          id: 7,
          payload: '{"route":"/orders/7"}',
          notificationResponseType:
              NotificationResponseType.selectedNotification,
        ),
      );

      final link = await linkFuture;
      expect(link.route, '/orders/7');
    });

    test('ignores taps with an invalid payload', () async {
      await service.initialize();
      var emitted = false;
      final subscription = service.links.listen((_) => emitted = true);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _notificationsChannel.name,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(
                'didReceiveNotificationResponse',
                <String, Object?>{
                  'notificationId': 6,
                  'actionId': null,
                  'input': null,
                  'payload': 'not json',
                  'notificationResponseType': 0,
                },
              ),
            ),
            null,
          );
      await Future<void>.delayed(Duration.zero);

      expect(emitted, isFalse);
      expect(logger.warnings, hasLength(1));
      await subscription.cancel();
    });
  });

  group('permissions', () {
    test('maps every platform permission status', () async {
      const expected = <int, NotificationPermissionStatus>{
        0: NotificationPermissionStatus.denied,
        1: NotificationPermissionStatus.granted,
        2: NotificationPermissionStatus.permanentlyDenied,
        3: NotificationPermissionStatus.granted,
        4: NotificationPermissionStatus.permanentlyDenied,
        5: NotificationPermissionStatus.granted,
      };

      for (final entry in expected.entries) {
        permissions.status = entry.key;
        expect(await service.permissionStatus(), entry.value);
      }
    });

    test('maps a requested permission', () async {
      permissions.requestResult = <int, int>{17: 0};

      expect(
        await service.requestPermission(),
        NotificationPermissionStatus.denied,
      );
    });

    test('opens the notification settings', () async {
      expect(await service.openNotificationSettings(), isTrue);

      permissions.openSettingsResult = false;
      expect(await service.openNotificationSettings(), isFalse);
    });
  });

  group('exact alarms', () {
    test('reads and requests the Android permission', () async {
      plugin.exactAlarmPermission = true;
      expect(await service.canScheduleExactNotifications(), isTrue);

      plugin.exactAlarmPermission = false;
      expect(await service.canScheduleExactNotifications(), isFalse);
      expect(await service.requestExactAlarmsPermission(), isFalse);
    });

    test('treats a missing Android result as allowed', () async {
      plugin.exactAlarmPermission = null;

      expect(await service.canScheduleExactNotifications(), isTrue);
    });

    test('returns true off Android without calling the plugin', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();

      expect(await service.canScheduleExactNotifications(), isTrue);
      expect(await service.requestExactAlarmsPermission(), isTrue);
      expect(plugin.lastCall('canScheduleExactNotifications'), isNull);
      expect(plugin.lastCall('requestExactAlarmsPermission'), isNull);
    });
  });

  group('scheduling disabled', () {
    FlutterLocalNotificationService buildDisabledService({
      tz.Location Function(String name)? locationResolver,
    }) {
      return FlutterLocalNotificationService(
        config: _disabledConfig,
        logger: logger,
        locationResolver: locationResolver ?? tz.getLocation,
      );
    }

    test('reports schedulingEnabled from the config', () async {
      final disabled = buildDisabledService();
      addTearDown(disabled.dispose);

      expect(disabled.schedulingEnabled, isFalse);
      expect(service.schedulingEnabled, isTrue);
    });

    test('initializes without resolving a time zone', () async {
      var resolverCalls = 0;
      final disabled = buildDisabledService(
        locationResolver: (String name) {
          resolverCalls++;
          return tz.getLocation('Etc/UTC');
        },
      );
      addTearDown(disabled.dispose);

      await disabled.initialize();

      expect(disabled.isInitialized, isTrue);
      expect(resolverCalls, 0);
      expect(plugin.count('initialize'), 1);
      expect(plugin.count('createNotificationChannel'), 1);
    });

    test('schedule throws a named StateError', () async {
      var resolverCalls = 0;
      final disabled = buildDisabledService(
        locationResolver: (String name) {
          resolverCalls++;
          return tz.getLocation('Etc/UTC');
        },
      );
      addTearDown(disabled.dispose);

      await expectLater(
        disabled.schedule(
          ScheduledAppNotification(
            notification: buildNotification(id: 'disabled-schedule'),
            scheduledAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            allOf(
              contains('Scheduling'),
              contains('disabled'),
              contains('schedulingEnabled'),
            ),
          ),
        ),
      );
      expect(resolverCalls, 0);
      expect(plugin.lastCall('zonedSchedule'), isNull);
    });

    test('pending ids are empty without a plugin call', () async {
      final disabled = buildDisabledService();
      addTearDown(disabled.dispose);
      plugin.pending = <Map<String, Object?>>[
        <String, Object?>{'id': 11},
      ];

      expect(await disabled.pendingNotificationIds(), isEmpty);
      expect(plugin.lastCall('pendingNotificationRequests'), isNull);
    });

    test('cancelAll still cancels every notification', () async {
      final disabled = buildDisabledService();
      addTearDown(disabled.dispose);

      await disabled.cancelAll();

      expect(plugin.lastCall('cancelAll'), isNotNull);
    });

    test('show still forwards the notification', () async {
      final disabled = buildDisabledService();
      addTearDown(disabled.dispose);

      await disabled.show(
        buildNotification(
          id: 'disabled-show',
          payload: '{"route":"/orders/1"}',
        ),
        badgeNumber: 2,
      );

      final arguments = _arguments(plugin.lastCall('show')!);
      expect(arguments['payload'], '{"route":"/orders/1"}');
    });

    test('exact alarm helpers report false while disabled', () async {
      final disabled = buildDisabledService();
      addTearDown(disabled.dispose);
      plugin.exactAlarmPermission = true;

      expect(await disabled.canScheduleExactNotifications(), isFalse);
      expect(await disabled.requestExactAlarmsPermission(), isFalse);
      expect(plugin.lastCall('canScheduleExactNotifications'), isNull);
      expect(plugin.lastCall('requestExactAlarmsPermission'), isNull);
    });
  });
}
