import 'dart:convert';
import 'dart:io';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../helpers/fake_local_notification_service.dart';
import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

final DateTime _now = DateTime(2026, 12, 10, 9);

ScheduledAppNotification _reminder(String id, DateTime at) {
  return ScheduledAppNotification(
    notification: buildNotification(id: id),
    scheduledAt: at,
  );
}

NotificationRollingScheduler _scheduler(
  FakeLocalNotificationService service, {
  ReminderDeliveryStore? store,
  TestNotificationLogger? logger,
  int windowDays = 14,
  int androidMaxPending = 200,
  int samsungMaxPending = 400,
  void Function(bool used)? onExactAlarmFallbackUsed,
}) {
  return NotificationRollingScheduler(
    service: service,
    store: store,
    logger: logger ?? TestNotificationLogger(),
    clock: () => _now,
    onExactAlarmFallbackUsed: onExactAlarmFallbackUsed,
    windowDays: windowDays,
    androidMaxPending: androidMaxPending,
    samsungMaxPending: samsungMaxPending,
  );
}

void main() {
  group('constructor validation', () {
    test('rejects a window below 7 days', () {
      expect(
        () => _scheduler(FakeLocalNotificationService(), windowDays: 6),
        throwsArgumentError,
      );
    });

    test('rejects a window above 14 days', () {
      expect(
        () => _scheduler(FakeLocalNotificationService(), windowDays: 15),
        throwsArgumentError,
      );
    });

    test('rejects a non-positive android cap', () {
      expect(
        () => _scheduler(FakeLocalNotificationService(), androidMaxPending: 0),
        throwsArgumentError,
      );
    });

    test('rejects a non-positive samsung cap', () {
      expect(
        () => _scheduler(FakeLocalNotificationService(), samsungMaxPending: -1),
        throwsArgumentError,
      );
    });

    test('accepts the 7 and 14 day boundaries', () {
      expect(
        _scheduler(FakeLocalNotificationService(), windowDays: 7).windowDays,
        7,
      );
      expect(
        _scheduler(FakeLocalNotificationService(), windowDays: 14).windowDays,
        14,
      );
    });
  });

  group('pendingCap', () {
    test('uses 60 on iOS, 200 on Android and 400 on Samsung', () {
      final scheduler = _scheduler(FakeLocalNotificationService());

      expect(scheduler.pendingCap(isIOS: true), 60);
      expect(scheduler.pendingCap(isIOS: false), 200);
      expect(
        scheduler.pendingCap(isIOS: false, brand: DeviceBrand.samsung),
        400,
      );
      expect(
        scheduler.pendingCap(isIOS: false, brand: DeviceBrand.xiaomi),
        200,
      );
      expect(scheduler.pendingCap(isIOS: true, brand: DeviceBrand.samsung), 60);
    });

    test('honours custom android and samsung caps', () {
      final scheduler = _scheduler(
        FakeLocalNotificationService(),
        androidMaxPending: 10,
        samsungMaxPending: 20,
      );

      expect(scheduler.pendingCap(isIOS: false), 10);
      expect(
        scheduler.pendingCap(isIOS: false, brand: DeviceBrand.samsung),
        20,
      );
    });
  });

  group('scheduleUpcoming', () {
    test('schedules soonest first and skips past and beyond-window', () async {
      final service = FakeLocalNotificationService();
      final store = InMemoryReminderDeliveryStore();
      final scheduler = _scheduler(service, store: store);
      final soon = _reminder('soon', _now.add(const Duration(days: 1)));
      final later = _reminder('later', _now.add(const Duration(days: 13)));
      final beyond = _reminder('beyond', _now.add(const Duration(days: 15)));
      final past = _reminder('past', _now.subtract(const Duration(hours: 1)));

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[later, beyond, past, soon],
        isIOS: false,
      );

      expect(result.scheduled, <ScheduledAppNotification>[soon, later]);
      expect(result.skippedBeyondWindow, 1);
      expect(result.skippedBeyondCap, 0);
      expect(result.exactAlarmFallbackUsed, isFalse);
      expect(result.missedReminders, isEmpty);
      expect(service.pendingIds, hasLength(2));

      final records = await store.readAll();
      expect(records.map((record) => record.reminderId), <String>[
        'soon',
        'later',
      ]);
      expect(records.first.expectedAt, soon.scheduledAt);
      expect(records.first.firedAt, isNull);
    });

    test('does not reschedule a reminder that is already pending', () async {
      final service = FakeLocalNotificationService();
      final pending = _reminder(
        'pending-one',
        _now.add(const Duration(days: 1)),
      );
      service.pendingIds.add(pending.notification.notificationId);
      final scheduler = _scheduler(service);

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[pending],
        isIOS: false,
      );

      expect(result.scheduled, isEmpty);
      expect(result.skippedBeyondCap, 0);
      expect(service.scheduleCalls, isEmpty);
    });

    test('fills only the remaining cap slots, soonest first', () async {
      final service = FakeLocalNotificationService();
      // A non-reminder notification already occupies one pending slot.
      service.pendingIds.add(999999);
      final scheduler = _scheduler(service, androidMaxPending: 2);
      final first = _reminder('first', _now.add(const Duration(days: 1)));
      final second = _reminder('second', _now.add(const Duration(days: 2)));
      final third = _reminder('third', _now.add(const Duration(days: 3)));

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[third, first, second],
        isIOS: false,
      );

      expect(result.scheduled, <ScheduledAppNotification>[first]);
      expect(result.skippedBeyondCap, 2);
      expect(service.pendingIds, hasLength(2));
    });

    test('schedules nothing when pending already exceeds the cap', () async {
      final service = FakeLocalNotificationService();
      service.pendingIds.addAll(<int>[1, 2, 3]);
      final scheduler = _scheduler(service, androidMaxPending: 2);

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[
          _reminder('only', _now.add(const Duration(days: 1))),
        ],
        isIOS: false,
      );

      expect(result.scheduled, isEmpty);
      expect(result.skippedBeyondCap, 1);
    });

    test('caps iOS at 60 pending notifications', () async {
      final service = FakeLocalNotificationService();
      final scheduler = _scheduler(service);
      final reminders = <ScheduledAppNotification>[
        for (var index = 0; index < 65; index++)
          _reminder('ios-$index', _now.add(Duration(days: 1, hours: index))),
      ];

      final result = await scheduler.scheduleUpcoming(reminders, isIOS: true);

      expect(result.scheduled, hasLength(60));
      expect(result.skippedBeyondCap, 5);
      expect(result.scheduled.first.scheduledAt, reminders.first.scheduledAt);
    });

    test('uses the samsung cap on Samsung android', () async {
      final service = FakeLocalNotificationService();
      final scheduler = _scheduler(service, samsungMaxPending: 2);
      final reminders = <ScheduledAppNotification>[
        for (var index = 0; index < 4; index++)
          _reminder('sam-$index', _now.add(Duration(days: index + 1))),
      ];

      final result = await scheduler.scheduleUpcoming(
        reminders,
        isIOS: false,
        brand: DeviceBrand.samsung,
      );

      expect(result.scheduled, hasLength(2));
      expect(result.skippedBeyondCap, 2);
    });

    test('falls back to inexact scheduling when exact is denied', () async {
      final service = FakeLocalNotificationService()..exactDenied = true;
      final logger = TestNotificationLogger();
      final scheduler = _scheduler(service, logger: logger);
      final first = _reminder('fallback-1', _now.add(const Duration(days: 1)));
      final second = _reminder('fallback-2', _now.add(const Duration(days: 2)));

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[first, second],
        isIOS: false,
      );

      expect(result.exactAlarmFallbackUsed, isTrue);
      expect(result.scheduled, <ScheduledAppNotification>[first, second]);
      expect(
        service.scheduleCalls.map((call) => call.requireExactAlarm),
        <bool>[true, false, false],
      );
      expect(
        logger.warnings.where((warning) => warning.contains('inexactly')),
        hasLength(1),
      );
    });

    test('does not invoke the fallback callback on a non-fallback successful schedule', () async {
      final reported = <bool>[];
      final scheduler = _scheduler(
        FakeLocalNotificationService(),
        onExactAlarmFallbackUsed: reported.add,
      );

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[
          _reminder('cb-exact', _now.add(const Duration(days: 1))),
        ],
        isIOS: false,
      );

      expect(result.exactAlarmFallbackUsed, isFalse);
      expect(result.scheduled, hasLength(1));
      expect(reported, isEmpty);
    });

    test(
      'invokes the fallback callback exactly once when the fallback is used',
      () async {
        final reported = <bool>[];
        final scheduler = _scheduler(
          FakeLocalNotificationService()..exactDenied = true,
          onExactAlarmFallbackUsed: reported.add,
        );

        final result = await scheduler.scheduleUpcoming(
          <ScheduledAppNotification>[
            _reminder('cb-fb-1', _now.add(const Duration(days: 1))),
            _reminder('cb-fb-2', _now.add(const Duration(days: 2))),
          ],
          isIOS: false,
        );

        expect(result.exactAlarmFallbackUsed, isTrue);
        expect(result.scheduled, hasLength(2));
        expect(reported, <bool>[true]);
      },
    );

    test(
      'does not report through the callback when scheduling fails',
      () async {
        final reported = <bool>[];
        final scheduler = _scheduler(
          FakeLocalNotificationService()
            ..scheduleFailure = const NotificationKitException('boom'),
          onExactAlarmFallbackUsed: reported.add,
        );

        await expectLater(
          scheduler.scheduleUpcoming(<ScheduledAppNotification>[
            _reminder('cb-boom', _now.add(const Duration(days: 1))),
          ], isIOS: false),
          throwsA(isA<NotificationKitException>()),
        );
        expect(reported, isEmpty);
      },
    );

    test('propagates non-exact scheduling failures', () async {
      final service = FakeLocalNotificationService()
        ..scheduleFailure = const NotificationKitException('boom');
      final scheduler = _scheduler(service);

      await expectLater(
        scheduler.scheduleUpcoming(<ScheduledAppNotification>[
          _reminder('boom', _now.add(const Duration(days: 1))),
        ], isIOS: false),
        throwsA(isA<NotificationKitException>()),
      );
    });

    test('returns a skipped result when scheduling is disabled', () async {
      final service = FakeLocalNotificationService()
        ..schedulingEnabledValue = false
        ..scheduleFailure = StateError(
          'Scheduling is disabled (schedulingEnabled is false).',
        );
      final scheduler = _scheduler(service);

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[
          _reminder('one', _now.add(const Duration(days: 1))),
          _reminder('two', _now.add(const Duration(days: 20))),
        ],
        isIOS: false,
      );

      expect(result.scheduled, isEmpty);
      expect(result.skippedBeyondWindow, 1);
      expect(result.skippedBeyondCap, 1);
      expect(service.scheduleCalls, isEmpty);
    });

    test(
      'reports missed reminders and stops after firing is recorded',
      () async {
        final service = FakeLocalNotificationService();
        final store = InMemoryReminderDeliveryStore();
        final logger = TestNotificationLogger();
        final scheduler = _scheduler(service, store: store, logger: logger);
        await store.upsert(
          ReminderDeliveryRecord(
            notificationId: 4242,
            reminderId: 'missed-one',
            expectedAt: _now.subtract(const Duration(hours: 2)),
          ),
        );
        await store.upsert(
          ReminderDeliveryRecord(
            notificationId: 5151,
            reminderId: 'still-in-grace',
            expectedAt: _now.subtract(const Duration(minutes: 5)),
          ),
        );

        final result = await scheduler.scheduleUpcoming(
          <ScheduledAppNotification>[
            _reminder('fresh', _now.add(const Duration(days: 1))),
          ],
          isIOS: false,
        );

        expect(
          result.missedReminders.map((record) => record.reminderId),
          <String>['missed-one'],
        );
        expect(
          logger.warnings.where(
            (warning) => warning.contains('missed reminder'),
          ),
          hasLength(1),
        );

        await scheduler.recordFired(4242);
        expect(await scheduler.missedReminders(), isEmpty);
      },
    );

    test('recordFired ignores unknown ids and honours explicit time', () async {
      final store = InMemoryReminderDeliveryStore();
      final scheduler = _scheduler(
        FakeLocalNotificationService(),
        store: store,
      );
      await store.upsert(
        ReminderDeliveryRecord(
          notificationId: 77,
          reminderId: 'known',
          expectedAt: _now.subtract(const Duration(days: 1)),
        ),
      );

      await scheduler.recordFired(9999);
      final firedAt = _now.add(const Duration(minutes: 3));
      await scheduler.recordFired(77, at: firedAt);

      final records = await store.readAll();
      expect(records.single.firedAt, firedAt);
      expect(await scheduler.missedReminders(at: firedAt), isEmpty);
    });
  });

  group('RollingWindowResult', () {
    test('equality includes every field', () {
      RollingWindowResult build(int skipped) => RollingWindowResult(
        scheduled: const <ScheduledAppNotification>[],
        skippedBeyondWindow: skipped,
        skippedBeyondCap: 0,
        exactAlarmFallbackUsed: false,
        missedReminders: const <ReminderDeliveryRecord>[],
      );

      expect(build(1), build(1));
      expect(build(1), isNot(build(2)));
    });

    test('breaks same-time ties by notification id', () async {
      final service = FakeLocalNotificationService();
      final scheduler = _scheduler(service);
      final at = _now.add(const Duration(days: 1));
      final a = _reminder('tie-a', at);
      final b = _reminder('tie-b', at);

      final result = await scheduler.scheduleUpcoming(
        <ScheduledAppNotification>[b, a],
        isIOS: false,
      );

      final expected = <ScheduledAppNotification>[a, b]
        ..sort(
          (x, y) => x.notification.notificationId.compareTo(
            y.notification.notificationId,
          ),
        );
      expect(result.scheduled, expected);
    });
  });

  group('ReminderDeliveryRecord', () {
    test('round trips through JSON with and without firedAt', () {
      final unfired = ReminderDeliveryRecord(
        notificationId: 5,
        reminderId: 'r5',
        expectedAt: _now,
      );
      final fired = ReminderDeliveryRecord(
        notificationId: 6,
        reminderId: 'r6',
        expectedAt: _now,
        firedAt: _now.add(const Duration(minutes: 1)),
      );

      expect(ReminderDeliveryRecord.fromJson(unfired.toJson()), unfired);
      expect(ReminderDeliveryRecord.fromJson(fired.toJson()), fired);
      expect(unfired, isNot(fired));
    });

    test('isMissedAt is strict about the grace boundary', () {
      final record = ReminderDeliveryRecord(
        notificationId: 1,
        reminderId: 'r1',
        expectedAt: _now,
      );
      const grace = Duration(minutes: 15);

      expect(record.isMissedAt(_now, grace), isFalse);
      expect(record.isMissedAt(_now.add(grace), grace), isFalse);
      expect(
        record.isMissedAt(
          _now.add(grace).add(const Duration(seconds: 1)),
          grace,
        ),
        isTrue,
      );
      expect(
        record
            .copyWithFiredAt(_now)
            .isMissedAt(_now.add(const Duration(days: 1)), grace),
        isFalse,
      );
    });
  });

  group('InMemoryReminderDeliveryStore', () {
    test('upserts by id, replaces and ignores unknown fired marks', () async {
      final store = InMemoryReminderDeliveryStore();
      final first = ReminderDeliveryRecord(
        notificationId: 1,
        reminderId: 'one',
        expectedAt: _now,
      );
      final other = ReminderDeliveryRecord(
        notificationId: 2,
        reminderId: 'two',
        expectedAt: _now,
      );

      await store.upsert(first);
      await store.upsert(other);
      await store.markFired(9999, _now);
      final firedAt = _now.add(const Duration(minutes: 1));
      await store.markFired(1, firedAt);

      var records = await store.readAll();
      expect(records, hasLength(2));
      expect(records.first.firedAt, firedAt);
      expect(records.last.firedAt, isNull);

      await store.upsert(first);
      records = await store.readAll();
      expect(records, hasLength(2));
      expect(records.first.firedAt, isNull);
    });
  });

  group('HiveReminderDeliveryStore', () {
    late Directory tempDir;
    late Box<String> box;
    var boxIndex = 0;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('rolling_hive_');
      Hive.init(tempDir.path);
    });

    setUp(() async {
      boxIndex++;
      box = await Hive.openBox<String>('rolling_$boxIndex');
    });

    tearDown(() async {
      await box.close();
    });

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    test('persists records, replaces by id and marks fired', () async {
      final store = HiveReminderDeliveryStore(box: box);
      final record = ReminderDeliveryRecord(
        notificationId: 11,
        reminderId: 'h11',
        expectedAt: _now,
      );

      await store.upsert(record);
      expect(await store.readAll(), <ReminderDeliveryRecord>[record]);

      final firedAt = _now.add(const Duration(minutes: 2));
      await store.markFired(11, firedAt);
      await store.markFired(9999, firedAt);
      final read = await store.readAll();
      expect(read.single.firedAt, firedAt);

      await store.upsert(record);
      final replaced = await store.readAll();
      expect(replaced, hasLength(1));
      expect(replaced.single.firedAt, isNull);
    });

    test('returns empty for a missing key', () async {
      final store = HiveReminderDeliveryStore(box: box);

      expect(await store.readAll(), isEmpty);
    });

    test('skips corrupt entries and keeps valid ones', () async {
      final logger = TestNotificationLogger();
      final store = HiveReminderDeliveryStore(box: box, logger: logger);
      final good = ReminderDeliveryRecord(
        notificationId: 21,
        reminderId: 'good',
        expectedAt: _now,
      );
      await box.put(
        HiveReminderDeliveryStore.storageKey,
        jsonEncode(<Object?>[
          good.toJson(),
          'not-an-object',
          <String, Object?>{'notificationId': 'wrong-type'},
        ]),
      );

      final result = await store.readAll();

      expect(result, <ReminderDeliveryRecord>[good]);
      expect(logger.warnings, hasLength(2));
    });

    test('returns empty when the payload is not valid JSON', () async {
      final logger = TestNotificationLogger();
      final store = HiveReminderDeliveryStore(box: box, logger: logger);
      await box.put(HiveReminderDeliveryStore.storageKey, 'not json {{{');

      expect(await store.readAll(), isEmpty);
      expect(logger.warnings, hasLength(1));
    });

    test('returns empty when the payload is not a list', () async {
      final logger = TestNotificationLogger();
      final store = HiveReminderDeliveryStore(box: box, logger: logger);
      await box.put(
        HiveReminderDeliveryStore.storageKey,
        jsonEncode(<String, Object?>{'id': 1}),
      );

      expect(await store.readAll(), isEmpty);
      expect(logger.warnings, hasLength(1));
    });
  });
}
