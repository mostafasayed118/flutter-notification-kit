import '../../models/notification_fetch_result.dart';
import '../notification_repository.dart';

/// Loads the notification list.
class GetNotifications {
  /// Creates the use case.
  const GetNotifications(this._repository);

  final NotificationRepository _repository;

  /// Runs the use case.
  Future<NotificationFetchResult> call() => _repository.getNotifications();
}
