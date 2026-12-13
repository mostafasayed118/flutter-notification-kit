import 'package:flutter/foundation.dart';

/// Guards the platform limits applied to pending local notifications.
///
/// Direct scheduling is exact by default: `schedule()` uses an exact
/// alarm and fails when an exact alarm cannot be granted (for example the
/// user denied the exact-alarm permission, or it was revoked). Callers may
/// explicitly opt into inexact scheduling with `requireExactAlarm: false`;
/// the rolling-window scheduler does so when exact alarms are not allowed,
/// and records that fallback instead of dropping the reminder silently.
class NotificationSchedulePolicy {
  /// Creates a schedule policy.
  ///
  /// [maxPendingIOS] defaults to the iOS limit of 64 pending notifications.
  /// Non-iOS platforms allow up to 500 pending alarms.
  /// Throws an [ArgumentError] when a limit is not positive.
  NotificationSchedulePolicy({
    this.maxPendingIOS = NotificationSchedulePolicy.defaultMaxPendingIOS,
  }) : _maxPendingAndroid =
           NotificationSchedulePolicy.defaultMaxPendingAndroid {
    _requirePositive(maxPendingIOS, 'maxPendingIOS');
  }

  /// Default iOS pending limit (platform maximum).
  static const int defaultMaxPendingIOS = 64;

  /// Default non-iOS pending limit.
  static const int defaultMaxPendingAndroid = 500;

  /// Creates a policy with test-only limits.
  ///
  /// The Android limit exists so tests can exercise the 500-alarm cap
  /// without creating 500 real pending alarms. This constructor is not
  /// part of the public API.
  @visibleForTesting
  NotificationSchedulePolicy.forTesting({
    int maxPendingIOS = NotificationSchedulePolicy.defaultMaxPendingIOS,
    int maxPendingAndroid = NotificationSchedulePolicy.defaultMaxPendingAndroid,
  }) : maxPendingIOS = maxPendingIOS,
       _maxPendingAndroid = maxPendingAndroid {
    _requirePositive(maxPendingIOS, 'maxPendingIOS');
    _requirePositive(maxPendingAndroid, 'maxPendingAndroid');
  }

  /// Maximum number of pending notifications iOS keeps.
  final int maxPendingIOS;

  final int _maxPendingAndroid;

  /// Whether another notification can be scheduled on the current platform.
  bool canSchedule({required bool isIOS, required int pendingCount}) {
    if (!isIOS) {
      return pendingCount < _maxPendingAndroid;
    }
    return pendingCount < maxPendingIOS;
  }

  static void _requirePositive(int value, String name) {
    if (value <= 0) {
      throw ArgumentError.value(value, name, 'The limit must be positive.');
    }
  }
}
