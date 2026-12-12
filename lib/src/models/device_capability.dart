import 'package:equatable/equatable.dart';

import 'device_brand.dart';
import 'notification_permission_status.dart';

/// One targeted reliability-settings destination.
///
/// Unlike the full fallthrough chain, each destination is attempted on its
/// own (the battery destination falls back to App Info only when the
/// battery-settings page cannot be opened), so per-item health-screen
/// buttons open the page they label.
enum OemSettingsDestination {
  /// OEM autostart screen when the brand has one (Samsung: the official
  /// Never-sleeping-apps deeplink). Brands without a component record a
  /// failed attempt and launch nothing.
  oemAutostart,

  /// System battery-optimization settings list
  /// (`ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`).
  batteryOptimization,

  /// App Info page for this app
  /// (`ACTION_APPLICATION_DETAILS_SETTINGS`).
  appInfo,
}

/// Raw device identity strings as reported by the platform.
///
/// Kept separate from [DeviceBrand] detection so the raw values stay
/// visible when detection falls back to [DeviceBrand.other].
class DeviceCapabilityInfo extends Equatable {
  /// Creates raw device identity info.
  const DeviceCapabilityInfo({
    required this.brand,
    required this.manufacturer,
    required this.model,
    required this.sdkInt,
  });

  /// Unknown identity, used when the platform reports nothing readable.
  const DeviceCapabilityInfo.unknown()
    : brand = '',
      manufacturer = '',
      model = '',
      sdkInt = null;

  /// Platform-reported brand string (for example `samsung`).
  final String brand;

  /// Platform-reported manufacturer string (for example `Samsung`).
  final String manufacturer;

  /// Platform-reported model string (for example `SM-G991B`).
  final String model;

  /// Android SDK level, or null when unknown / not Android.
  final int? sdkInt;

  @override
  List<Object?> get props => <Object?>[brand, manufacturer, model, sdkInt];
}

/// One recorded attempt to open a reliability settings page.
///
/// Attempts are the authoritative record of OEM deep-link fallthrough:
/// the health-check UI renders them, logs are secondary. A failed OEM
/// component attempt (unresolved or throwing) is recorded with
/// `launched == false` and must never block the fallback chain.
class OemDeepLinkAttempt extends Equatable {
  /// Creates one deep-link attempt record.
  const OemDeepLinkAttempt({
    required this.step,
    required this.target,
    required this.resolved,
    required this.launched,
    this.error,
  });

  /// Which step was attempted: `oem_component`, `samsung_deeplink`,
  /// `battery_optimization_settings`, or `app_info`.
  final String step;

  /// What was targeted: a component (`package/class` or the Samsung
  /// action) or an intent action name.
  final String target;

  /// Whether `resolveActivity()` found a handler before launch.
  final bool resolved;

  /// Whether the settings page was actually opened.
  final bool launched;

  /// Failure detail when the attempt did not launch, else null.
  final String? error;

  @override
  List<Object?> get props => <Object?>[step, target, resolved, launched, error];
}

/// A point-in-time view of everything the health check can query honestly.
///
/// There is no autostart-state API on any OEM, so no such field exists:
/// the honest signals are [batteryOptimizationIgnored],
/// [exactAlarmsAllowed], [notificationPermission], the recorded exact-alarm
/// fallback ([exactAlarmFallbackUsed]), and outcome monitoring (the
/// missed-reminder detector). A null [batteryOptimizationIgnored] means the
/// state could not be queried on this platform/build, not that it is off.
class DeviceHealthSnapshot extends Equatable {
  /// Creates a health snapshot.
  const DeviceHealthSnapshot({
    required this.brand,
    required this.manufacturer,
    required this.model,
    required this.sdkInt,
    required this.notificationPermission,
    required this.batteryOptimizationIgnored,
    required this.exactAlarmsAllowed,
    required this.exactAlarmFallbackUsed,
    required this.deepLinkAttempts,
    this.schedulingEnabled = true,
  });

  /// Detected brand family (see [detectDeviceBrand]).
  final DeviceBrand brand;

  /// Raw platform-reported manufacturer string.
  final String manufacturer;

  /// Raw platform-reported model string.
  final String model;

  /// Android SDK level, or null when unknown / not Android.
  final int? sdkInt;

  /// Current notification permission status (read without prompting).
  final NotificationPermissionStatus notificationPermission;

  /// `PowerManager.isIgnoringBatteryOptimizations()` result, or null
  /// when it could not be queried.
  final bool? batteryOptimizationIgnored;

  /// Whether exact alarms are currently allowed on this device.
  final bool exactAlarmsAllowed;

  /// Whether a recorded rolling-window scheduling call fell back to
  /// inexact scheduling because exact alarms were denied.
  ///
  /// `true` means at least one recorded call used the inexact fallback;
  /// `false` means a call was recorded and did not fall back; `null` means
  /// no call has been recorded yet (unknown, NOT "fallback never used").
  /// Hosts record outcomes via
  /// `DeviceCapabilityService.recordExactAlarmFallbackUsed`, for example
  /// from the rolling scheduler's `onExactAlarmFallbackUsed` callback.
  final bool? exactAlarmFallbackUsed;

  /// Recorded deep-link attempts from the most recent settings-opening
  /// call (`openReliabilitySettings()` or `openSettings()`, empty until
  /// one is made).
  final List<OemDeepLinkAttempt> deepLinkAttempts;

  /// Whether scheduling is enabled in the kit config.
  ///
  /// False means the host opted out (`schedulingEnabled: false`), which
  /// is distinct from exact alarms being denied: [exactAlarmsAllowed]
  /// reads false in both cases, so surfaces must use this field to say
  /// scheduling is disabled instead of blaming permission.
  final bool schedulingEnabled;

  @override
  List<Object?> get props => <Object?>[
    brand,
    manufacturer,
    model,
    sdkInt,
    notificationPermission,
    batteryOptimizationIgnored,
    exactAlarmsAllowed,
    exactAlarmFallbackUsed,
    deepLinkAttempts,
    schedulingEnabled,
  ];
}
