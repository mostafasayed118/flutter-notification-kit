/// Base exception thrown by the notification kit.
class NotificationKitException implements Exception {
  /// Creates an exception with a human readable [message].
  const NotificationKitException(this.message);

  /// Description of the failure.
  final String message;

  @override
  String toString() => 'NotificationKitException: $message';
}

/// Thrown when notifications cannot be fetched from the remote source.
class NotificationFetchException extends NotificationKitException {
  /// Creates a fetch exception.
  const NotificationFetchException(super.message);
}

/// Thrown when the platform pending notification limit is reached.
class NotificationScheduleLimitException extends NotificationKitException {
  /// Creates a schedule limit exception.
  const NotificationScheduleLimitException(super.message);
}
