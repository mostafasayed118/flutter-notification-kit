import 'dart:convert';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:http/http.dart' as http;

// Client timeout (10 seconds per attempt) is implemented and unit-tested, but
// this source is not wired into the demo flow because no backend exists yet.
// Wire it in when the backend is ready.

/// HTTP implementation of [NotificationRemoteDataSource] for the example app.
///
/// A real app supplies its own backend client. This class exists so the
/// example has an HTTP client with an explicit timeout next to the mock.
class HttpNotificationRemoteDataSource implements NotificationRemoteDataSource {
  /// Creates an HTTP remote source.
  ///
  /// [client] is owned by the caller when provided. [timeout] bounds one
  /// attempt; the repository also applies its own timeout as a safety net.
  HttpNotificationRemoteDataSource({
    required this.baseUri,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  /// Base URI that notification requests resolve against.
  final Uri baseUri;
  final http.Client _client;

  /// Maximum duration of one HTTP attempt.
  final Duration timeout;

  @override
  Future<List<AppNotification>> fetchNotifications() async {
    final response = await _client
        .get(baseUri.resolve('notifications'))
        .timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw NotificationFetchException(
        'Notifications request failed with status ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('Expected a JSON list of notifications.');
    }
    return <AppNotification>[
      for (final item in decoded)
        AppNotification.fromJson(Map<String, Object?>.from(item as Map)),
    ];
  }
}
