import 'package:equatable/equatable.dart';

import 'app_notification.dart';

/// How often a scheduled notification repeats.
enum NotificationRepeat { none, daily, weekly }

/// A notification requested at a wall clock time in the configured time zone.
class ScheduledAppNotification extends Equatable {
  /// Creates a scheduled notification request.
  const ScheduledAppNotification({
    required this.notification,
    required this.scheduledAt,
    this.repeat = NotificationRepeat.none,
  });

  /// Notification content and identity.
  final AppNotification notification;

  /// Wall clock time interpreted in the configured kit time zone.
  final DateTime scheduledAt;

  /// Repeat rule applied to [scheduledAt].
  final NotificationRepeat repeat;

  @override
  List<Object?> get props => <Object?>[notification, scheduledAt, repeat];
}
