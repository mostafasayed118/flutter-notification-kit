import '../../models/app_notification.dart';

/// Fetches notifications from the backend or a mock implementation.
abstract interface class NotificationRemoteDataSource {
  /// Returns the current notifications of the signed in account.
  Future<List<AppNotification>> fetchNotifications();
}
