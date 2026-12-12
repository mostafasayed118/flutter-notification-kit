import 'package:bloc/bloc.dart';

import '../../core/notification_kit_exception.dart';
import '../../core/notification_logger.dart';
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
    NotificationLogger logger = const NoopNotificationLogger(),
  }) : _getNotifications = getNotifications,
       _markAsRead = markAsRead,
       _logger = logger,
       super(const NotificationsInitial());

  final GetNotifications _getNotifications;
  final MarkAsRead _markAsRead;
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
        unreadCount: updated
            .where((AppNotification item) => !item.isRead)
            .length,
        isStale: latest.isStale,
      ),
    );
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
