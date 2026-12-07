import 'package:flutter_notification_kit/flutter_notification_kit.dart';

AppNotification buildNotification({
  String id = '1',
  String title = 'Title',
  String body = 'Body',
  String type = 'system',
  String? relatedId,
  bool isRead = false,
  DateTime? createdAt,
  String? payload,
}) {
  return AppNotification(
    id: id,
    title: title,
    body: body,
    type: type,
    relatedId: relatedId,
    isRead: isRead,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 8),
    payload: payload,
  );
}
