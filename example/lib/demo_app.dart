// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';

import 'demo_notification_catalog.dart';
import 'pages/brand_reliability_checklist_page.dart';
import 'pages/device_health_page.dart';
import 'pages/inbox_page.dart';
import 'pages/notification_demo_page.dart';
import 'pages/notification_link_page.dart';
import 'pages/unknown_route_page.dart';

/// Example application that drives the notification kit on a device.
class NotificationKitDemoApp extends StatefulWidget {
  /// Creates the demo application.
  const NotificationKitDemoApp({
    super.key,
    required this.notificationService,
    required this.repository,
    this.mockRemote,
    this.capabilities,
    this.rollingScheduler,
  });

  /// Service used by the demo screen. The caller owns its lifecycle.
  final LocalNotificationService notificationService;

  /// Repository used by the demo screen and the inbox.
  final NotificationRepository repository;

  /// Live mock remote used by the fail-on-demand demo toggle.
  ///
  /// The demo page flips the flag on this instance. It is the same instance
  /// that [repository] was built with.
  final MockNotificationRemoteDataSource? mockRemote;

  /// Device capability service for the health-check screen, when wired.
  final DeviceCapabilityService? capabilities;

  /// Rolling scheduler for the health-check demo top-up, when wired.
  final NotificationRollingScheduler? rollingScheduler;

  @override
  State<NotificationKitDemoApp> createState() => _NotificationKitDemoAppState();
}

class _NotificationKitDemoAppState extends State<NotificationKitDemoApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final NotificationsCubit _cubit;
  StreamSubscription<NotificationLink>? _linkSubscription;
  NotificationLink? _activeLink;

  @override
  void initState() {
    super.initState();
    _cubit = NotificationsCubit(
      getNotifications: GetNotifications(widget.repository),
      markAsRead: MarkAsRead(widget.repository),
    );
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
    if (navigator == null || _activeLink == link) {
      return;
    }
    _activeLink = link;
    try {
      await navigator.pushNamed(link.route, arguments: link);
    } finally {
      if (_activeLink == link) {
        _activeLink = null;
      }
    }
  }

  @override
  void dispose() {
    unawaited(_linkSubscription?.cancel());
    unawaited(_cubit.close());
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
      home: NotificationDemoPage(
        service: widget.notificationService,
        repository: widget.repository,
        mockRemote: widget.mockRemote,
        capabilities: widget.capabilities,
        rollingScheduler: widget.rollingScheduler,
      ),
      onGenerateRoute: (RouteSettings settings) {
        if (settings.name == DeviceHealthPage.routeName &&
            widget.capabilities != null) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) => DeviceHealthPage(
              capabilities: widget.capabilities!,
              rollingScheduler: widget.rollingScheduler,
              notificationService: widget.notificationService,
            ),
          );
        }
        if (settings.name == BrandReliabilityChecklistPage.routeName &&
            widget.capabilities != null) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) => BrandReliabilityChecklistPage(
              capabilities: widget.capabilities!,
            ),
          );
        }
        if (settings.name == InboxPage.routeName) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) => InboxPage(
              cubit: _cubit,
              service: widget.notificationService,
              onOpenLink: _openLink,
            ),
          );
        }
        final arguments = settings.arguments;
        if (arguments is NotificationLink &&
            DemoNotificationCatalog.routes.contains(settings.name)) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) =>
                NotificationLinkPage(link: arguments),
          );
        }
        return null;
      },
      onUnknownRoute: (RouteSettings settings) {
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (BuildContext context) =>
              UnknownRoutePage(routeName: settings.name),
        );
      },
    );
  }
}
