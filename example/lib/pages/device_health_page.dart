// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';

import '../demo_notification_catalog.dart';
import '../demo_snackbar.dart';
import '../permission_controller.dart';
import '../permission_copy.dart';
import 'brand_reliability_checklist_page.dart';

/// Health-check screen for notification reliability (Phase 4).
///
/// This screen is example code only. A real app owns the same pieces: a
/// [DeviceCapabilityService] snapshot, the recorded deep-link attempts, the
/// recorded exact-alarm fallback, and - when a rolling scheduler is wired
/// in - the missed-reminder detector.
///
/// Honesty rules rendered here:
/// - Battery state `null` means "could not be queried", never "off".
/// - Exact-alarm fallback `null` means "not recorded yet", never "fallback
///   never used". The rolling scheduler invokes
///   `onExactAlarmFallbackUsed` only on the inexact-fallback path (wired to
///   `recordExactAlarmFallbackUsed` in `main.dart`), so the snapshot stays
///   `null` until a real fallback is recorded.
/// - Community OEM components are not verified on device; deep links are
///   compiled + contract-tested only (see the coverage report). The screen
///   therefore shows recorded attempts as facts, not as guarantees.
class DeviceHealthPage extends StatefulWidget {
  /// Creates the health-check screen.
  const DeviceHealthPage({
    super.key,
    required this.capabilities,
    this.rollingScheduler,
    this.notificationService,
  });

  /// Route used by the demo navigator.
  static const String routeName = '/device-health';

  /// Capability service under test. The caller owns its lifecycle.
  final DeviceCapabilityService capabilities;

  /// Optional rolling scheduler used by the demo top-up action.
  final NotificationRollingScheduler? rollingScheduler;

  /// Optional notification service for the per-item permission and
  /// exact-alarm settings buttons. When null those buttons are hidden.
  final LocalNotificationService? notificationService;

  @override
  State<DeviceHealthPage> createState() => _DeviceHealthPageState();
}

class _DeviceHealthPageState extends State<DeviceHealthPage> {
  /// Reminders seeded by the demo top-up action.
  static const int _topUpReminderCount = 3;

  /// Days ahead for the intentionally beyond-window top-up reminder.
  static const int _farReminderDays = 20;

  DeviceHealthSnapshot? _snapshot;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  /// Shared permission state (D4-DETECT): the passive snapshot never
  /// sets the blocked flag, only an explicit request on this page does.
  NotificationPermissionController? _permissionController;
  RollingWindowResult? _lastTopUp;
  List<ReminderDeliveryRecord> _missed = const <ReminderDeliveryRecord>[];

  @override
  void initState() {
    super.initState();
    final service = widget.notificationService;
    if (service != null) {
      _permissionController = NotificationPermissionController(service)
        ..addListener(_syncPermissionState);
    }
    unawaited(_refresh());
  }

  void _syncPermissionState() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    final controller = _permissionController;
    if (controller != null) {
      controller
        ..removeListener(_syncPermissionState)
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await widget.capabilities.snapshot();
      List<ReminderDeliveryRecord> missed = _missed;
      final scheduler = widget.rollingScheduler;
      if (scheduler != null) {
        try {
          missed = await scheduler.missedReminders();
        } catch (_) {
          // Missed-reminder detection is best-effort on load.
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _snapshot = snapshot;
        _missed = missed;
        _loading = false;
        if (snapshot.notificationPermission ==
            NotificationPermissionStatus.granted) {
          _permissionController?.clearBlocked();
        }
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

  Future<void> _openDestination(OemSettingsDestination destination) async {
    setState(() => _busy = true);
    try {
      await widget.capabilities.openSettings(destination);
    } catch (error) {
      _showMessage('Could not open settings.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  Future<void> _enablePermission() async {
    final controller = _permissionController;
    if (controller == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      final succeeded = await controller.request();
      if (!succeeded) {
        _showMessage('Could not enable notifications.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  Future<void> _openPermissionSettings() async {
    final controller = _permissionController;
    if (controller == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      final opened = await controller.openSettings();
      if (!opened) {
        _showMessage('Could not open notification settings.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  Future<void> _openExactSettings() async {
    final service = widget.notificationService;
    if (service == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      await service.requestExactAlarmsPermission();
    } catch (error) {
      _showMessage('Could not open exact alarm settings.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _refresh();
  }

  Future<void> _openChecklist() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            BrandReliabilityChecklistPage(capabilities: widget.capabilities),
      ),
    );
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
        for (var index = 0; index < _topUpReminderCount; index++)
          ScheduledAppNotification(
            notification: DemoNotificationCatalog.specs[index]
                .toAppNotification(id: 'health-demo-$index', createdAt: now),
            scheduledAt: now.add(
              Duration(days: index == 2 ? _farReminderDays : index + 1),
            ),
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
    context.showDemoSnackBar(message);
  }

  /// Guidance is gated on the live snapshot re-read (plus the detector),
  /// never a one-time onboarding flag: a permission revoked later makes
  /// this true again on the next refresh.
  bool _needsGuidance(DeviceHealthSnapshot snapshot) =>
      snapshot.notificationPermission != NotificationPermissionStatus.granted ||
      (snapshot.schedulingEnabled && !snapshot.exactAlarmsAllowed) ||
      snapshot.batteryOptimizationIgnored != true ||
      snapshot.exactAlarmFallbackUsed == true ||
      _missed.isNotEmpty;

  OemSettingsDestination _autostartDestination(DeviceHealthSnapshot snapshot) =>
      switch (snapshot.brand) {
        DeviceBrand.transsion ||
        DeviceBrand.oneplus => OemSettingsDestination.appInfo,
        _ => OemSettingsDestination.oemAutostart,
      };

  String _autostartLabel(DeviceHealthSnapshot snapshot) =>
      switch (snapshot.brand) {
        DeviceBrand.transsion || DeviceBrand.oneplus =>
          'Autostart guidance (App info - manual steps in checklist)',
        DeviceBrand.samsung => 'Never sleeping apps (Samsung)',
        _ => 'OEM autostart settings',
      };

  String _permissionLabel(NotificationPermissionStatus status) =>
      switch (status) {
        NotificationPermissionStatus.granted => 'Notifications allowed',
        NotificationPermissionStatus.denied => kDeniedPermissionCopy,
        NotificationPermissionStatus.permanentlyDenied =>
          (_permissionController?.blockedAfterRequest ?? false)
              ? kPermanentlyDeniedPermissionCopy
              : kDeniedPermissionCopy,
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
            title: !snapshot.schedulingEnabled
                ? 'Scheduling disabled'
                : snapshot.exactAlarmsAllowed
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
          if (_needsGuidance(snapshot)) ...<Widget>[
            const SizedBox(height: 16),
            Card(
              key: const Key('health-guidance'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      _missed.isNotEmpty
                          ? 'A reminder was missed. Settings can revert '
                                'after updates, so check the brand '
                                'reliability steps again.'
                          : 'Check the reliability settings for this '
                                'device so reminders arrive on time.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      key: const Key('health-open-checklist'),
                      onPressed: _busy ? null : _openChecklist,
                      child: const Text('Brand reliability checklist'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Settings', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (widget.notificationService != null) ...<Widget>[
            if (snapshot.notificationPermission !=
                    NotificationPermissionStatus.granted &&
                !(_permissionController?.blockedAfterRequest ??
                    false)) ...<Widget>[
              FilledButton.tonal(
                key: const Key('health-enable-permission'),
                onPressed: _busy ? null : _enablePermission,
                child: const Text('Allow notifications'),
              ),
              const SizedBox(height: 8),
            ],
            if (_permissionController?.blockedAfterRequest ??
                false) ...<Widget>[
              FilledButton.tonal(
                key: const Key('health-open-permission'),
                onPressed: _busy ? null : _openPermissionSettings,
                child: const Text('Notification settings'),
              ),
              const SizedBox(height: 8),
            ],
            if (snapshot.schedulingEnabled) ...<Widget>[
              FilledButton.tonal(
                key: const Key('health-open-exact'),
                onPressed: _busy ? null : _openExactSettings,
                child: const Text('Exact alarms and reminders'),
              ),
              const SizedBox(height: 8),
            ],
          ],
          FilledButton.tonal(
            key: const Key('health-open-battery'),
            onPressed: _busy
                ? null
                : () => _openDestination(
                    OemSettingsDestination.batteryOptimization,
                  ),
            child: const Text('Battery optimization settings'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            key: const Key('health-open-autostart'),
            onPressed: _busy
                ? null
                : () => _openDestination(_autostartDestination(snapshot)),
            child: Text(_autostartLabel(snapshot)),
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
            ],
          ],
          if (_missed.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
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
