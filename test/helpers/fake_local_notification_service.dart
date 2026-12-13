import 'dart:async';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// Configurable [LocalNotificationService] fake for scheduler and
/// capability tests. Successful schedules add their id to [pendingIds],
/// mirroring the platform.
class FakeLocalNotificationService implements LocalNotificationService {
  FakeLocalNotificationService({
    this.permission = NotificationPermissionStatus.granted,
    this.exactAllowed = true,
    this.schedulingEnabledValue = true,
  });

  bool schedulingEnabledValue;

  NotificationPermissionStatus permission;
  bool exactAllowed;

  /// When true, exact attempts throw the exact-alarm kit error.
  bool exactDenied = false;

  /// When non-null, every schedule attempt throws this error.
  Object? scheduleFailure;

  final List<int> pendingIds = <int>[];
  final List<({ScheduledAppNotification scheduled, bool requireExactAlarm})>
  scheduleCalls =
      <({ScheduledAppNotification scheduled, bool requireExactAlarm})>[];

  final StreamController<NotificationLink> _links =
      StreamController<NotificationLink>.broadcast();

  @override
  bool get schedulingEnabled => schedulingEnabledValue;

  @override
  bool get isInitialized => true;

  @override
  Stream<NotificationLink> get links => _links.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationLink?> initialLink() async => null;

  @override
  Future<void> show(AppNotification notification, {int? badgeNumber}) async {}

  @override
  Future<void> schedule(
    ScheduledAppNotification scheduled, {
    bool requireExactAlarm = true,
  }) async {
    scheduleCalls.add((
      scheduled: scheduled,
      requireExactAlarm: requireExactAlarm,
    ));
    if (requireExactAlarm && exactDenied) {
      throw const NotificationKitException(
        'Exact alarms are not permitted on this device. Request the exact '
        'alarm permission before scheduling.',
      );
    }
    final failure = scheduleFailure;
    if (failure != null) {
      throw failure;
    }
    pendingIds.add(scheduled.notification.notificationId);
  }

  @override
  Future<void> cancel(int notificationId) async {
    pendingIds.remove(notificationId);
  }

  @override
  Future<void> cancelAll() async {
    pendingIds.clear();
  }

  @override
  Future<List<int>> pendingNotificationIds() async => List<int>.of(pendingIds);

  @override
  Future<NotificationPermissionStatus> permissionStatus() async => permission;

  @override
  Future<NotificationPermissionStatus> requestPermission() async => permission;

  @override
  Future<bool> openNotificationSettings() async => true;

  @override
  Future<bool> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<bool> requestExactAlarmsPermission() async => exactAllowed;

  @override
  Future<void> dispose() async {
    await _links.close();
  }
}
