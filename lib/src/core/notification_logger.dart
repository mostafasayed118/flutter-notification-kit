import 'package:flutter/foundation.dart';

/// Logging seam used by the kit so applications can route messages.
abstract interface class NotificationLogger {
  /// Logs a diagnostic message.
  void debug(String message);

  /// Logs a warning, optionally with the triggering error.
  void warning(String message, [Object? error]);
}

/// Writes kit messages through [debugPrint].
class DebugNotificationLogger implements NotificationLogger {
  /// Creates a debug logger.
  const DebugNotificationLogger();

  @override
  void debug(String message) {
    debugPrint('[flutter_notification_kit] $message');
  }

  @override
  void warning(String message, [Object? error]) {
    final suffix = error == null ? '' : ' ($error)';
    debugPrint('[flutter_notification_kit] WARNING: $message$suffix');
  }
}

/// Discards all kit messages.
class NoopNotificationLogger implements NotificationLogger {
  /// Creates a no op logger.
  const NoopNotificationLogger();

  @override
  void debug(String message) {}

  @override
  void warning(String message, [Object? error]) {}
}
