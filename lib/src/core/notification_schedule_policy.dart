/// Guards the platform limits applied to pending local notifications.
class NotificationSchedulePolicy {
  /// Creates a schedule policy.
  ///
  /// [maxPendingIOS] defaults to the iOS limit of 64 pending notifications.
  /// Throws an [ArgumentError] when the limit is not positive.
  NotificationSchedulePolicy({this.maxPendingIOS = 64}) {
    if (maxPendingIOS <= 0) {
      throw ArgumentError.value(
        maxPendingIOS,
        'maxPendingIOS',
        'The limit must be positive.',
      );
    }
  }

  /// Maximum number of pending notifications iOS keeps.
  final int maxPendingIOS;

  /// Whether another notification can be scheduled on the current platform.
  bool canSchedule({required bool isIOS, required int pendingCount}) {
    if (!isIOS) {
      return true;
    }
    return pendingCount < maxPendingIOS;
  }
}
