// ignore_for_file: implementation_imports

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/local_notification_service.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';
import 'package:flutter_notification_kit/src/data/datasources/notification_local_data_source.dart';
import 'package:flutter_notification_kit/src/data/notification_repository_impl.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';

import 'demo_app.dart';
import 'demo_notification_catalog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final directory = await getApplicationDocumentsDirectory();
  Hive.init(directory.path);
  final notificationsBox = await Hive.openBox<String>('notifications');

  final now = DateTime.now();
  final seed = <AppNotification>[
    for (var index = 0; index < DemoNotificationCatalog.specs.length; index++)
      DemoNotificationCatalog.specs[index].toAppNotification(
        id: 'seed-${DemoNotificationCatalog.specs[index].type}',
        createdAt: now.subtract(Duration(minutes: index)),
      ),
  ];

  final mockRemote = MockNotificationRemoteDataSource(notifications: seed);
  final repository = NotificationRepositoryImpl(
    remote: mockRemote,
    local: HiveNotificationLocalDataSource(box: notificationsBox),
  );

  // Prime the cache so the demo badge starts from the seeded unread count.
  try {
    await repository.getNotifications();
  } catch (_) {
    // The demo still runs when the first fetch fails.
  }

  runApp(
    NotificationKitDemoApp(
      notificationService: FlutterLocalNotificationService(
        config: DemoNotificationCatalog.config,
      ),
      repository: repository,
      mockRemote: mockRemote,
    ),
  );
}
