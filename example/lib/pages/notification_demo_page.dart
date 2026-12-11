// ignore_for_file: implementation_imports

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';

import '../demo_notification_catalog.dart';
import '../permission_copy.dart';
import 'device_health_page.dart';
import 'inbox_page.dart';

/// Debug screen that fires each of the 13 demo notification types.
///
/// This screen is example code only. It is the harness used to verify the
/// package on a device without a backend.
class NotificationDemoPage extends StatefulWidget {
  /// Creates the demo screen.
  const NotificationDemoPage({
    super.key,
    required this.service,
    required this.repository,
    this.mockRemote,
    this.capabilities,
    this.rollingScheduler,
  });

  /// Local notification service under test.
  final LocalNotificationService service;

  /// Repository used for the unread count.
  final NotificationRepository repository;

  /// Live mock remote that the fail-on-demand toggle flips.
  ///
  /// The demo passes the same instance that the repository was built with.
  final MockNotificationRemoteDataSource? mockRemote;

  /// Device capability service for the health-check screen, when wired.
  final DeviceCapabilityService? capabilities;

  /// Rolling scheduler handed to the health-check screen, when wired.
  final NotificationRollingScheduler? rollingScheduler;

  @override
  State<NotificationDemoPage> createState() => _NotificationDemoPageState();
}

class _NotificationDemoPageState extends State<NotificationDemoPage> {
  NotificationPermissionStatus? _permission;

  /// True only when `requestPermission()` in this page returned
  /// permanently denied. Passive reads never set this (D4-DETECT).
  bool _permissionBlockedAfterRequest = false;
  bool _permissionBusy = false;
  int _unreadCount = 0;
  final Map<String, int> _showCounters = <String, int>{};
  final Map<String, String> _currentIds = <String, String>{};

  @override
  void initState() {
    super.initState();
    _refreshPermission();
    _refreshUnreadCount();
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final count = await widget.repository.getUnreadCount();
      if (!mounted) {
        return;
      }
      setState(() => _unreadCount = count);
    } catch (_) {
      // The demo still works when the inbox cache cannot be read.
    }
  }

  Future<int> _readBadgeNumber() async {
    try {
      final count = await widget.repository.getUnreadCount();
      if (mounted) {
        setState(() => _unreadCount = count);
      }
      return count;
    } catch (_) {
      return _unreadCount;
    }
  }

  String _nextShowId(DemoNotificationSpec spec) {
    final count = (_showCounters[spec.type] ?? 0) + 1;
    _showCounters[spec.type] = count;
    final id = 'demo-${spec.type}-$count';
    _currentIds[spec.type] = id;
    return id;
  }

  String _currentId(DemoNotificationSpec spec) {
    return _currentIds[spec.type] ?? _nextShowId(spec);
  }

  Future<void> _refreshPermission() async {
    try {
      final status = await widget.service.permissionStatus();
      if (!mounted) {
        return;
      }
      setState(() {
        _permission = status;
        if (status == NotificationPermissionStatus.granted) {
          _permissionBlockedAfterRequest = false;
        }
      });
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
      setState(() {
        _permission = status;
        _permissionBlockedAfterRequest =
            status == NotificationPermissionStatus.permanentlyDenied;
      });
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
    final badgeNumber = await _readBadgeNumber();
    final id = _nextShowId(spec);
    try {
      await widget.service.show(
        spec.toAppNotification(id: id, createdAt: DateTime.now()),
        badgeNumber: badgeNumber,
      );
      if (!mounted) {
        return;
      }
      _showMessage('${spec.label} shown.');
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not show ${spec.label}.');
    }
  }

  Future<void> _schedule(DemoNotificationSpec spec) async {
    try {
      final badgeNumber = await _readBadgeNumber();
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
          notification: spec.toAppNotification(
            id: _currentId(spec),
            createdAt: DateTime.now(),
          ),
          scheduledAt: DateTime.now().add(const Duration(seconds: 10)),
          badgeNumber: badgeNumber,
        ),
      );
      _showMessage('${spec.label} scheduled in 10 seconds.');
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not schedule ${spec.label}.');
    }
  }

  Future<void> _cancel(DemoNotificationSpec spec) async {
    final id = _currentIds[spec.type];
    if (id == null) {
      _showMessage('Show ${spec.label} first.');
      return;
    }
    try {
      await widget.service.cancel(
        spec.toAppNotification(id: id).notificationId,
      );
      _showMessage('${spec.label} cancelled.');
    } on NotificationKitException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not cancel ${spec.label}.');
    }
  }

  Future<void> _cancelAll() async {
    try {
      await widget.service.cancelAll();
      await widget.repository.clear();
      if (!mounted) {
        return;
      }
      setState(() => _unreadCount = 0);
      _showMessage('All notifications cancelled.');
    } catch (error) {
      _showMessage('Could not cancel notifications.');
    }
  }

  Future<void> _openHealth() async {
    await Navigator.of(context).pushNamed(DeviceHealthPage.routeName);
  }

  Future<void> _logout() async {
    final cubit = context.read<NotificationsCubit>();
    var failed = false;
    try {
      await widget.service.cancelAll();
    } catch (error) {
      failed = true;
    }
    try {
      await cubit.clearForLogout();
    } catch (error) {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    if (failed) {
      _showMessage('Could not sign out.');
      return;
    }
    setState(() => _unreadCount = 0);
    _showMessage('Signed out. Notifications cleared.');
  }

  Future<void> _openInbox() async {
    await Navigator.of(context).pushNamed(InboxPage.routeName);
    if (mounted) {
      await _refreshUnreadCount();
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
    final mockRemote = widget.mockRemote;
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
          if (widget.capabilities != null)
            IconButton(
              key: const Key('open-health'),
              tooltip: 'Device health',
              onPressed: _openHealth,
              icon: const Icon(Icons.health_and_safety_outlined),
            ),
          IconButton(
            key: const Key('open-inbox'),
            tooltip: 'Open inbox',
            onPressed: _openInbox,
            icon: const Icon(Icons.inbox_outlined),
          ),
          IconButton(
            key: const Key('cancel-all'),
            tooltip: 'Cancel all notifications',
            onPressed: _cancelAll,
            icon: const Icon(Icons.clear_all),
          ),
          IconButton(
            key: const Key('logout'),
            tooltip: 'Log out',
            onPressed: _logout,
            icon: const Icon(Icons.logout_outlined),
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
              if (mockRemote != null) ...<Widget>[
                const SizedBox(height: 12),
                SwitchListTile(
                  key: const Key('fail-remote-toggle'),
                  value: mockRemote.failOnDemand,
                  onChanged: (bool value) {
                    setState(() => mockRemote.failOnDemand = value);
                  },
                  title: const Text('Fail remote fetch (demo only)'),
                  subtitle: const Text(
                    'Forces the inbox fetch to throw so the cached offline '
                    'state can be checked.',
                  ),
                ),
              ],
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
                'Unread notifications used for the iOS badge: $_unreadCount',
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
                  onCancel: () => _cancel(spec),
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
                  onCancel: () => _cancel(spec),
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
    final blocked =
        _permissionBlockedAfterRequest &&
        status == NotificationPermissionStatus.permanentlyDenied;
    final headline = switch (status) {
      null => 'Checking notification permission',
      NotificationPermissionStatus.granted => 'Notifications are allowed',
      NotificationPermissionStatus.denied => kDeniedPermissionCopy,
      NotificationPermissionStatus.permanentlyDenied =>
        blocked ? kPermanentlyDeniedPermissionCopy : kDeniedPermissionCopy,
    };
    final icon = switch (status) {
      null => Icons.hourglass_empty,
      NotificationPermissionStatus.granted => Icons.check_circle_outline,
      NotificationPermissionStatus.denied => Icons.notifications_off_outlined,
      NotificationPermissionStatus.permanentlyDenied =>
        blocked ? Icons.block : Icons.notifications_off_outlined,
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
            if (!blocked &&
                (status == null ||
                    status == NotificationPermissionStatus.denied ||
                    status ==
                        NotificationPermissionStatus
                            .permanentlyDenied)) ...<Widget>[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('request-permission'),
                onPressed: _permissionBusy ? null : _requestPermission,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Allow notifications'),
              ),
            ],
            if (blocked) ...[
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
    required this.onCancel,
  });

  final DemoNotificationSpec spec;
  final VoidCallback onShow;
  final VoidCallback onSchedule;
  final VoidCallback onCancel;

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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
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
                      IconButton(
                        key: ValueKey<String>('cancel-${spec.type}'),
                        tooltip: 'Cancel ${spec.label}',
                        onPressed: onCancel,
                        icon: const Icon(Icons.cancel_outlined),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
