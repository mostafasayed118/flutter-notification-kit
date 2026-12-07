import '../models/app_notification.dart';

/// Reads, caches and updates the notifications of the signed in account.
abstract interface class NotificationRepository {
  /// Returns notifications from the backend, falling back to the cache.
  Future<List<AppNotification>> getNotifications();

  /// Marks one notification as read.
  Future<void> markAsRead(String id);

  /// Returns the number of unread cached notifications.
  Future<int> getUnreadCount();

  /// Removes every cached notification, for example on sign out.
  Future<void> clear();
}
