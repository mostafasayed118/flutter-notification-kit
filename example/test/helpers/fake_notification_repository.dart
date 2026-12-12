import 'dart:async';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';

class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository({
    this.unreadCount = 0,
    List<AppNotification>? notifications,
  }) : _notifications = notifications ?? <AppNotification>[];

  int unreadCount;
  List<AppNotification> _notifications;
  int clearCalls = 0;
  int getNotificationsCalls = 0;
  bool stale = false;
  Object? fetchError;
  Object? markAsReadError;
  Completer<List<AppNotification>>? pendingFetch;
  final List<String> markedRead = <String>[];

  set notifications(List<AppNotification> value) => _notifications = value;

  @override
  Future<NotificationFetchResult> getNotifications() async {
    getNotificationsCalls++;
    final pending = pendingFetch;
    if (pending != null) {
      await pending.future;
    }
    final error = fetchError;
    if (error != null) {
      throw error;
    }
    return NotificationFetchResult(
      notifications: _notifications,
      isStale: stale,
    );
  }

  @override
  Future<int> getUnreadCount() async => unreadCount;

  @override
  Future<void> markAsRead(String id) async {
    markedRead.add(id);
    final error = markAsReadError;
    if (error != null) {
      throw error;
    }
    _notifications = <AppNotification>[
      for (final item in _notifications)
        item.id == id ? item.copyWith(isRead: true) : item,
    ];
    if (unreadCount > 0) {
      unreadCount--;
    }
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    unreadCount = 0;
    _notifications = <AppNotification>[];
  }
}
