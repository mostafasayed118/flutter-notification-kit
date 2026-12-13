// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';

import '../demo_snackbar.dart';
import '../permission_controller.dart';
import '../permission_copy.dart';

/// Example inbox that reads notifications through the repository and cubit.
///
/// The screen is example code only. A real app owns the same three pieces:
/// the repository, the Hive cache, and the local notification service.
class InboxPage extends StatefulWidget {
  /// Creates the inbox screen.
  const InboxPage({
    super.key,
    required this.cubit,
    required this.service,
    this.rollingScheduler,
    this.onOpenLink,
  });

  /// Route used by the demo navigator.
  static const String routeName = '/inbox';

  /// Cubit that owns the notification list state.
  final NotificationsCubit cubit;

  /// Local notification service used to cancel a notification.
  final LocalNotificationService service;

  /// Rolling scheduler notified when an item is opened, so an expected
  /// reminder stops reporting as missed. Optional in tests.
  final NotificationRollingScheduler? rollingScheduler;

  /// Called with the parsed link when an item with a payload is tapped.
  final ValueChanged<NotificationLink>? onOpenLink;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late final NotificationPermissionController _permissionController;

  @override
  void initState() {
    super.initState();
    _permissionController = NotificationPermissionController(widget.service)
      ..addListener(_syncPermissionState);
    widget.cubit.load();
    unawaited(_refreshPermissionStatus());
  }

  void _syncPermissionState() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _permissionController
      ..removeListener(_syncPermissionState)
      ..dispose();
    super.dispose();
  }

  Future<void> _refreshPermissionStatus() async {
    // The banner is best-effort; the list still works without it.
    await _permissionController.refresh();
  }

  Future<void> _enableNotifications() async {
    if (_permissionController.busy) {
      return;
    }
    final succeeded = await _permissionController.request();
    if (!succeeded && mounted) {
      context.showDemoSnackBar('Could not enable notifications.');
    }
  }

  Future<void> _openNotificationSettings() async {
    final opened = await _permissionController.openSettings();
    if (!opened && mounted) {
      context.showDemoSnackBar('Could not open settings.');
    }
  }

  Future<void> _open(AppNotification notification) async {
    await widget.cubit.markAsRead(notification.id);
    if (!mounted) {
      return;
    }
    await widget.rollingScheduler?.recordFired(notification.notificationId);
    if (!mounted) {
      return;
    }
    final link = NotificationLink.tryParse(notification.payload);
    if (link != null) {
      widget.onOpenLink?.call(link);
    }
  }

  Future<void> _cancel(AppNotification notification) async {
    try {
      await widget.service.cancel(notification.notificationId);
    } catch (_) {
      if (mounted) {
        context.showDemoSnackBar('Could not cancel notification.');
      }
      return;
    }
    await widget.cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<NotificationsCubit, NotificationsState>(
      bloc: widget.cubit,
      listenWhen: (NotificationsState previous, NotificationsState next) =>
          next is NotificationsMarkAsReadFailed,
      listener: (BuildContext context, NotificationsState state) {
        if (state is NotificationsMarkAsReadFailed) {
          _showMarkAsReadFailure(state);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Inbox')),
        body: SafeArea(
          child: Column(
            children: <Widget>[
              if (_permissionController.status != null &&
                  _permissionController.status !=
                      NotificationPermissionStatus.granted)
                _buildPermissionBanner(_permissionController.status!),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Badge and sound fire on sync, not per notification - '
                  'opening the app once a day gives one badge and sound '
                  'burst, not an alert per notification.',
                  key: Key('inbox-sync-copy'),
                ),
              ),
              Expanded(
                child: BlocBuilder<NotificationsCubit, NotificationsState>(
                  bloc: widget.cubit,
                  builder: (BuildContext context, NotificationsState state) {
                    return switch (state) {
                      NotificationsInitial() || NotificationsLoading() =>
                        const Center(child: CircularProgressIndicator()),
                      NotificationsEmpty() => const Center(
                        child: Text('No notifications yet.'),
                      ),
                      NotificationsError(:final message) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(message),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: widget.cubit.load,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                      NotificationsMarkAsReadFailed(
                        :final notifications,
                        :final unreadCount,
                        :final isStale,
                      ) =>
                        _buildList(notifications, unreadCount, isStale),
                      NotificationsLoaded(
                        :final notifications,
                        :final unreadCount,
                        :final isStale,
                      ) =>
                        _buildList(notifications, unreadCount, isStale),
                    };
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(NotificationPermissionStatus status) {
    final blocked = _permissionController.isBlocked;
    return Material(
      key: const Key('inbox-permission-banner'),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.notifications_off_outlined,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                blocked
                    ? kPermanentlyDeniedPermissionCopy
                    : kDeniedPermissionCopy,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
            if (blocked)
              TextButton(
                key: const Key('inbox-open-settings'),
                onPressed: _openNotificationSettings,
                child: const Text('Open settings'),
              )
            else
              TextButton(
                key: const Key('inbox-enable-notifications'),
                onPressed: _permissionController.busy
                    ? null
                    : _enableNotifications,
                child: const Text('Allow notifications'),
              ),
          ],
        ),
      ),
    );
  }

  void _showMarkAsReadFailure(NotificationsMarkAsReadFailed state) {
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(state.message),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () => widget.cubit.markAsRead(state.id),
        ),
      ),
    );
  }

  Widget _buildList(
    List<AppNotification> notifications,
    int unreadCount,
    bool isStale,
  ) {
    final sorted = List<AppNotification>.of(notifications)
      ..sort(
        (AppNotification a, AppNotification b) =>
            b.createdAt.compareTo(a.createdAt),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (isStale)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text('Showing cached notifications. You are offline.'),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('$unreadCount unread'),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: sorted.length,
            itemBuilder: (BuildContext context, int index) {
              final notification = sorted[index];
              final displayTitle = _displayTitle(notification);
              return ListTile(
                key: ValueKey<String>('inbox-item-${notification.id}'),
                onTap: () => _open(notification),
                title: Text(displayTitle),
                subtitle: Text(notification.body),
                trailing: IconButton(
                  key: ValueKey<String>('inbox-cancel-${notification.id}'),
                  tooltip: 'Cancel $displayTitle',
                  onPressed: () => _cancel(notification),
                  icon: const Icon(Icons.cancel_outlined),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

String _displayTitle(AppNotification notification) {
  final title = notification.title;
  if (title != null && title.isNotEmpty) {
    return title;
  }
  return switch (notification.type) {
    'account_status' => 'Account update',
    'order_confirmed' => 'Order confirmed',
    'order_rejected' => 'Order rejected',
    'order_quantities_updated' => 'Order quantities updated',
    'order_status_changed' => 'Order status changed',
    'cart_price_changed' => 'Cart price changed',
    'product_back_in_stock' => 'Product back in stock',
    'promotion' => 'Promotion',
    'dispute_reply' => 'Dispute reply',
    'system_alert' => 'System alert',
    'pharmacy_reply' => 'Pharmacy reply',
    'patient_order_status_changed' => 'Order status changed',
    'patient_system_alert' => 'System alert',
    _ => 'Notification',
  };
}
