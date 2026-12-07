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

  final Box<String> _box;
  final NotificationLogger _logger;

  @override
  Future<List<AppNotification>> readAll() async {
    final result = <AppNotification>[];
    for (final raw in _box.values) {
      final notification = _decode(raw);
      if (notification != null) {
        result.add(notification);
      }
    }
    result.sort(
      (AppNotification a, AppNotification b) =>
          b.createdAt.compareTo(a.createdAt),
    );
    return result;
  }

  @override
  Future<void> writeAll(List<AppNotification> notifications) async {
    await _box.clear();
    await _box.putAll(<String, String>{
      for (final notification in notifications)
        notification.id: jsonEncode(notification.toJson()),
    });
  }

  @override
  Future<void> markAsRead(String id) async {
    final raw = _box.get(id);
    if (raw == null) {
      return;
    }
    final notification = _decode(raw);
    if (notification == null) {
      return;
    }
    await _box.put(
      id,
      jsonEncode(notification.copyWith(isRead: true).toJson()),
    );
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }

  AppNotification? _decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map) {
        throw const FormatException('Cached notification is not an object.');
      }
      return AppNotification.fromJson(Map<String, Object?>.from(json));
    } catch (error) {
      _logger.warning('Skipping corrupt cached notification.', error);
      return null;
    }
  }
}
