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
  ///
  /// [statusCode] is the HTTP status when the failure came from a response.
  /// A missing status means a network or transport failure.
  const NotificationFetchException(super.message, {this.statusCode});

  /// HTTP status code of the failed response, when one was received.
  final int? statusCode;
}

/// Thrown when the platform pending notification limit is reached.
class NotificationScheduleLimitException extends NotificationKitException {
  /// Creates a schedule limit exception.
  const NotificationScheduleLimitException(super.message);
}
