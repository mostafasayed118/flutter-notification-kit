import 'package:flutter_notification_kit/flutter_notification_kit.dart';

class TestNotificationLogger implements NotificationLogger {
  final List<String> warnings = <String>[];
  final List<String> debugMessages = <String>[];

  @override
  void debug(String message) => debugMessages.add(message);

  @override
  void warning(String message, [Object? error]) => warnings.add(message);
}
