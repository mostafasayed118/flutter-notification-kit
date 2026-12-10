// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';

import '../demo_notification_catalog.dart';

/// Health-check screen for notification reliability (Phase 4).
///
/// This screen is example code only. A real app owns the same pieces: a
/// [DeviceCapabilityService] snapshot, the recorded deep-link attempts, the
/// recorded exact-alarm fallback, and — when a rolling scheduler is wired
/// in — the missed-reminder detector.
///
/// Honesty rules rendered here:
/// - Battery state `null` means "could not be queried", never "off".
/// - Exact-alarm fallback `null` means "not recorded yet", never "fallback
///   never used". The rolling scheduler reports its outcome through the
///   `onExactAlarmFallbackUsed` callback (wired to
///   `recordExactAlarmFallbackUsed` in `main.dart`), so after a top-up the
///   snapshot consumes the recorded fallback.
/// - Community OEM components are not verified on device; deep links are
///   compiled + contract-tested only (see the coverage report). The screen
///   therefore shows recorded attempts as facts, not as guarantees.
class DeviceHealthPage extends StatefulWidget {
  /// Creates the health-check screen.
  const DeviceHealthPage({
    super.key,
    required this.capabilities,
    this.rollingScheduler,
  });

  /// Route used by the demo navigator.
  static const String routeName = '/device-health';

  /// Capability service under test. The caller owns its lifecycle.
  final DeviceCapabilityService capabilities;

  /// Optional rolling scheduler used by the demo top-up action.
  final NotificationRollingScheduler? rollingScheduler;

  @override
  State<DeviceHealthPage> createState() => _DeviceHealthPageState();
}

class _DeviceHealthPageState extends State<DeviceHealthPage> {
  DeviceHealthSnapshot? _snapshot;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  RollingWindowResult? _lastTopUp;
  List<ReminderDeliveryRecord> _missed = const <ReminderDeliveryRecord>[];

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await widget.capabilities.snapshot();
      if (!mounted) {
        return;
      }
      setState(() {
        _snapshot = snapshot;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error is NotificationKitException
            ? error.message
            : 'Could not read device health.';
        _loading = false;
      });
    }
  }

  Future<void> _openReliabilitySettings() async {
    setState(() => _busy = true);
    try {
      await widget.capabilities.openReliabilitySettings();
    } catch (error) {
      _showMessage('Could not open reliability settings.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  Future<void> _topUpRollingWindow() async {
    final scheduler = widget.rollingScheduler;
    if (scheduler == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final reminders = <ScheduledAppNotification>[
        for (var index = 0; index < 3; index++)
          ScheduledAppNotification(
            notification: DemoNotificationCatalog.specs[index]
                .toAppNotification(id: 'health-demo-$index', createdAt: now),
            scheduledAt: now.add(Duration(days: index == 2 ? 20 : index + 1)),
          ),
      ];
      final result = await scheduler.scheduleUpcoming(
        reminders,
        isIOS: defaultTargetPlatform == TargetPlatform.iOS,
        brand: _snapshot?.brand,
      );
      final missed = await scheduler.missedReminders();
      if (!mounted) {
        return;
      }
      setState(() {
        _lastTopUp = result;
        _missed = missed;
      });
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not top up the rolling window.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _permissionLabel(NotificationPermissionStatus status) =>
      switch (status) {
        NotificationPermissionStatus.granted => 'Notifications allowed',
        NotificationPermissionStatus.denied => 'Notifications denied',
        NotificationPermissionStatus.permanentlyDenied =>
          'Notifications blocked',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Device health')),
      body: SafeArea(child: _buildBody(theme)),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading && _snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(_error!, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('health-retry'),
                onPressed: _busy ? null : _refresh,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final snapshot = _snapshot;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final fallback = snapshot.exactAlarmFallbackUsed;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _tile(
            key: const Key('health-brand'),
            icon: Icons.phone_android_outlined,
            title:
                '${snapshot.brand.name} '
                '(${snapshot.manufacturer} · ${snapshot.model} · '
                'Android ${snapshot.sdkInt ?? 'unknown'})',
          ),
          _tile(
            key: const Key('health-permission'),
            icon: Icons.notifications_outlined,
            title: _permissionLabel(snapshot.notificationPermission),
          ),
          _tile(
            key: const Key('health-exact'),
            icon: Icons.alarm_outlined,
            title: snapshot.exactAlarmsAllowed
                ? 'Exact alarms allowed'
                : 'Exact alarms not allowed',
          ),
          _tile(
            key: const Key('health-battery'),
            icon: Icons.battery_saver_outlined,
            title: switch (snapshot.batteryOptimizationIgnored) {
              true => 'Battery optimization ignored',
              false => 'Battery optimization applies',
              null => 'Battery optimization state unknown',
            },
          ),
          _tile(
            key: const Key('health-fallback'),
            icon: Icons.history_outlined,
            title: switch (fallback) {
              true => 'Exact-alarm fallback was used',
              false => 'No exact-alarm fallback recorded',
              null => 'Exact-alarm fallback not recorded yet',
            },
            subtitle: fallback == true
                ? 'Some reminders were scheduled inexactly.'
                : fallback == null
                ? 'Schedule the rolling window to record an outcome.'
                : null,
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  key: const Key('health-refresh'),
                  onPressed: _busy ? null : _refresh,
                  child: const Text('Refresh'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonal(
                  key: const Key('health-open-reliability'),
                  onPressed: _busy ? null : _openReliabilitySettings,
                  child: const Text('Open reliability settings'),
                ),
              ),
            ],
          ),
          if (widget.rollingScheduler != null) ...<Widget>[
            const SizedBox(height: 12),
            FilledButton.tonal(
              key: const Key('health-topup'),
              onPressed: _busy ? null : _topUpRollingWindow,
              child: const Text('Top up rolling window (demo)'),
            ),
            if (_lastTopUp != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Last top-up: scheduled ${_lastTopUp!.scheduled.length}, '
                'beyond window ${_lastTopUp!.skippedBeyondWindow}, '
                'beyond cap ${_lastTopUp!.skippedBeyondCap}.',
                key: const Key('health-rolling-summary'),
                style: theme.textTheme.bodyMedium,
              ),
              Text(
                'Missed reminders: ${_missed.length}',
                key: const Key('health-missed-count'),
                style: theme.textTheme.bodyMedium,
              ),
              for (final missed in _missed)
                ListTile(
                  key: Key('health-missed-${missed.reminderId}'),
                  leading: const Icon(Icons.warning_amber_outlined),
                  title: Text(missed.reminderId),
                  subtitle: Text('Expected ${missed.expectedAt}'),
                ),
            ],
          ],
          const SizedBox(height: 20),
          Text('Deep-link attempts', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (snapshot.deepLinkAttempts.isEmpty)
            const Text(
              'No deep-link attempts yet.',
              key: Key('health-attempts-empty'),
            )
          else
            for (final attempt in snapshot.deepLinkAttempts)
              ListTile(
                key: Key('health-attempt-${attempt.step}'),
                leading: Icon(
                  attempt.launched
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                ),
                title: Text(attempt.step),
                subtitle: Text(
                  '${attempt.target} · '
                  '${attempt.launched ? 'opened' : 'did not open'}'
                  '${attempt.resolved ? '' : ' · not resolved'}'
                  '${attempt.error == null ? '' : ' · ${attempt.error}'}',
                ),
              ),
          const SizedBox(height: 12),
          Text(
            'There is no autostart-state API on any OEM, so this screen '
            'cannot report autostart state. OEM components are community '
            'evidence (Samsung deeplink excepted) and have not been '
            'verified on a device in this example.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _tile({
    required Key key,
    required IconData icon,
    required String title,
    String? subtitle,
  }) {
    return ListTile(
      key: key,
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
    );
  }
}
