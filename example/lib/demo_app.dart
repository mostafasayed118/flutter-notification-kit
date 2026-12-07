import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

import 'pages/notification_demo_page.dart';
import 'pages/notification_link_page.dart';

/// Example application that drives the notification kit on a device.
class NotificationKitDemoApp extends StatefulWidget {
  /// Creates the demo application.
  const NotificationKitDemoApp({super.key, required this.notificationService});

  /// Service used by the demo screen. The caller owns its lifecycle.
  final LocalNotificationService notificationService;

  @override
  State<NotificationKitDemoApp> createState() => _NotificationKitDemoAppState();
}

class _NotificationKitDemoAppState extends State<NotificationKitDemoApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<NotificationLink>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    _linkSubscription = widget.notificationService.links.listen(_openLink);
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }
    try {
      await widget.notificationService.initialize();
      final link = await widget.notificationService.initialLink();
      if (link != null) {
        await _openLink(link);
      }
    } catch (error) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Could not initialize local notifications: $error'),
        ),
      );
    }
  }

  Future<void> _openLink(NotificationLink link) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      return;
    }
    unawaited(
      navigator.pushNamed(NotificationLinkPage.routeName, arguments: link),
    );
  }

  @override
  void dispose() {
    unawaited(_linkSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Notification kit demo',
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
        useMaterial3: true,
      ),
      home: NotificationDemoPage(service: widget.notificationService),
      onGenerateRoute: (RouteSettings settings) {
        if (settings.name == NotificationLinkPage.routeName) {
          final arguments = settings.arguments;
          if (arguments is NotificationLink) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (BuildContext context) =>
                  NotificationLinkPage(link: arguments),
            );
          }
        }
        return null;
      },
    );
  }
}
