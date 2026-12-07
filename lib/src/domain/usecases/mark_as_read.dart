import '../notification_repository.dart';

/// Marks one notification as read.
class MarkAsRead {
  /// Creates the use case.
  const MarkAsRead(this._repository);

  final NotificationRepository _repository;

  /// Runs the use case.
  Future<void> call(String id) => _repository.markAsRead(id);
}
