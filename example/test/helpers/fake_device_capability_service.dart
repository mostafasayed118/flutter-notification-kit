import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// Configurable [DeviceCapabilityService] fake for the health-check tests.
///
/// The recorded exact-alarm fallback mirrors the real service: sticky once
/// `true`, null until first recorded.
class FakeDeviceCapabilityService implements DeviceCapabilityService {
  FakeDeviceCapabilityService({
    this.brand = DeviceBrand.xiaomi,
    this.manufacturer = 'Xiaomi',
    this.model = '2201117TG',
    this.sdkInt = 34,
    this.permission = NotificationPermissionStatus.granted,
    this.batteryIgnored = true,
    this.exactAllowed = true,
    this.schedulingEnabled = true,
    bool? fallbackUsed,
  }) : recordedFallback = fallbackUsed;

  DeviceBrand brand;
  String manufacturer;
  String model;
  int? sdkInt;
  NotificationPermissionStatus permission;
  bool? batteryIgnored;
  bool exactAllowed;
  bool schedulingEnabled;

  Object? snapshotError;
  Object? openError;
  List<OemDeepLinkAttempt> attempts = <OemDeepLinkAttempt>[];

  int snapshotCalls = 0;
  int openCalls = 0;
  bool? recordedFallback;
  final List<bool> recordedFallbackCalls = <bool>[];

  @override
  void recordExactAlarmFallbackUsed(bool used) {
    recordedFallbackCalls.add(used);
    recordedFallback = (recordedFallback ?? false) || used;
  }

  @override
  Future<DeviceHealthSnapshot> snapshot() async {
    snapshotCalls++;
    final error = snapshotError;
    if (error != null) {
      throw error;
    }
    return DeviceHealthSnapshot(
      brand: brand,
      manufacturer: manufacturer,
      model: model,
      sdkInt: sdkInt,
      notificationPermission: permission,
      batteryOptimizationIgnored: batteryIgnored,
      exactAlarmsAllowed: exactAllowed,
      exactAlarmFallbackUsed: recordedFallback,
      deepLinkAttempts: List<OemDeepLinkAttempt>.of(attempts),
      schedulingEnabled: schedulingEnabled,
    );
  }

  @override
  Future<List<OemDeepLinkAttempt>> openReliabilitySettings() async {
    openCalls++;
    final error = openError;
    if (error != null) {
      throw error;
    }
    return List<OemDeepLinkAttempt>.of(attempts);
  }

  final List<OemSettingsDestination> openedDestinations =
      <OemSettingsDestination>[];

  @override
  Future<List<OemDeepLinkAttempt>> openSettings(
    OemSettingsDestination destination,
  ) async {
    openedDestinations.add(destination);
    final error = openError;
    if (error != null) {
      throw error;
    }
    return List<OemDeepLinkAttempt>.of(attempts);
  }
}
