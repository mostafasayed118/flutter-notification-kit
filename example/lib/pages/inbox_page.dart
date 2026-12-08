import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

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
    this.onOpenLink,
  });

  /// Route used by the demo navigator.
  static const String routeName = '/inbox';

  /// Cubit that owns the notification list state.
  final NotificationsCubit cubit;

  /// Local notification service used to cancel a notification.
  final LocalNotificationService service;

  /// Called with the parsed link when an item with a payload is tapped.
  final ValueChanged<NotificationLink>? onOpenLink;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  @override
  void initState() {
    super.initState();
    widget.cubit.load();
  }

  Future<void> _open(AppNotification notification) async {
    await widget.cubit.markAsRead(notification.id);
    if (!mounted) {
      return;
    }
    final link = NotificationLink.tryParse(notification.payload);
    if (link != null) {
      widget.onOpenLink?.call(link);
    }
  }

  Future<void> _cancel(AppNotification notification) async {
    await widget.service.cancel(notification.notificationId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: SafeArea(
        child: BlocBuilder<NotificationsCubit, NotificationsState>(
          bloc: widget.cubit,
          builder: (BuildContext context, NotificationsState state) {
            return switch (state) {
              NotificationsInitial() || NotificationsLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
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
              return ListTile(
                key: ValueKey<String>('inbox-item-${notification.id}'),
                onTap: () => _open(notification),
                title: Text(notification.title),
                subtitle: Text(notification.body),
                trailing: IconButton(
                  key: ValueKey<String>('inbox-cancel-${notification.id}'),
                  tooltip: 'Cancel ${notification.title}',
                  onPressed: () => _cancel(notification),
                  icon: Icon(
                    notification.isRead
                        ? Icons.mark_email_read_outlined
                        : Icons.mark_email_unread_outlined,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
