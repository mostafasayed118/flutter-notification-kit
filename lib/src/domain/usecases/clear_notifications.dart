import '../notification_repository.dart';

/// Removes every cached notification, for example on sign out.
class ClearNotifications {
  /// Creates the use case.
  const ClearNotifications(this._repository);

  final NotificationRepository _repository;

  /// Runs the use case.
  Future<void> call() => _repository.clear();
}
