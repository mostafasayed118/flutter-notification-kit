import '../models/notification_fetch_result.dart';

/// Reads, caches and updates the notifications of the signed in account.
abstract interface class NotificationRepository {
  /// Returns notifications from the backend, falling back to the cache.
  ///
  /// The result is marked stale when the backend failed and the cache served
  /// the data.
  Future<NotificationFetchResult> getNotifications();

  /// Marks one notification as read.
  Future<void> markAsRead(String id);

  /// Returns the number of unread cached notifications.
  Future<int> getUnreadCount();

  /// Removes every cached notification, for example on sign out.
  Future<void> clear();
}
