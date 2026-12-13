import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../models/device_brand.dart';
import '../models/scheduled_app_notification.dart';
import 'local_notification_service.dart';
import 'notification_kit_exception.dart';
import 'notification_logger.dart';
import 'notification_schedule_policy.dart';

/// One expected reminder and whether its firing was observed.
///
/// The rolling scheduler records an expected delivery for every reminder
/// it schedules. Firing is only observable by the app when it records it
/// (for example on tap/link handling, via
/// [NotificationRollingScheduler.recordFired]); an expected reminder with
/// no firing recorded after the grace period is reported as missed.
class ReminderDeliveryRecord extends Equatable {
  /// Creates a delivery record.
  const ReminderDeliveryRecord({
    required this.notificationId,
    required this.reminderId,
    required this.expectedAt,
    this.firedAt,
  });

  /// Builds a record from its stored JSON form.
  factory ReminderDeliveryRecord.fromJson(Map<String, Object?> json) {
    return ReminderDeliveryRecord(
      notificationId: json['notificationId'] as int,
      reminderId: json['reminderId'] as String,
      expectedAt: DateTime.parse(json['expectedAt'] as String),
      firedAt: json['firedAt'] == null
          ? null
          : DateTime.parse(json['firedAt'] as String),
    );
  }

  /// Platform notification id of the reminder.
  final int notificationId;

  /// Backend/app reminder id (`AppNotification.id`).
  final String reminderId;

  /// Wall-clock time the reminder was expected to fire.
  final DateTime expectedAt;

  /// When firing was observed, or null while unobserved.
  final DateTime? firedAt;

  /// Whether this reminder counts as missed at [now]: expected, never
  /// recorded as fired, and past [expectedAt] plus [grace].
  bool isMissedAt(DateTime now, Duration grace) {
    return firedAt == null && expectedAt.add(grace).isBefore(now);
  }

  /// Serializes this record for local storage.
  Map<String, Object?> toJson() => <String, Object?>{
    'notificationId': notificationId,
    'reminderId': reminderId,
    'expectedAt': expectedAt.toIso8601String(),
    'firedAt': firedAt?.toIso8601String(),
  };

  /// Returns a copy with firing observed at [firedAt].
  ReminderDeliveryRecord copyWithFiredAt(DateTime firedAt) {
    return ReminderDeliveryRecord(
      notificationId: notificationId,
      reminderId: reminderId,
      expectedAt: expectedAt,
      firedAt: firedAt,
    );
  }

  @override
  List<Object?> get props => <Object?>[
    notificationId,
    reminderId,
    expectedAt,
    firedAt,
  ];
}

/// Local storage for [ReminderDeliveryRecord]s.
abstract interface class ReminderDeliveryStore {
  /// Reads every stored record.
  Future<List<ReminderDeliveryRecord>> readAll();

  /// Inserts or replaces the record for its notification id.
  Future<void> upsert(ReminderDeliveryRecord record);

  /// Marks one notification as fired; unknown ids are ignored.
  Future<void> markFired(int notificationId, DateTime firedAt);
}

/// In-memory [ReminderDeliveryStore] (records die with the process).
class InMemoryReminderDeliveryStore implements ReminderDeliveryStore {
  final List<ReminderDeliveryRecord> _records = <ReminderDeliveryRecord>[];

  @override
  Future<List<ReminderDeliveryRecord>> readAll() async {
    return List<ReminderDeliveryRecord>.unmodifiable(_records);
  }

  @override
  Future<void> upsert(ReminderDeliveryRecord record) async {
    final index = _records.indexWhere(
      (existing) => existing.notificationId == record.notificationId,
    );
    if (index == -1) {
      _records.add(record);
    } else {
      _records[index] = record;
    }
  }

  @override
  Future<void> markFired(int notificationId, DateTime firedAt) async {
    final index = _records.indexWhere(
      (existing) => existing.notificationId == notificationId,
    );
    if (index != -1) {
      _records[index] = _records[index].copyWithFiredAt(firedAt);
    }
  }
}

/// Hive-backed [ReminderDeliveryStore] for records that must survive
/// restarts (missed-reminder detection across app relaunches).
class HiveReminderDeliveryStore implements ReminderDeliveryStore {
  /// Creates a store backed by a Hive string box supplied by the app.
  ///
  /// The application owns the box lifecycle and calls `Hive.init` itself,
  /// matching `HiveNotificationLocalDataSource`.
  HiveReminderDeliveryStore({
    required Box<String> box,
    NotificationLogger logger = const NoopNotificationLogger(),
  }) : _box = box,
       _logger = logger;

  /// Key that holds the encoded delivery records.
  static const String storageKey = 'reminder_deliveries';

  final Box<String> _box;
  final NotificationLogger _logger;

  @override
  Future<List<ReminderDeliveryRecord>> readAll() async {
    final raw = _box.get(storageKey);
    if (raw == null) {
      return <ReminderDeliveryRecord>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('Reminder deliveries are not a list.');
      }
      final records = <ReminderDeliveryRecord>[];
      for (final item in decoded) {
        try {
          if (item is! Map) {
            throw const FormatException('Reminder delivery is not an object.');
          }
          records.add(
            ReminderDeliveryRecord.fromJson(Map<String, Object?>.from(item)),
          );
        } catch (error) {
          _logger.warning('Skipping corrupt reminder delivery record.', error);
        }
      }
      return records;
    } catch (error) {
      _logger.warning('Skipping corrupt reminder delivery store.', error);
      return <ReminderDeliveryRecord>[];
    }
  }

  Future<void> _persist(List<ReminderDeliveryRecord> records) async {
    await _box.put(
      storageKey,
      jsonEncode(<Object?>[for (final record in records) record.toJson()]),
    );
  }

  @override
  Future<void> upsert(ReminderDeliveryRecord record) async {
    final records = await readAll();
    final index = records.indexWhere(
      (existing) => existing.notificationId == record.notificationId,
    );
    if (index == -1) {
      records.add(record);
    } else {
      records[index] = record;
    }
    await _persist(records);
  }

  @override
  Future<void> markFired(int notificationId, DateTime firedAt) async {
    final records = await readAll();
    final index = records.indexWhere(
      (existing) => existing.notificationId == notificationId,
    );
    if (index != -1) {
      records[index] = records[index].copyWithFiredAt(firedAt);
      await _persist(records);
    }
  }
}

/// Outcome of one [NotificationRollingScheduler.scheduleUpcoming] call.
class RollingWindowResult extends Equatable {
  /// Creates a rolling-window result.
  const RollingWindowResult({
    required this.scheduled,
    required this.skippedBeyondWindow,
    required this.skippedBeyondCap,
    required this.exactAlarmFallbackUsed,
    required this.missedReminders,
  });

  /// Reminders scheduled by this call, soonest first.
  final List<ScheduledAppNotification> scheduled;

  /// Future reminders past the rolling horizon; not scheduled this call.
  final int skippedBeyondWindow;

  /// In-window reminders left out because the pending cap was reached.
  final int skippedBeyondCap;

  /// Whether exact alarms were denied and inexact scheduling was used
  /// instead for at least one reminder. Surfaced for the health check;
  /// also logged.
  final bool exactAlarmFallbackUsed;

  /// Expected reminders detected as missed at schedule time.
  final List<ReminderDeliveryRecord> missedReminders;

  @override
  List<Object?> get props => <Object?>[
    scheduled,
    skippedBeyondWindow,
    skippedBeyondCap,
    exactAlarmFallbackUsed,
    missedReminders,
  ];
}

/// Pre-schedules the soonest reminders (rolling window).
///
/// Platform pending counts are audited on every call via
/// `pendingNotificationIds()` (backed by `pendingNotificationRequests()`),
/// so combined reminder + non-reminder notifications never exceed the cap:
/// iOS 60 (a self-imposed margin under the hard 64 cap, not a platform
/// limit), Android 200 by default, Samsung Android 400 (see the OEM
/// catalog ceiling table). Call [scheduleUpcoming] on every app launch
/// and foreground resume to top the window up; the platform boot receiver
/// reschedules already-scheduled alarms after reboot. Repeating reminders
/// count as one pending notification. The window is 7-14 days and is
/// never a whole year. This REDUCES exposure to Doze/OEM killers; it does
/// not eliminate it (alarms can still be delayed or dropped).
class NotificationRollingScheduler {
  /// Creates a rolling-window scheduler over [service].
  ///
  /// [windowDays] must be 7-14. [androidMaxPending] defaults to 200 and
  /// [samsungMaxPending] to 400; both must be positive. [store] defaults
  /// to in-memory; supply a [HiveReminderDeliveryStore] to persist
  /// expected/fired records across restarts.
  ///
  /// [onExactAlarmFallbackUsed], when supplied, is invoked **only** when
  /// an exact alarm was denied/unavailable on this pass and an inexact
  /// schedule was used instead - exactly once per [scheduleUpcoming] call
  /// that falls back, with `true`. It never fires on a normal exact
  /// schedule and never on a failed schedule. Wire it to
  /// `DeviceCapabilityService.recordExactAlarmFallbackUsed` so the health
  /// snapshot consumes the recorded fallback instead of leaving it
  /// unknown; because it does not fire on exact success, the snapshot
  /// stays `null` (not recorded) until a real fallback happens.
  NotificationRollingScheduler({
    required LocalNotificationService service,
    ReminderDeliveryStore? store,
    NotificationLogger logger = const NoopNotificationLogger(),
    DateTime Function()? clock,
    void Function(bool used)? onExactAlarmFallbackUsed,
    this.windowDays = 14,
    this.androidMaxPending = 200,
    this.samsungMaxPending = 400,
    this.missGrace = const Duration(minutes: 15),
  }) : _service = service,
       _store = store ?? InMemoryReminderDeliveryStore(),
       _logger = logger,
       _clock = clock ?? DateTime.now,
       _onExactAlarmFallbackUsed = onExactAlarmFallbackUsed {
    if (windowDays < 7 || windowDays > 14) {
      throw ArgumentError.value(
        windowDays,
        'windowDays',
        'The rolling window must be 7 to 14 days.',
      );
    }
    if (androidMaxPending <= 0) {
      throw ArgumentError.value(
        androidMaxPending,
        'androidMaxPending',
        'The limit must be positive.',
      );
    }
    if (samsungMaxPending <= 0) {
      throw ArgumentError.value(
        samsungMaxPending,
        'samsungMaxPending',
        'The limit must be positive.',
      );
    }
  }

  /// iOS rolling ceiling: a margin of 4 under the policy hard cap
  /// ([NotificationSchedulePolicy.defaultMaxPendingIOS]), so the two
  /// limits can never drift apart silently.
  static const int iosMaxPending =
      NotificationSchedulePolicy.defaultMaxPendingIOS - 4;

  /// Rolling horizon in days (7-14).
  final int windowDays;

  /// Android rolling ceiling for non-Samsung devices.
  final int androidMaxPending;

  /// Android rolling ceiling for Samsung devices.
  final int samsungMaxPending;

  /// How long after the expected time a reminder counts as missed.
  final Duration missGrace;

  final LocalNotificationService _service;
  final ReminderDeliveryStore _store;
  final NotificationLogger _logger;
  final DateTime Function() _clock;
  final void Function(bool used)? _onExactAlarmFallbackUsed;

  /// Pending cap for this platform/brand combination.
  int pendingCap({required bool isIOS, DeviceBrand? brand}) {
    if (isIOS) {
      return iosMaxPending;
    }
    if (brand == DeviceBrand.samsung) {
      return samsungMaxPending;
    }
    return androidMaxPending;
  }

  /// Schedules the soonest in-window reminders not already pending.
  ///
  /// Reminders already pending keep their slot; only the remaining cap is
  /// filled, soonest first. When exact alarms are not permitted, the
  /// affected reminder is rescheduled inexactly, the fallback is logged,
  /// and [RollingWindowResult.exactAlarmFallbackUsed] is set.
  Future<RollingWindowResult> scheduleUpcoming(
    List<ScheduledAppNotification> reminders, {
    required bool isIOS,
    DeviceBrand? brand,
  }) async {
    final now = _clock();
    final horizon = now.add(Duration(days: windowDays));
    final cap = pendingCap(isIOS: isIOS, brand: brand);
    final pendingIds = (await _service.pendingNotificationIds()).toSet();
    final missed = <ReminderDeliveryRecord>[
      for (final record in await _store.readAll())
        if (record.isMissedAt(now, missGrace)) record,
    ];
    if (missed.isNotEmpty) {
      _logger.warning(
        'Rolling window detected ${missed.length} missed reminder(s).',
      );
    }

    final sorted = List<ScheduledAppNotification>.of(reminders)
      ..sort((a, b) {
        final byTime = a.scheduledAt.compareTo(b.scheduledAt);
        if (byTime != 0) {
          return byTime;
        }
        return a.notification.notificationId.compareTo(
          b.notification.notificationId,
        );
      });

    var skippedBeyondWindow = 0;
    final candidates = <ScheduledAppNotification>[];
    for (final reminder in sorted) {
      if (!reminder.scheduledAt.isAfter(now)) {
        continue;
      }
      if (reminder.scheduledAt.isAfter(horizon)) {
        skippedBeyondWindow++;
        continue;
      }
      if (pendingIds.contains(reminder.notification.notificationId)) {
        continue;
      }
      candidates.add(reminder);
    }

    final available = cap - pendingIds.length;
    // Scheduling opt-out: return a skipped result (every in-window
    // candidate counts as beyond cap) instead of letting the disabled
    // service StateError propagate out of the per-reminder loop.
    final slots = !_service.schedulingEnabled
        ? 0
        : (available < 0 ? 0 : available);
    final toSchedule = candidates.take(slots).toList();

    var requireExact = true;
    var exactAlarmFallbackUsed = false;
    var fallbackReported = false;
    final scheduled = <ScheduledAppNotification>[];
    for (final reminder in toSchedule) {
      try {
        await _service.schedule(reminder, requireExactAlarm: requireExact);
      } catch (error) {
        if (error is NotificationKitException &&
            requireExact &&
            error.message.contains('Exact alarms are not permitted')) {
          requireExact = false;
          exactAlarmFallbackUsed = true;
          _logger.warning(
            'Exact alarms not permitted; scheduling reminder inexactly.',
            error,
          );
          await _service.schedule(reminder, requireExactAlarm: false);
          if (!fallbackReported) {
            fallbackReported = true;
            _onExactAlarmFallbackUsed?.call(true);
          }
        } else {
          rethrow;
        }
      }
      scheduled.add(reminder);
      await _store.upsert(
        ReminderDeliveryRecord(
          notificationId: reminder.notification.notificationId,
          reminderId: reminder.notification.id,
          expectedAt: reminder.scheduledAt,
        ),
      );
    }

    return RollingWindowResult(
      scheduled: scheduled,
      skippedBeyondWindow: skippedBeyondWindow,
      skippedBeyondCap: candidates.length - toSchedule.length,
      exactAlarmFallbackUsed: exactAlarmFallbackUsed,
      missedReminders: missed,
    );
  }

  /// Records that a reminder fired (call when the app observes delivery,
  /// for example on notification tap/link handling).
  Future<void> recordFired(int notificationId, {DateTime? at}) {
    return _store.markFired(notificationId, at ?? _clock());
  }

  /// Expected reminders with no firing recorded past the grace period.
  Future<List<ReminderDeliveryRecord>> missedReminders({DateTime? at}) async {
    final now = at ?? _clock();
    return <ReminderDeliveryRecord>[
      for (final record in await _store.readAll())
        if (record.isMissedAt(now, missGrace)) record,
    ];
  }
}
