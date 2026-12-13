import 'dart:async';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';

class FakeLocalNotificationService implements LocalNotificationService {
  FakeLocalNotificationService({
    this.permission = NotificationPermissionStatus.granted,
    this.requestResult = NotificationPermissionStatus.granted,
  });

  final StreamController<NotificationLink> _links =
      StreamController<NotificationLink>.broadcast();

  NotificationPermissionStatus permission;
  NotificationPermissionStatus requestResult;
  NotificationLink? initial;
  bool openSettingsResult = true;
  bool exactAllowed = true;
  bool exactRequestResult = true;
  bool exactDenied = false;
  Object? initializeError;
  Object? showError;
  Object? scheduleError;
  Object? cancelError;

  int initializeCalls = 0;
  int requestCalls = 0;
  int openSettingsCalls = 0;
  int exactRequestCalls = 0;
  int cancelAllCalls = 0;
  int disposeCalls = 0;

  bool initialized = false;
  List<AppNotification> shown = <AppNotification>[];
  List<int?> badgeNumbers = <int?>[];
  List<ScheduledAppNotification> scheduled = <ScheduledAppNotification>[];
  List<bool> scheduleRequireExact = <bool>[];
  List<int> cancelled = <int>[];

  bool schedulingEnabledValue = true;

  @override
  bool get schedulingEnabled => schedulingEnabledValue;

  @override
  bool get isInitialized => initialized;

  @override
  Stream<NotificationLink> get links => _links.stream;

  @override
  Future<void> initialize() async {
    initializeCalls++;
    final error = initializeError;
    if (error != null) {
      throw error;
    }
    initialized = true;
  }

  @override
  Future<NotificationLink?> initialLink() async => initial;

  @override
  Future<void> show(AppNotification notification, {int? badgeNumber}) async {
    final error = showError;
    if (error != null) {
      throw error;
    }
    shown.add(notification);
    badgeNumbers.add(badgeNumber);
  }

  @override
  Future<void> schedule(
    ScheduledAppNotification scheduled, {
    bool requireExactAlarm = true,
  }) async {
    scheduleRequireExact.add(requireExactAlarm);
    if (requireExactAlarm && exactDenied) {
      throw const NotificationKitException(
        'Exact alarms are not permitted on this device. Request the exact '
        'alarm permission before scheduling.',
      );
    }
    final error = scheduleError;
    if (error != null) {
      throw error;
    }
    this.scheduled.add(scheduled);
  }

  @override
  Future<void> cancel(int notificationId) async {
    final error = cancelError;
    if (error != null) {
      throw error;
    }
    cancelled.add(notificationId);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<List<int>> pendingNotificationIds() async => <int>[];

  @override
  Future<NotificationPermissionStatus> permissionStatus() async => permission;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    permission = requestResult;
    return requestResult;
  }

  @override
  Future<bool> openNotificationSettings() async {
    openSettingsCalls++;
    return openSettingsResult;
  }

  @override
  Future<bool> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<bool> requestExactAlarmsPermission() async {
    exactRequestCalls++;
    return exactRequestResult;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await _links.close();
  }

  void emitLink(NotificationLink link) {
    _links.add(link);
  }
}
