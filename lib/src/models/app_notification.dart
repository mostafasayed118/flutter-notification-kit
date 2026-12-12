import 'dart:convert';

import 'package:equatable/equatable.dart';

const Object _undefined = Object();

/// A notification that can be cached, listed and displayed by a Flutter app.
class AppNotification extends Equatable {
  /// Creates an [AppNotification].
  ///
  /// An empty [title] is stored as null.
  const AppNotification({
    required this.id,
    required String? title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.relatedId,
    this.isRead = false,
    this.payload,
  }) : _title = title;

  /// Builds a notification from the JSON contract used by the backend.
  ///
  /// Throws a [FormatException] when a required field is missing or invalid.
  factory AppNotification.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id == null || id.toString().isEmpty) {
      throw const FormatException('AppNotification.id is required.');
    }

    final type = json['type'];
    if (type is! String || type.isEmpty) {
      throw const FormatException('AppNotification.type is required.');
    }

    final createdAtRaw = json['createdAt'] ?? json['created_at'];
    if (createdAtRaw is! String) {
      throw const FormatException('AppNotification.createdAt is required.');
    }
    final createdAt = DateTime.tryParse(createdAtRaw);
    if (createdAt == null) {
      throw FormatException(
        'AppNotification.createdAt is not a valid date: $createdAtRaw',
      );
    }

    final title = _optionalStringField(json, 'title');
    final body = _optionalStringField(json, 'body');
    final relatedId = _optionalStringField(json, 'relatedId');

    return AppNotification(
      id: id.toString(),
      title: title,
      body: body ?? '',
      type: type,
      relatedId: relatedId,
      isRead: json['isRead'] == true,
      createdAt: createdAt,
      payload: _encodePayload(json['payload']),
    );
  }

  /// Stable identifier supplied by the backend.
  final String id;

  final String? _title;

  /// Short notification title, or null when the backend sent an empty title.
  String? get title {
    final value = _title;
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  /// Notification body.
  final String body;

  /// Application defined notification type.
  final String type;

  /// Identifier of the related order, product or complaint.
  final String? relatedId;

  /// Whether the user already read the notification.
  final bool isRead;

  /// Creation time supplied by the backend.
  final DateTime createdAt;

  /// Optional deep link payload as produced by the backend or the app.
  final String? payload;

  /// Platform notification id derived from [id].
  int get notificationId => stableNotificationId(id);

  /// Serializes the notification using the backend JSON contract.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'body': body,
    'type': type,
    'relatedId': relatedId,
    'isRead': isRead,
    'createdAt': createdAt.toIso8601String(),
    'payload': payload,
  };

  /// Returns a copy with the provided fields replaced.
  ///
  /// Pass null explicitly for [title], [relatedId] or [payload] to clear
  /// them; omit a parameter to keep the current value.
  AppNotification copyWith({
    String? id,
    Object? title = _undefined,
    String? body,
    String? type,
    Object? relatedId = _undefined,
    bool? isRead,
    DateTime? createdAt,
    Object? payload = _undefined,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: identical(title, _undefined) ? this.title : title as String?,
      body: body ?? this.body,
      type: type ?? this.type,
      relatedId: identical(relatedId, _undefined)
          ? this.relatedId
          : relatedId as String?,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      payload: identical(payload, _undefined)
          ? this.payload
          : payload as String?,
    );
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    title,
    body,
    type,
    relatedId,
    isRead,
    createdAt,
    payload,
  ];

  static String? _optionalStringField(Map<String, Object?> json, String field) {
    final value = json[field];
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    throw FormatException('AppNotification.$field must be a String.');
  }

  static String? _encodePayload(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    if (value is Map) {
      return jsonEncode(value);
    }
    return value.toString();
  }
}

/// Converts a string id into a stable positive 31 bit integer.
///
/// The mapping uses FNV-1a so it stays identical across process restarts,
/// which is required to cancel a notification scheduled in an earlier run.
int stableNotificationId(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
