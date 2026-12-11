import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// Stand in for the real app screen that owns a notification route.
class NotificationLinkPage extends StatelessWidget {
  /// Creates the link page.
  const NotificationLinkPage({super.key, required this.link});

  /// Route used by the demo navigator.
  static const String routeName = '/notification-link';

  /// Link carried by the tapped notification.
  final NotificationLink link;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Notification link')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          Icon(Icons.link, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text('Opened from a notification', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            link.route,
            key: const Key('notification-route'),
            style: theme.textTheme.titleMedium,
            textDirection: TextDirection.ltr,
          ),
          if (link.arguments.isNotEmpty) ...<Widget>[
            const SizedBox(height: 24),
            Text('Arguments', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final entry in link.arguments.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${entry.key}: ${entry.value}',
                  textDirection: TextDirection.ltr,
                ),
              ),
          ],
          const SizedBox(height: 24),
          Text(
            'This page stands in for the real app screen that owns this route.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
