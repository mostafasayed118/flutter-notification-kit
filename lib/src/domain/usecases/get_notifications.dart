import '../notification_repository.dart';
import '../../models/app_notification.dart';

/// Loads the notification list.
class GetNotifications {
  /// Creates the use case.
  const GetNotifications(this._repository);

  final NotificationRepository _repository;

  /// Runs the use case.
  Future<List<AppNotification>> call() => _repository.getNotifications();
}
