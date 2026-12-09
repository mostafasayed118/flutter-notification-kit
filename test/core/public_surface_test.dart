import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exported symbols are unchanged', () {
    final content = File(
      'lib/flutter_notification_kit.dart',
    ).readAsStringSync();
    final exports =
        RegExp(
            r"export\s+'([^']+)'",
          ).allMatches(content).map((Match match) => match.group(1)!).toList()
          ..sort();

    expect(
      exports,
      <String>[
        'src/core/local_notification_service.dart',
        'src/core/notification_kit_exception.dart',
        'src/core/notification_logger.dart',
        'src/core/notification_schedule_policy.dart',
        'src/core/notification_schedule_time.dart',
        'src/data/datasources/mock_notification_remote_data_source.dart',
        'src/data/datasources/notification_local_data_source.dart',
        'src/data/datasources/notification_remote_data_source.dart',
        'src/data/notification_repository_impl.dart',
        'src/domain/notification_repository.dart',
        'src/domain/usecases/get_notifications.dart',
        'src/domain/usecases/mark_as_read.dart',
        'src/models/app_notification.dart',
        'src/models/notification_channel_config.dart',
        'src/models/notification_fetch_result.dart',
        'src/models/notification_kit_config.dart',
        'src/models/notification_link.dart',
        'src/models/notification_permission_status.dart',
        'src/models/scheduled_app_notification.dart',
        'src/presentation/cubit/notifications_cubit.dart',
        'src/presentation/cubit/notifications_state.dart',
      ]..sort(),
    );
  });

  test('dead symbols are removed', () {
    final permissionStatus = File(
      'lib/src/models/notification_permission_status.dart',
    ).readAsStringSync();
    final logger = File(
      'lib/src/core/notification_logger.dart',
    ).readAsStringSync();

    expect(permissionStatus, isNot(contains('isGranted')));
    expect(logger, isNot(contains('void debug')));
    expect(
      File('lib/src/core/notification_link_resolver.dart').existsSync(),
      isFalse,
    );
    expect(
      File('lib/src/domain/usecases/get_unread_count.dart').existsSync(),
      isFalse,
    );
  });
}
