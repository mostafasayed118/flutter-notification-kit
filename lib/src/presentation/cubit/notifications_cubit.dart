import 'package:bloc/bloc.dart';

import '../../core/notification_kit_exception.dart';
import '../../core/notification_logger.dart';
import '../../domain/usecases/clear_notifications.dart';
import '../../domain/usecases/get_notifications.dart';
import '../../domain/usecases/mark_as_read.dart';
import '../../models/app_notification.dart';
import 'notifications_state.dart';

/// Loads the notification list and keeps its read state up to date.
class NotificationsCubit extends Cubit<NotificationsState> {
  /// Creates the cubit.
  NotificationsCubit({
    required GetNotifications getNotifications,
    required MarkAsRead markAsRead,
    required ClearNotifications clearNotifications,
    NotificationLogger logger = const NoopNotificationLogger(),
  }) : _getNotifications = getNotifications,
       _markAsRead = markAsRead,
       _clearNotifications = clearNotifications,
       _logger = logger,
       super(const NotificationsInitial());

  final GetNotifications _getNotifications;
  final MarkAsRead _markAsRead;
  final ClearNotifications _clearNotifications;
  final NotificationLogger _logger;
  int _loadSequence = 0;

  /// Loads notifications and emits loading, loaded, empty or error.
  Future<void> load() async {
    final sequence = ++_loadSequence;
    emit(const NotificationsLoading());
    try {
      final result = await _getNotifications();
      final notifications = result.notifications;
      if (isClosed || sequence != _loadSequence) {
        return;
      }
      if (notifications.isEmpty) {
        emit(const NotificationsEmpty());
        return;
      }
      emit(
        NotificationsLoaded(
          notifications: List<AppNotification>.unmodifiable(notifications),
          unreadCount: notifications
              .where((AppNotification item) => !item.isRead)
              .length,
          isStale: result.isStale,
        ),
      );
    } catch (error) {
      _logger.warning('Loading notifications failed.', error);
      if (isClosed || sequence != _loadSequence) {
        return;
      }
      emit(NotificationsError(_messageFor(error)));
    }
  }

  /// Marks one notification as read and updates the loaded state.
  Future<void> markAsRead(String id) async {
    final current = state;
    if (current is! NotificationsLoaded) {
      return;
    }
    final isUnread = current.notifications.any(
      (AppNotification item) => item.id == id && !item.isRead,
    );
    if (!isUnread) {
      return;
    }

    try {
      await _markAsRead(id);
    } catch (error) {
      _logger.warning('Marking notification $id as read failed.', error);
      if (isClosed) {
        return;
      }
      final latest = state;
      if (latest is! NotificationsLoaded) {
        return;
      }
      emit(
        NotificationsMarkAsReadFailed(
          id: id,
          message: _markAsReadMessageFor(error),
          notifications: latest.notifications,
          unreadCount: latest.unreadCount,
          isStale: latest.isStale,
        ),
      );
      return;
    }

    final latest = state;
    if (isClosed || latest is! NotificationsLoaded) {
      return;
    }

    final updated = <AppNotification>[
      for (final item in latest.notifications)
        item.id == id && !item.isRead ? item.copyWith(isRead: true) : item,
    ];
    emit(
      NotificationsLoaded(
        notifications: List<AppNotification>.unmodifiable(updated),
        unreadCount: latest.unreadCount > 0 ? latest.unreadCount - 1 : 0,
        isStale: latest.isStale,
      ),
    );
  }

  /// Clears every cached notification and resets to the initial state,
  /// for example when the signed-in account signs out.
  ///
  /// The unread count returns to zero with the reset, a second call is
  /// safe, and a load already in flight is discarded instead of emitting
  /// the previous account's notifications again. Cancelling scheduled
  /// local notifications and clearing shade entries stays with the
  /// `LocalNotificationService` (`cancelAll`); callers signing out should
  /// run both, as the example app's logout action does.
  Future<void> clearForLogout() async {
    _loadSequence++;
    try {
      await _clearNotifications();
    } catch (error) {
      _logger.warning('Clearing notifications on logout failed.', error);
    }
    if (!isClosed) {
      emit(const NotificationsInitial());
    }
  }

  String _messageFor(Object error) {
    if (error is NotificationKitException) {
      return error.message;
    }
    return 'Could not load notifications.';
  }

  String _markAsReadMessageFor(Object error) {
    if (error is NotificationKitException) {
      return error.message;
    }
    return 'Could not mark the notification as read.';
  }
}
