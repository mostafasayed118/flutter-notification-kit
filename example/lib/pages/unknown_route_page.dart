import 'package:material_ui/material_ui.dart';

/// Fallback shown when a notification payload targets an unregistered route.
///
/// Example code only. A real app should route the payload to an existing
/// screen and keep an explicit fallback for missing screens.
class UnknownRoutePage extends StatelessWidget {
  /// Creates the fallback page.
  const UnknownRoutePage({super.key, this.routeName});

  /// Route requested by the notification.
  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Route not found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No screen is registered for ${routeName ?? 'this route'}.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
