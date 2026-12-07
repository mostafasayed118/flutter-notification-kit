import 'package:flutter/material.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

import 'demo_app.dart';
import 'demo_notification_catalog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    NotificationKitDemoApp(
      notificationService: FlutterLocalNotificationService(
        config: DemoNotificationCatalog.config,
      ),
    ),
  );
}
