import 'package:flutter_notification_kit/flutter_notification_kit.dart';

class TestNotificationLogger implements NotificationLogger {
  final List<String> warnings = <String>[];

  @override
  void warning(String message, [Object? error]) => warnings.add(message);
}
