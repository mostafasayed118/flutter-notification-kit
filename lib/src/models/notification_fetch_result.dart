import 'package:equatable/equatable.dart';

import 'app_notification.dart';

/// Result of loading the notification list.
///
/// [isStale] is true when the remote source failed and the repository served
/// the local cache instead. A fresh remote read always sets it to false.
class NotificationFetchResult extends Equatable {
  /// Creates a fetch result.
  const NotificationFetchResult({
    required this.notifications,
    this.isStale = false,
  });

  /// Notifications returned by the load.
  final List<AppNotification> notifications;

  /// Whether [notifications] came from the local cache after a remote failure.
  final bool isStale;

  @override
  List<Object?> get props => <Object?>[notifications, isStale];
}
