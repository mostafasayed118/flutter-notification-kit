import 'package:equatable/equatable.dart';

import '../../models/app_notification.dart';

/// Base state of the notifications cubit.
sealed class NotificationsState extends Equatable {
  const NotificationsState();

  @override
  List<Object?> get props => const <Object?>[];
}

/// The cubit has not loaded anything yet.
final class NotificationsInitial extends NotificationsState {
  /// Creates the initial state.
  const NotificationsInitial();
}

/// Notifications are loading.
final class NotificationsLoading extends NotificationsState {
  /// Creates the loading state.
  const NotificationsLoading();
}

/// Loading finished and the account has no notifications.
final class NotificationsEmpty extends NotificationsState {
  /// Creates the empty state.
  const NotificationsEmpty();
}

/// Notifications are available.
final class NotificationsLoaded extends NotificationsState {
  /// Creates the loaded state.
  const NotificationsLoaded({
    required this.notifications,
    required this.unreadCount,
    this.isStale = false,
  });

  /// Current notification list.
  final List<AppNotification> notifications;

  /// Number of unread notifications in [notifications].
  final int unreadCount;

  /// Whether [notifications] came from the cache after a remote failure.
  final bool isStale;

  @override
  List<Object?> get props => <Object?>[notifications, unreadCount, isStale];
}

/// Loading notifications failed.
final class NotificationsError extends NotificationsState {
  /// Creates the error state.
  const NotificationsError(this.message);

  /// Human readable failure message.
  final String message;

  @override
  List<Object?> get props => <Object?>[message];
}
