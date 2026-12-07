import 'package:flutter/material.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

import '../demo_notification_catalog.dart';

/// Debug screen that fires each of the 13 demo notification types.
///
/// This screen is example code only. It is the harness used to verify the
/// package on a device without a backend.
class NotificationDemoPage extends StatefulWidget {
  /// Creates the demo screen.
  const NotificationDemoPage({super.key, required this.service});

  /// Local notification service under test.
  final LocalNotificationService service;

  @override
  State<NotificationDemoPage> createState() => _NotificationDemoPageState();
}

class _NotificationDemoPageState extends State<NotificationDemoPage> {
  NotificationPermissionStatus? _permission;
  bool _permissionBusy = false;
  int _badgeNumber = 0;

  @override
  void initState() {
    super.initState();
    _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    try {
      final status = await widget.service.permissionStatus();
      if (!mounted) {
        return;
      }
      setState(() => _permission = status);
    } catch (error) {
      _showMessage('Could not read the notification permission.');
    }
  }

  Future<void> _requestPermission() async {
    setState(() => _permissionBusy = true);
    try {
      final status = await widget.service.requestPermission();
      if (!mounted) {
        return;
      }
      setState(() => _permission = status);
    } catch (error) {
      _showMessage('Could not request the notification permission.');
    } finally {
      if (mounted) {
        setState(() => _permissionBusy = false);
      }
    }
  }

  Future<void> _openSettings() async {
    try {
      final opened = await widget.service.openNotificationSettings();
      if (!opened) {
        _showMessage('Could not open the notification settings.');
        return;
      }
      await _refreshPermission();
    } catch (error) {
      _showMessage('Could not open the notification settings.');
    }
  }

  Future<void> _show(DemoNotificationSpec spec) async {
    final badgeNumber = _badgeNumber + 1;
    try {
      await widget.service.show(
        spec.toAppNotification(createdAt: DateTime.now()),
        badgeNumber: badgeNumber,
      );
      if (!mounted) {
        return;
      }
      setState(() => _badgeNumber = badgeNumber);
      _showMessage('${spec.label} shown.');
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not show ${spec.label}.');
    }
  }

  Future<void> _schedule(DemoNotificationSpec spec) async {
    try {
      final allowed = await widget.service.canScheduleExactNotifications();
      if (!allowed) {
        final granted = await widget.service.requestExactAlarmsPermission();
        if (!granted) {
          _showMessage(
            'Exact alarms are disabled. Turn them on in system settings '
            'before scheduling.',
          );
          return;
        }
      }

      await widget.service.schedule(
        ScheduledAppNotification(
          notification: spec.toAppNotification(createdAt: DateTime.now()),
          scheduledAt: DateTime.now().add(const Duration(seconds: 10)),
        ),
      );
      _showMessage('${spec.label} scheduled in 10 seconds.');
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not schedule ${spec.label}.');
    }
  }

  Future<void> _cancelAll() async {
    try {
      await widget.service.cancelAll();
      if (!mounted) {
        return;
      }
      setState(() => _badgeNumber = 0);
      _showMessage('All notifications cancelled.');
    } catch (error) {
      _showMessage('Could not cancel notifications.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pharmacist = DemoNotificationCatalog.specs.where(
      (DemoNotificationSpec spec) => spec.audience == DemoAudience.pharmacist,
    );
    final patient = DemoNotificationCatalog.specs.where(
      (DemoNotificationSpec spec) => spec.audience == DemoAudience.patient,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification kit demo'),
        actions: <Widget>[
          IconButton(
            key: const Key('cancel-all'),
            tooltip: 'Cancel all notifications',
            onPressed: _cancelAll,
            icon: const Icon(Icons.clear_all),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildPermissionCard(theme),
              const SizedBox(height: 20),
              Text(
                '13 pharmacy notification types',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Local notifications only. No push, Firebase or network calls.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'iOS badge number sent with the last notification: '
                '$_badgeNumber',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              _AudienceHeader(
                title: 'Pharmacist types (10)',
                style: theme.textTheme.titleMedium,
              ),
              for (final spec in pharmacist) ...<Widget>[
                _NotificationCard(
                  spec: spec,
                  onShow: () => _show(spec),
                  onSchedule: () => _schedule(spec),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              _AudienceHeader(
                title: 'Patient types (3)',
                style: theme.textTheme.titleMedium,
              ),
              for (final spec in patient) ...<Widget>[
                _NotificationCard(
                  spec: spec,
                  onShow: () => _show(spec),
                  onSchedule: () => _schedule(spec),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              Text(
                'Android launcher badges depend on the device launcher. Only '
                'the iOS badge number is sent by the example.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionCard(ThemeData theme) {
    final status = _permission;
    final headline = switch (status) {
      null => 'Checking notification permission',
      NotificationPermissionStatus.granted => 'Notifications are allowed',
      NotificationPermissionStatus.denied => 'Notifications are denied',
      NotificationPermissionStatus.permanentlyDenied =>
        'Notifications are blocked',
    };
    final icon = switch (status) {
      null => Icons.hourglass_empty,
      NotificationPermissionStatus.granted => Icons.check_circle_outline,
      NotificationPermissionStatus.denied => Icons.notifications_off_outlined,
      NotificationPermissionStatus.permanentlyDenied => Icons.block,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(headline, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Notifications are local only. Allow them so status updates and '
              'reminders can reach this device.',
              style: theme.textTheme.bodyMedium,
            ),
            if (status == null ||
                status == NotificationPermissionStatus.denied) ...<Widget>[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('request-permission'),
                onPressed: _permissionBusy ? null : _requestPermission,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Allow notifications'),
              ),
            ],
            if (status == NotificationPermissionStatus.permanentlyDenied) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('open-settings'),
                onPressed: _openSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Open settings'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AudienceHeader extends StatelessWidget {
  const _AudienceHeader({required this.title, this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: style?.copyWith(fontWeight: FontWeight.bold),
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.spec,
    required this.onShow,
    required this.onSchedule,
  });

  final DemoNotificationSpec spec;
  final VoidCallback onShow;
  final VoidCallback onSchedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(spec.icon, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    spec.label,
                    style: theme.textTheme.titleSmall,
                    textDirection: TextDirection.ltr,
                  ),
                  Text(
                    spec.type,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                  const SizedBox(height: 4),
                  Text(spec.title, style: theme.textTheme.titleMedium),
                  Text(spec.body, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    'Opens ${spec.route}',
                    style: theme.textTheme.labelSmall,
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
            IconButton(
              key: ValueKey<String>('show-${spec.type}'),
              tooltip: 'Show ${spec.label} now',
              onPressed: onShow,
              icon: const Icon(Icons.notification_add_outlined),
            ),
            IconButton(
              key: ValueKey<String>('schedule-${spec.type}'),
              tooltip: 'Schedule ${spec.label} in 10 seconds',
              onPressed: onSchedule,
              icon: const Icon(Icons.schedule),
            ),
          ],
        ),
      ),
    );
  }
}
