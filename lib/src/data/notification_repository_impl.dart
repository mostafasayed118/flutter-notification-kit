import '../core/notification_logger.dart';
import '../data/datasources/notification_local_data_source.dart';
import '../data/datasources/notification_remote_data_source.dart';
import '../domain/notification_repository.dart';
import '../models/app_notification.dart';
import '../models/notification_fetch_result.dart';

/// Remote first repository that keeps a local cache for offline fallback.
class NotificationRepositoryImpl implements NotificationRepository {
  /// Creates a repository.
  NotificationRepositoryImpl({
    required NotificationRemoteDataSource remote,
    required NotificationLocalDataSource local,
    NotificationLogger logger = const NoopNotificationLogger(),
  }) : _remote = remote,
       _local = local,
       _logger = logger;

  final NotificationRemoteDataSource _remote;
  final NotificationLocalDataSource _local;
  final NotificationLogger _logger;

  @override
  Future<NotificationFetchResult> getNotifications() async {
    List<AppNotification> remoteItems;
    try {
      remoteItems = await _remote.fetchNotifications();
    } catch (error) {
      _logger.warning(
        'Remote notifications failed. Falling back to the local cache.',
        error,
      );
      final cached = await _local.readAll();
      if (cached.isEmpty) {
        rethrow;
      }
      return NotificationFetchResult(notifications: cached, isStale: true);
    }

    final readIds = <String>{};
    try {
      final cached = await _local.readAll();
      for (final item in cached) {
        if (item.isRead) {
          readIds.add(item.id);
        }
      }
    } catch (error) {
      _logger.warning('Reading the notification cache failed.', error);
    }

    final merged = <AppNotification>[
      for (final item in remoteItems)
        readIds.contains(item.id) && !item.isRead
            ? item.copyWith(isRead: true)
            : item,
    ];

    try {
      await _local.writeAll(merged);
    } catch (error) {
      _logger.warning('Writing the notification cache failed.', error);
    }

    return NotificationFetchResult(notifications: merged);
  }

  @override
  Future<void> markAsRead(String id) => _local.markAsRead(id);

  @override
  Future<int> getUnreadCount() async {
    final cached = await _local.readAll();
    return cached.where((AppNotification item) => !item.isRead).length;
  }

  @override
  Future<void> clear() => _local.clear();
}
