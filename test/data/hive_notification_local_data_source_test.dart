import 'dart:convert';
import 'dart:io';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/datasources/notification_local_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

void main() {
  late Directory tempDir;
  late Box<String> box;
  var boxIndex = 0;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('notification_kit_hive_');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    boxIndex++;
    box = await Hive.openBox<String>('notifications_$boxIndex');
  });

  tearDown(() async {
    await box.close();
  });

  tearDownAll(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  test('persists notifications and reads them newest first', () async {
    final source = HiveNotificationLocalDataSource(box: box);
    final older = buildNotification(
      id: 'older',
      createdAt: DateTime.utc(2026, 12, 7),
    );
    final newer = buildNotification(
      id: 'newer',
      createdAt: DateTime.utc(2026, 12, 8),
    );

    await source.writeAll(<AppNotification>[older, newer]);
    final result = await source.readAll();

    expect(result.map((AppNotification item) => item.id), <String>[
      'newer',
      'older',
    ]);
  });

  test('round trips every field', () async {
    final source = HiveNotificationLocalDataSource(box: box);
    final original = buildNotification(
      id: 'order-42',
      title: 'Order confirmed',
      body: 'Your order was confirmed.',
      type: 'order_confirmed',
      relatedId: 'order-42',
      isRead: true,
      payload: '{"route":"/orders/order-42"}',
    );

    await source.writeAll(<AppNotification>[original]);
    final result = await source.readAll();

    expect(result, <AppNotification>[original]);
  });

  test('skips corrupt entries and logs a warning', () async {
    final logger = TestNotificationLogger();
    final source = HiveNotificationLocalDataSource(box: box, logger: logger);
    await box.put(
      HiveNotificationLocalDataSource.cacheKey,
      jsonEncode(<Object?>[
        <String, Object?>{
          'id': '1',
          'title': 'a',
          'body': 'b',
          'type': 'system',
          'createdAt': '2026-12-08T00:00:00.000Z',
        },
        'not-json',
      ]),
    );

    final result = await source.readAll();

    expect(result, hasLength(1));
    expect(result.single.id, '1');
    expect(logger.warnings, hasLength(1));
  });

  test('stores the whole list under one key with one put', () async {
    final source = HiveNotificationLocalDataSource(box: box);

    await source.writeAll(<AppNotification>[
      buildNotification(id: '1'),
      buildNotification(id: '2'),
    ]);

    expect(box.length, 1);
    expect(box.keys.single, HiveNotificationLocalDataSource.cacheKey);
    final raw = box.get(HiveNotificationLocalDataSource.cacheKey);
    expect(raw, isNotNull);
    final decoded = jsonDecode(raw!) as List<Object?>;
    expect(decoded, hasLength(2));
  });

  test('marks one notification as read', () async {
    final source = HiveNotificationLocalDataSource(box: box);
    await source.writeAll(<AppNotification>[
      buildNotification(id: '1'),
      buildNotification(id: '2'),
    ]);

    await source.markAsRead('2');
    final result = await source.readAll();

    final byId = <String, AppNotification>{
      for (final item in result) item.id: item,
    };
    expect(byId['1']!.isRead, isFalse);
    expect(byId['2']!.isRead, isTrue);
  });

  test('ignores a mark for a missing notification', () async {
    final source = HiveNotificationLocalDataSource(box: box);
    await source.writeAll(<AppNotification>[buildNotification(id: '1')]);

    await source.markAsRead('missing');
    final result = await source.readAll();

    expect(result, hasLength(1));
    expect(result.single.isRead, isFalse);
  });

  test(
    'returns empty when the whole cached payload is not valid JSON',
    () async {
      final logger = TestNotificationLogger();
      final source = HiveNotificationLocalDataSource(box: box, logger: logger);
      await box.put(
        HiveNotificationLocalDataSource.cacheKey,
        'this is not json {{{',
      );

      expect(await source.readAll(), isEmpty);
      expect(logger.warnings, hasLength(1));
    },
  );

  test('returns empty when the cached payload is not a list', () async {
    final logger = TestNotificationLogger();
    final source = HiveNotificationLocalDataSource(box: box, logger: logger);
    await box.put(HiveNotificationLocalDataSource.cacheKey, '{"id":"1"}');

    expect(await source.readAll(), isEmpty);
    expect(logger.warnings, hasLength(1));
  });

  test('clears every cached notification', () async {
    final source = HiveNotificationLocalDataSource(box: box);
    await source.writeAll(<AppNotification>[buildNotification(id: '1')]);

    await source.clear();

    expect(await source.readAll(), isEmpty);
  });
}
