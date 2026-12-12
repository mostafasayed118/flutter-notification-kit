import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../core/notification_logger.dart';

/// A validated internal deep link carried by a notification payload.
class NotificationLink extends Equatable {
  /// Creates a notification link.
  ///
  /// The arguments signature used for equality is computed once here, so
  /// comparing links never encodes JSON and never throws, even when an
  /// argument value is not JSON encodable.
  NotificationLink({
    required this.route,
    this.arguments = const <String, Object?>{},
  }) : _argumentsSignature = _signatureOf(arguments);

  /// Absolute in app route such as `/orders/42`.
  final String route;

  /// Arguments passed to the navigator.
  final Map<String, Object?> arguments;

  final String _argumentsSignature;

  static String _signatureOf(Map<String, Object?> arguments) {
    final keys = arguments.keys.toList()..sort();
    try {
      return jsonEncode(<String, Object?>{
        for (final key in keys) key: arguments[key],
      });
    } catch (_) {
      // Non-encodable values: fall back to a per-value description that
      // keeps equal instances equal and distinct instances distinct.
      return keys
          .map(
            (String key) =>
                '$key=${arguments[key].runtimeType}#${identityHashCode(arguments[key])}',
          )
          .join(',');
    }
  }

  static bool _isStrictRoute(String route) {
    if (route.startsWith('//') || route.contains('?') || route.contains('#')) {
      return false;
    }
    final segments = route.split('/').skip(1).toList();
    if (segments.isNotEmpty && segments.last.isEmpty) {
      segments.removeLast();
    }
    return segments.isNotEmpty &&
        segments.every(
          (String segment) =>
              segment.isNotEmpty && segment != '.' && segment != '..',
        );
  }

  /// Parses a raw payload produced by the backend or by the app.
  ///
  /// Returns null when the payload is null, empty, malformed, or does not
  /// contain an absolute route. Empty payloads are treated as no link.
  static NotificationLink? tryParse(String? raw, {NotificationLogger? logger}) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (error) {
      logger?.warning(
        'Notification payload is not valid JSON.',
        FormatException('Invalid JSON at offset ${error.offset}.'),
      );
      return null;
    }

    if (decoded is! Map) {
      logger?.warning('Notification payload must be a JSON object.');
      return null;
    }

    final route = decoded['route'];
    if (route is! String || route.trim().isEmpty) {
      logger?.warning('Notification payload is missing a route.');
      return null;
    }
    if (!route.startsWith('/')) {
      logger?.warning('Notification route must start with a slash.');
      return null;
    }
    if (!_isStrictRoute(route)) {
      logger?.warning('Notification route is not a strict absolute route.');
      return null;
    }

    var arguments = const <String, Object?>{};
    final rawArguments = decoded['arguments'];
    if (rawArguments != null) {
      if (rawArguments is Map) {
        arguments = rawArguments.map<String, Object?>(
          (Object? key, Object? value) =>
              MapEntry<String, Object?>(key.toString(), value),
        );
      } else {
        logger?.warning(
          'Notification payload arguments must be a JSON object.',
        );
      }
    }

    return NotificationLink(route: route, arguments: arguments);
  }

  @override
  List<Object?> get props => <Object?>[route, _argumentsSignature];
}
