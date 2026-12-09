import 'dart:convert';

import 'package:hive_ce/hive.dart';

import '../../core/notification_logger.dart';
import '../../models/app_notification.dart';

/// Stores the notification list on the device for offline fallback.
abstract interface class NotificationLocalDataSource {
  /// Reads cached notifications, newest first.
  Future<List<AppNotification>> readAll();

  /// Replaces the cache with [notifications].
  Future<void> writeAll(List<AppNotification> notifications);

  /// Marks one cached notification as read.
  Future<void> markAsRead(String id);

  /// Removes every cached notification.
  ///
  /// The Hive implementation clears the whole box, so give this data
  /// source a dedicated box that no other feature uses.
  Future<void> clear();
}

/// Hive CE implementation backed by a string box supplied by the application.
class HiveNotificationLocalDataSource implements NotificationLocalDataSource {
  /// Creates a Hive backed data source.
  ///
  /// The application owns the box lifecycle and calls `Hive.init` itself, so
  /// the kit never decides where or when storage is initialized.
  HiveNotificationLocalDataSource({
    required Box<String> box,
    NotificationLogger logger = const NoopNotificationLogger(),
  }) : _box = box,
       _logger = logger;

  /// Key that holds the whole cached notification list.
  static const String cacheKey = 'notifications';

  final Box<String> _box;
  final NotificationLogger _logger;

  static Object _redactedJsonError(Object error) {
    if (error is FormatException && error.source != null) {
      return FormatException('Invalid cached JSON at offset ${error.offset}.');
    }
    return error;
  }

  @override
  Future<List<AppNotification>> readAll() async {
    final raw = _box.get(cacheKey);
    if (raw == null) {
      return <AppNotification>[];
    }
    final result = <AppNotification>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('Cached notifications are not a list.');
      }
      for (final item in decoded) {
        try {
          if (item is! Map) {
            throw const FormatException(
              'Cached notification is not an object.',
            );
          }
          result.add(AppNotification.fromJson(Map<String, Object?>.from(item)));
        } catch (error) {
          _logger.warning('Skipping corrupt cached notification.', error);
        }
      }
    } catch (error) {
      _logger.warning(
        'Skipping corrupt notification cache.',
        _redactedJsonError(error),
      );
      return <AppNotification>[];
    }
    result.sort(
      (AppNotification a, AppNotification b) =>
          b.createdAt.compareTo(a.createdAt),
    );
    return result;
  }

  @override
  Future<void> writeAll(List<AppNotification> notifications) async {
    await _box.put(
      cacheKey,
      jsonEncode(<Object?>[
        for (final notification in notifications) notification.toJson(),
      ]),
    );
  }

  @override
  Future<void> markAsRead(String id) async {
    final raw = _box.get(cacheKey);
    if (raw == null) {
      return;
    }
    final notifications = await readAll();
    final index = notifications.indexWhere(
      (AppNotification item) => item.id == id,
    );
    if (index == -1) {
      return;
    }
    final updated = List<AppNotification>.of(notifications);
    updated[index] = updated[index].copyWith(isRead: true);
    await writeAll(updated);
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }
}
