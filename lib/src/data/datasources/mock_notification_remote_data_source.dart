import '../../core/notification_kit_exception.dart';
import '../../models/app_notification.dart';
import 'notification_remote_data_source.dart';

/// In memory remote source for demos and tests, used before the backend exists.
class MockNotificationRemoteDataSource implements NotificationRemoteDataSource {
  /// Creates a mock remote source.
  ///
  /// [failuresBeforeSuccess] makes the first calls fail, which lets the UI and
  /// the repository exercise their retry and cache fallback paths.
  MockNotificationRemoteDataSource({
    List<AppNotification>? notifications,
    this.delay = Duration.zero,
    int failuresBeforeSuccess = 0,
  }) : _notifications = List<AppNotification>.unmodifiable(
         notifications ?? const <AppNotification>[],
       ),
       _remainingFailures = failuresBeforeSuccess;

  /// Artificial network delay.
  final Duration delay;

  final List<AppNotification> _notifications;
  int _remainingFailures;

  @override
  Future<List<AppNotification>> fetchNotifications() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (_remainingFailures > 0) {
      _remainingFailures--;
      throw const NotificationFetchException('Mock network failure.');
    }
    return List<AppNotification>.unmodifiable(_notifications);
  }
}
