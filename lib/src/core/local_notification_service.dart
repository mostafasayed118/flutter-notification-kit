import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/app_notification.dart';
import '../models/notification_channel_config.dart';
import '../models/notification_kit_config.dart';
import '../models/notification_link.dart';
import '../models/notification_permission_status.dart';
import '../models/scheduled_app_notification.dart';
import 'notification_kit_exception.dart';
import 'notification_logger.dart';
import 'notification_schedule_policy.dart';
import 'notification_schedule_time.dart';

/// Links parsed from background notification taps.
///
/// The plugin invokes [notificationKitBackgroundNotificationTap] in a
/// background isolate, so this controller lives at top level: service
/// instances in the main isolate subscribe to it and forward parsed links
/// onto their own [LocalNotificationService.links] stream.
final StreamController<NotificationLink> _backgroundLinks =
    StreamController<NotificationLink>.broadcast();

/// Entry point for taps that arrive while the app is in the background.
///
/// Passed to the plugin as `onDidReceiveBackgroundNotificationResponse`
/// during initialization. Parses the payload and forwards valid strict
/// links onto the shared background stream; malformed payloads warn
/// through the parser logger path and deliver nothing.
@pragma('vm:entry-point')
void notificationKitBackgroundNotificationTap(NotificationResponse response) {
  final link = NotificationLink.tryParse(response.payload);
  if (link != null) {
    _backgroundLinks.add(link);
  }
}

/// Platform independent seam over local notifications and their permission.
///
/// Every plugin call of the kit lives in this library. Applications depend on
/// this interface and inject a fake in tests, so plugin code never runs in
/// unit tests.
abstract interface class LocalNotificationService {
  /// Initializes the plugin, the time zone database and Android channels.
  ///
  /// Android channels are created once. Changing channel settings in code
  /// after a channel id already exists on a device does nothing: use a new
  /// channel id, or reinstall the app, to apply changed settings. When an
  /// existing channel differs from the configured one, the adapter logs a
  /// warning through its [NotificationLogger] during initialization.
  Future<void> initialize();

  /// Whether [initialize] completed successfully.
  bool get isInitialized;

  /// Whether scheduling is enabled in the kit config.
  ///
  /// False means the host opted out with `schedulingEnabled: false`:
  /// `schedule()` throws, exact-alarm helpers report false without
  /// touching the platform, and health surfaces must say scheduling is
  /// disabled rather than permission denied.
  bool get schedulingEnabled;

  /// Emits links for notification taps that happen while the app is running.
  Stream<NotificationLink> get links;

  /// Returns the link that launched the app, if any.
  ///
  /// Initializes the service first when [initialize] was not called yet.
  Future<NotificationLink?> initialLink();

  /// Shows a notification immediately.
  ///
  /// [badgeNumber] updates the iOS app icon badge when provided.
  ///
  /// Throws a [NotificationKitException] when the platform fails to show
  /// the notification.
  Future<void> show(AppNotification notification, {int? badgeNumber});

  /// Schedules a notification at a wall clock time in the kit time zone.
  ///
  /// [ScheduledAppNotification.badgeNumber] updates the iOS app icon badge
  /// when the notification fires.
  ///
  /// With [requireExactAlarm] true (the default) the notification is
  /// scheduled with an exact alarm and fails when exact alarms are not
  /// permitted. With it false the notification is scheduled inexactly
  /// (the system may defer it), which is the fallback to use when exact
  /// alarms are denied or revoked.
  ///
  /// Throws a [StateError] when scheduling is disabled in the config.
  Future<void> schedule(
    ScheduledAppNotification scheduled, {
    bool requireExactAlarm = true,
  });

  /// Cancels a pending or displayed notification.
  ///
  /// Throws a [NotificationKitException] when the platform fails to cancel
  /// the notification.
  Future<void> cancel(int notificationId);

  /// Cancels every notification of the application.
  Future<void> cancelAll();

  /// Returns the ids of the pending scheduled notifications.
  ///
  /// Returns an empty list when scheduling is disabled in the config.
  Future<List<int>> pendingNotificationIds();

  /// Reads the current notification permission without prompting.
  Future<NotificationPermissionStatus> permissionStatus();

  /// Requests the notification permission from the user.
  Future<NotificationPermissionStatus> requestPermission();

  /// Opens the application settings so the user can grant permissions.
  Future<bool> openNotificationSettings();

  /// Whether Android allows exact alarms on this device.
  ///
  /// Returns false when scheduling is disabled in the config. That false
  /// means scheduling is turned off, not that permission was denied.
  Future<bool> canScheduleExactNotifications();

  /// Opens the Android exact alarm permission screen.
  ///
  /// Returns false without opening anything when scheduling is disabled in
  /// the config.
  Future<bool> requestExactAlarmsPermission();

  /// Releases the link stream. The service cannot be reused afterwards.
  Future<void> dispose();
}

/// [LocalNotificationService] backed by flutter_local_notifications.
///
/// This is a thin adapter. The kit tests its own logic around the interface
/// and leaves the plugin itself to the plugin maintainers.
class FlutterLocalNotificationService implements LocalNotificationService {
  /// Creates the adapter.
  ///
  /// [logger] defaults to [NoopNotificationLogger], like the data and
  /// presentation defaults. Pass a [DebugNotificationLogger] to see warnings
  /// such as existing Android channel settings that differ from the config.
  FlutterLocalNotificationService({
    required NotificationKitConfig config,
    FlutterLocalNotificationsPlugin? plugin,
    NotificationLogger logger = const NoopNotificationLogger(),
    NotificationSchedulePolicy? schedulePolicy,
    tz.Location Function(String name) locationResolver = tz.getLocation,
  }) : _config = config,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _logger = logger,
       _schedulePolicy = schedulePolicy ?? NotificationSchedulePolicy(),
       _locationResolver = locationResolver {
    _backgroundSubscription = _backgroundLinks.stream.listen((
      NotificationLink link,
    ) {
      if (!_links.isClosed) {
        _links.add(link);
      }
    });
  }

  final NotificationKitConfig _config;
  final FlutterLocalNotificationsPlugin _plugin;
  final NotificationLogger _logger;
  final NotificationSchedulePolicy _schedulePolicy;
  final tz.Location Function(String name) _locationResolver;
  final StreamController<NotificationLink> _links =
      StreamController<NotificationLink>.broadcast();
  late final StreamSubscription<NotificationLink> _backgroundSubscription;

  tz.Location? _location;
  bool _initialized = false;
  bool _disposed = false;
  Future<void> _scheduleChain = Future<void>.value();

  @override
  bool get isInitialized => _initialized;

  @override
  bool get schedulingEnabled => _config.schedulingEnabled;

  @override
  Stream<NotificationLink> get links => _links.stream;

  @override
  Future<void> initialize() async {
    if (_disposed) {
      throw StateError('The notification service was disposed.');
    }
    if (_initialized) {
      return;
    }

    _config.validate();
    if (_config.schedulingEnabled) {
      tz_data.initializeTimeZones();
      try {
        _location = _locationResolver(_config.timeZoneName!);
      } on tz.LocationNotFoundException {
        throw NotificationKitException(
          'Unknown time zone "${_config.timeZoneName}". Use an IANA name such '
          'as Africa/Cairo.',
        );
      }
    }

    final settings = InitializationSettings(
      android: AndroidInitializationSettings(_config.androidIcon),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    final initialized = await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleResponse,
      onDidReceiveBackgroundNotificationResponse:
          notificationKitBackgroundNotificationTap,
    );
    if (initialized != true) {
      throw const NotificationKitException(
        'Local notification initialization failed.',
      );
    }

    await _createAndroidChannels();
    _initialized = true;
  }

  @override
  Future<void> show(AppNotification notification, {int? badgeNumber}) async {
    await _ensureInitialized();
    await _requirePermissionGranted('showing notifications');
    final channel = _config.channelForType(notification.type);
    try {
      await _plugin.show(
        id: notification.notificationId,
        title: notification.title,
        body: notification.body,
        notificationDetails: _detailsFor(channel, badgeNumber: badgeNumber),
        payload: _normalizePayload(notification.payload),
      );
    } on PlatformException catch (error) {
      throw NotificationKitException(
        'Showing failed with ${error.code}: '
        '${error.message ?? 'unknown error'}',
      );
    }
  }

  @override
  Future<void> schedule(
    ScheduledAppNotification scheduled, {
    bool requireExactAlarm = true,
  }) async {
    await _ensureInitialized();
    if (!_config.schedulingEnabled) {
      throw StateError('Scheduling is disabled (schedulingEnabled is false).');
    }
    final location = _location!;
    final scheduledDate = toZonedWallClock(scheduled.scheduledAt, location);
    if (!scheduledDate.isAfter(tz.TZDateTime.now(location))) {
      throw const NotificationKitException(
        'Scheduled notifications need a future time.',
      );
    }

    await _requirePermissionGranted('scheduling notifications');

    return _enqueueSchedule(() async {
      final pending = await pendingNotificationIds();
      final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
      if (!_schedulePolicy.canSchedule(
        isIOS: isIOS,
        pendingCount: pending.length,
      )) {
        throw NotificationScheduleLimitException(
          isIOS
              ? 'iOS keeps at most ${_schedulePolicy.maxPendingIOS} pending '
                    'notifications. Cancel one before scheduling another.'
              : 'Android pending alarm limit reached. Cancel one before '
                    'scheduling another.',
        );
      }

      final channel = _config.channelForType(scheduled.notification.type);
      try {
        await _plugin.zonedSchedule(
          id: scheduled.notification.notificationId,
          title: scheduled.notification.title,
          body: scheduled.notification.body,
          scheduledDate: scheduledDate,
          notificationDetails: _detailsFor(
            channel,
            badgeNumber: scheduled.badgeNumber,
          ),
          androidScheduleMode: requireExactAlarm
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          payload: _normalizePayload(scheduled.notification.payload),
          matchDateTimeComponents: _repeatComponents(scheduled.repeat),
        );
      } on PlatformException catch (error) {
        if (error.code == 'exact_alarms_not_permitted') {
          throw const NotificationKitException(
            'Exact alarms are not permitted on this device. Request the exact '
            'alarm permission before scheduling.',
          );
        }
        throw NotificationKitException(
          'Scheduling failed with ${error.code}: '
          '${error.message ?? 'unknown error'}',
        );
      }
    });
  }

  Future<void> _enqueueSchedule(Future<void> Function() task) {
    final run = _scheduleChain.then((_) => task());
    _scheduleChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<void> cancel(int notificationId) async {
    await _ensureInitialized();
    try {
      await _plugin.cancel(id: notificationId);
    } on PlatformException catch (error) {
      throw NotificationKitException(
        'Canceling failed with ${error.code}: '
        '${error.message ?? 'unknown error'}',
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _ensureInitialized();
    await _plugin.cancelAll();
  }

  @override
  Future<List<int>> pendingNotificationIds() async {
    if (!_config.schedulingEnabled) {
      return const <int>[];
    }
    await _ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    return <int>[for (final request in pending) request.id];
  }

  @override
  Future<NotificationLink?> initialLink() async {
    await _ensureInitialized();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) {
      return null;
    }
    return NotificationLink.tryParse(
      details.notificationResponse?.payload,
      logger: _logger,
    );
  }

  @override
  Future<NotificationPermissionStatus> permissionStatus() async {
    return _mapPermissionStatus(await Permission.notification.status);
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    return _mapPermissionStatus(await Permission.notification.request());
  }

  @override
  Future<bool> openNotificationSettings() => openAppSettings();

  @override
  Future<bool> canScheduleExactNotifications() async {
    if (!_config.schedulingEnabled) {
      return false;
    }
    final android = _androidPlugin;
    if (android == null) {
      return true;
    }
    return await android.canScheduleExactNotifications() ?? true;
  }

  @override
  Future<bool> requestExactAlarmsPermission() async {
    if (!_config.schedulingEnabled) {
      return false;
    }
    final android = _androidPlugin;
    if (android == null) {
      return true;
    }
    return await android.requestExactAlarmsPermission() ?? false;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _initialized = false;
    await _backgroundSubscription.cancel();
    await _links.close();
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin {
    return _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
  }

  Future<void> _createAndroidChannels() async {
    final android = _androidPlugin;
    if (android == null) {
      return;
    }
    await _warnIfExistingChannelsDiffer(android);
    for (final channel in _config.channels) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          channel.id,
          channel.name,
          description: channel.description,
          importance: _mapImportance(channel.importance),
          playSound: channel.playSound,
          sound: channel.soundName == null
              ? null
              : RawResourceAndroidNotificationSound(channel.soundName!),
          enableVibration: channel.enableVibration,
          showBadge: channel.showBadge,
        ),
      );
    }
  }

  Future<void> _warnIfExistingChannelsDiffer(
    AndroidFlutterLocalNotificationsPlugin android,
  ) async {
    final List<AndroidNotificationChannel>? existing;
    try {
      existing = await android.getNotificationChannels();
    } on Exception {
      return;
    }
    if (existing == null || existing.isEmpty) {
      return;
    }
    final byId = <String, AndroidNotificationChannel>{
      for (final channel in existing) channel.id: channel,
    };
    for (final channel in _config.channels) {
      final current = byId[channel.id];
      if (current != null && _androidChannelDiffers(channel, current)) {
        _logger.warning(
          'Android notification channel "${channel.id}" already exists '
          'with different settings. Android channels are created once, so '
          'this configuration will not take effect. Use a new channel id '
          'or reinstall the app to apply the changed settings.',
        );
      }
    }
  }

  bool _androidChannelDiffers(
    NotificationChannelConfig expected,
    AndroidNotificationChannel actual,
  ) {
    return actual.name != expected.name ||
        (actual.description ?? '') != expected.description ||
        actual.importance != _mapImportance(expected.importance) ||
        actual.playSound != expected.playSound ||
        (expected.playSound &&
            expected.soundName != null &&
            actual.sound?.sound != expected.soundName) ||
        actual.enableVibration != expected.enableVibration ||
        actual.showBadge != expected.showBadge;
  }

  NotificationDetails _detailsFor(
    NotificationChannelConfig channel, {
    int? badgeNumber,
  }) {
    final soundName = channel.soundName;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: _mapImportance(channel.importance),
        priority: _mapPriority(channel.importance),
        playSound: channel.playSound,
        sound: soundName == null
            ? null
            : RawResourceAndroidNotificationSound(soundName),
        enableVibration: channel.enableVibration,
        channelShowBadge: channel.showBadge,
        visibility: NotificationVisibility.values.byName(
          channel.visibility.name,
        ),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: channel.showBadge,
        presentSound: channel.playSound,
        sound: soundName == null ? null : _iosSoundName(soundName),
        badgeNumber: badgeNumber,
      ),
      macOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: channel.showBadge,
        presentSound: channel.playSound,
        sound: soundName == null ? null : _iosSoundName(soundName),
        badgeNumber: badgeNumber,
      ),
    );
  }

  Future<void> _ensureInitialized() async {
    if (!_initialized) {
      await initialize();
    }
  }

  Future<void> _requirePermissionGranted(String action) async {
    final status = await permissionStatus();
    if (status != NotificationPermissionStatus.granted) {
      throw NotificationKitException(
        'Notification permission is not granted. Grant permission before '
        '$action.',
      );
    }
  }

  void _handleResponse(NotificationResponse response) {
    final link = NotificationLink.tryParse(response.payload, logger: _logger);
    if (link != null && !_links.isClosed) {
      _links.add(link);
    }
  }

  String? _normalizePayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) {
      return null;
    }
    return payload;
  }

  String _iosSoundName(String soundName) {
    return soundName.endsWith('.wav') ? soundName : '$soundName.wav';
  }

  DateTimeComponents? _repeatComponents(NotificationRepeat repeat) {
    return switch (repeat) {
      NotificationRepeat.none => null,
      NotificationRepeat.daily => DateTimeComponents.time,
      NotificationRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
    };
  }

  Importance _mapImportance(NotificationImportance importance) {
    return switch (importance) {
      NotificationImportance.min => Importance.min,
      NotificationImportance.low => Importance.low,
      NotificationImportance.defaultImportance => Importance.defaultImportance,
      NotificationImportance.high => Importance.high,
      NotificationImportance.max => Importance.max,
    };
  }

  Priority _mapPriority(NotificationImportance importance) {
    return switch (importance) {
      NotificationImportance.min => Priority.min,
      NotificationImportance.low => Priority.low,
      NotificationImportance.defaultImportance => Priority.defaultPriority,
      NotificationImportance.high => Priority.high,
      NotificationImportance.max => Priority.max,
    };
  }

  NotificationPermissionStatus _mapPermissionStatus(PermissionStatus status) {
    return switch (status) {
      PermissionStatus.granted ||
      PermissionStatus.limited ||
      PermissionStatus.provisional => NotificationPermissionStatus.granted,
      PermissionStatus.denied => NotificationPermissionStatus.denied,
      PermissionStatus.permanentlyDenied || PermissionStatus.restricted =>
        NotificationPermissionStatus.permanentlyDenied,
    };
  }
}
