import '../notification_repository.dart';

/// Returns the number of unread cached notifications.
class GetUnreadCount {
  /// Creates the use case.
  const GetUnreadCount(this._repository);

  final NotificationRepository _repository;

  /// Runs the use case.
  Future<int> call() => _repository.getUnreadCount();
}
