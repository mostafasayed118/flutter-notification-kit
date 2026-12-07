import '../models/app_notification.dart';
import '../models/notification_link.dart';
import 'notification_logger.dart';

/// Resolves the deep link of a notification without ever guessing a route.
///
/// A link is returned only when the notification type is known and its
/// payload contains a valid absolute route. Unknown types and empty payloads
/// produce no link, so the UI can render the notification without navigation.
class NotificationLinkResolver {
  /// Creates a resolver for the provided [knownTypes].
  const NotificationLinkResolver({
    required this.knownTypes,
    this.logger = const NoopNotificationLogger(),
  });

  /// Types the application knows how to render and link.
  final Set<String> knownTypes;

  /// Logger used for unknown types and malformed payloads.
  final NotificationLogger logger;

  /// Returns the link for [notification], or null when there is none.
  NotificationLink? resolve(AppNotification notification) {
    if (!knownTypes.contains(notification.type)) {
      logger.warning('Unknown notification type: ${notification.type}');
      return null;
    }
    return NotificationLink.tryParse(notification.payload, logger: logger);
  }
}
