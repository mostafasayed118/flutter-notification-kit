import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce/hive.dart';

import '../models/device_brand.dart';
import '../models/device_capability.dart';
import 'local_notification_service.dart';
import 'notification_logger.dart';

/// Supplies raw device identity for capability detection.
///
/// The default implementation reads `device_info_plus`; tests inject a
/// fake so plugin channels never run in unit tests beyond the contract
/// under test.
typedef DeviceInfoProvider = Future<DeviceCapabilityInfo> Function();

/// Queryable device capability and OEM deep-link seam.
///
/// The honest queryable signals are battery-optimization state
/// (`isIgnoringBatteryOptimizations`), exact-alarm permission, and the
/// notification permission status - there is no autostart-state API on
/// any OEM. Deep-link attempts are returned (and kept on the service) as
/// data, so the health-check UI is the authoritative record of OEM
/// fallthroughs; logs are secondary.
abstract interface class DeviceCapabilityService {
  /// Records whether a rolling-window scheduling call used the inexact
  /// fallback because exact alarms were denied (see
  /// `RollingWindowResult.exactAlarmFallbackUsed`).
  ///
  /// Recording is sticky: once `true` has been recorded it stays `true`
  /// for the lifetime of the service, so a later exact success does not
  /// erase the fact that a fallback happened. Until the first call,
  /// [DeviceHealthSnapshot.exactAlarmFallbackUsed] is null (unknown).
  /// The default implementation also persists the recorded value when
  /// constructed with a Hive capability box, so it survives restarts.
  void recordExactAlarmFallbackUsed(bool used);

  /// Reads the current capability snapshot without prompting.
  Future<DeviceHealthSnapshot> snapshot();

  /// Attempts the reliability deep-link fallthrough chain for this
  /// device's brand and returns every recorded attempt.
  ///
  /// Chain, in order: OEM autostart component (Samsung: the official
  /// Never-sleeping-apps deeplink) when the brand has one, then battery
  /// optimization settings, then App Info. Transsion and OnePlus skip
  /// the component attempt entirely. A failed attempt never blocks the
  /// chain and is never thrown to the caller.
  Future<List<OemDeepLinkAttempt>> openReliabilitySettings();

  /// Attempts one targeted [OemSettingsDestination] and returns every
  /// recorded attempt. Per-item health-screen buttons use this so each
  /// button opens the page it labels. Attempts replace the recorded
  /// attempts on the next snapshot. Never throws to the caller: without a
  /// host handler one recorded failed attempt is returned.
  Future<List<OemDeepLinkAttempt>> openSettings(
    OemSettingsDestination destination,
  );
}

/// [DeviceCapabilityService] backed by `device_info_plus`, the kit's
/// [LocalNotificationService], and the `flutter_notification_kit/oem_settings`
/// platform channel implemented by the host app's Android activity.
class DefaultDeviceCapabilityService implements DeviceCapabilityService {
  /// Creates the capability service.
  ///
  /// [notifications] supplies permission and exact-alarm state.
  /// [deviceInfoProvider] defaults to reading `device_info_plus`.
  /// [channel] is injectable for contract tests. [capabilityBox], when
  /// supplied, persists the exact-alarm fallback record across process
  /// restarts; the application owns the box lifecycle and calls
  /// `Hive.init` itself, matching the other Hive-backed kit stores.
  DefaultDeviceCapabilityService({
    required LocalNotificationService notifications,
    DeviceInfoProvider? deviceInfoProvider,
    MethodChannel channel = const MethodChannel(
      'flutter_notification_kit/oem_settings',
    ),
    NotificationLogger logger = const NoopNotificationLogger(),
    Box<String>? capabilityBox,
  }) : _notifications = notifications,
       _deviceInfoProvider = deviceInfoProvider ?? _pluginDeviceInfo,
       _channel = channel,
       _logger = logger,
       _capabilityBox = capabilityBox,
       _exactAlarmFallbackUsed = _parseStoredFallback(
         capabilityBox?.get(exactAlarmFallbackStorageKey),
       );

  /// Method channel the host activity implements for OEM settings.
  static const String channelName = 'flutter_notification_kit/oem_settings';

  /// Key holding the persisted exact-alarm fallback record ('true'/'false').
  static const String exactAlarmFallbackStorageKey =
      'exact_alarm_fallback_used';

  final LocalNotificationService _notifications;
  final DeviceInfoProvider _deviceInfoProvider;
  final MethodChannel _channel;
  final NotificationLogger _logger;
  final Box<String>? _capabilityBox;

  List<OemDeepLinkAttempt> _lastDeepLinkAttempts = const <OemDeepLinkAttempt>[];

  bool? _exactAlarmFallbackUsed;

  static bool? _parseStoredFallback(String? raw) => switch (raw) {
    'true' => true,
    'false' => false,
    _ => null,
  };

  @override
  void recordExactAlarmFallbackUsed(bool used) {
    _exactAlarmFallbackUsed = (_exactAlarmFallbackUsed ?? false) || used;
    final box = _capabilityBox;
    if (box != null) {
      unawaited(
        box.put(
          exactAlarmFallbackStorageKey,
          _exactAlarmFallbackUsed.toString(),
        ),
      );
    }
  }

  /// Attempts recorded by the most recent [openReliabilitySettings] call.
  List<OemDeepLinkAttempt> get lastDeepLinkAttempts =>
      List<OemDeepLinkAttempt>.unmodifiable(_lastDeepLinkAttempts);

  static Future<DeviceCapabilityInfo> _pluginDeviceInfo() async {
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      return DeviceCapabilityInfo(
        brand: info.brand,
        manufacturer: info.manufacturer,
        model: info.model,
        sdkInt: info.version.sdkInt,
      );
    } catch (_) {
      return const DeviceCapabilityInfo.unknown();
    }
  }

  Future<DeviceCapabilityInfo> _info() async {
    try {
      return await _deviceInfoProvider();
    } catch (error) {
      _logger.warning('Could not read device info; using unknown.', error);
      return const DeviceCapabilityInfo.unknown();
    }
  }

  Future<bool?> _batteryOptimizationIgnored() async {
    try {
      return await _channel.invokeMethod<bool>(
        'isIgnoringBatteryOptimizations',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      _logger.warning('Could not query battery optimization state.', error);
      return null;
    }
  }

  @override
  Future<DeviceHealthSnapshot> snapshot() async {
    // The four platform queries are independent: start them all, then
    // await the results together instead of paying them sequentially.
    final infoFuture = _info();
    final permissionFuture = _notifications.permissionStatus();
    final batteryFuture = _batteryOptimizationIgnored();
    final exactFuture = _notifications.canScheduleExactNotifications();
    final info = await infoFuture;
    return DeviceHealthSnapshot(
      brand: detectDeviceBrand(
        brand: info.brand,
        manufacturer: info.manufacturer,
      ),
      manufacturer: info.manufacturer,
      model: info.model,
      sdkInt: info.sdkInt,
      notificationPermission: await permissionFuture,
      batteryOptimizationIgnored: await batteryFuture,
      exactAlarmsAllowed: await exactFuture,
      exactAlarmFallbackUsed: _exactAlarmFallbackUsed,
      deepLinkAttempts: lastDeepLinkAttempts,
      schedulingEnabled: _notifications.schedulingEnabled,
    );
  }

  @override
  Future<List<OemDeepLinkAttempt>> openReliabilitySettings() async {
    final info = await _info();
    final brand = detectDeviceBrand(
      brand: info.brand,
      manufacturer: info.manufacturer,
    );
    return _attemptSettings(
      method: 'openReliabilitySettings',
      arguments: <String, Object?>{'brand': brand.name},
      fallbackStep: 'app_info',
      fallbackTarget: 'android.settings.APPLICATION_DETAILS_SETTINGS',
    );
  }

  /// Shared attempt runner for both settings entry points: invoke the
  /// channel [method], record and log the returned attempts, and turn
  /// an unavailable or failing channel into one synthesized failed
  /// attempt describing [fallbackStep] and [fallbackTarget].
  Future<List<OemDeepLinkAttempt>> _attemptSettings({
    required String method,
    required Map<String, Object?> arguments,
    required String fallbackStep,
    required String fallbackTarget,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        method,
        arguments,
      );
      final attempts = _parseAttempts(result?['attempts']);
      _lastDeepLinkAttempts = attempts;
      _logFailedAttempts(attempts);
      return attempts;
    } on MissingPluginException {
      final attempts = <OemDeepLinkAttempt>[
        _synthesizedFailure(
          step: fallbackStep,
          target: fallbackTarget,
          error: 'platform channel unavailable',
        ),
      ];
      _lastDeepLinkAttempts = attempts;
      _logger.warning(
        'OEM settings channel unavailable; no settings page opened.',
      );
      return attempts;
    } on PlatformException catch (error) {
      final attempts = <OemDeepLinkAttempt>[
        _synthesizedFailure(
          step: fallbackStep,
          target: fallbackTarget,
          error: error.message ?? error.code,
        ),
      ];
      _lastDeepLinkAttempts = attempts;
      _logger.warning('Reliability deep-link channel failed.', error);
      return attempts;
    }
  }

  @override
  Future<List<OemDeepLinkAttempt>> openSettings(
    OemSettingsDestination destination,
  ) async {
    final info = await _info();
    final brand = detectDeviceBrand(
      brand: info.brand,
      manufacturer: info.manufacturer,
    );
    final step = switch (destination) {
      OemSettingsDestination.oemAutostart => 'oem_component',
      OemSettingsDestination.batteryOptimization =>
        'battery_optimization_settings',
      OemSettingsDestination.appInfo => 'app_info',
    };
    final target = switch (destination) {
      OemSettingsDestination.oemAutostart => '',
      OemSettingsDestination.batteryOptimization =>
        'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
      OemSettingsDestination.appInfo =>
        'android.settings.APPLICATION_DETAILS_SETTINGS',
    };
    return _attemptSettings(
      method: 'openOemSettingsDestination',
      arguments: <String, Object?>{
        'brand': brand.name,
        'destination': destination.name,
      },
      fallbackStep: step,
      fallbackTarget: target,
    );
  }

  OemDeepLinkAttempt _synthesizedFailure({
    required String step,
    required String target,
    required String error,
  }) {
    return OemDeepLinkAttempt(
      step: step,
      target: target,
      resolved: false,
      launched: false,
      error: error,
    );
  }

  void _logFailedAttempts(List<OemDeepLinkAttempt> attempts) {
    for (final attempt in attempts) {
      if (!attempt.launched) {
        _logger.warning(
          'Reliability deep-link attempt did not launch: '
          '${attempt.step} -> ${attempt.target}',
          attempt.error,
        );
      }
    }
  }

  List<OemDeepLinkAttempt> _parseAttempts(Object? raw) {
    if (raw is! List) {
      return <OemDeepLinkAttempt>[];
    }
    return <OemDeepLinkAttempt>[
      for (final item in raw)
        if (item is Map)
          OemDeepLinkAttempt(
            step: item['step'] as String? ?? '',
            target: item['target'] as String? ?? '',
            resolved: item['resolved'] == true,
            launched: item['launched'] == true,
            error: item['error'] as String?,
          ),
    ];
  }
}
