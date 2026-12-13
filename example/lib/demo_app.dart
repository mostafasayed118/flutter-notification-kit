// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/core/notification_rolling_scheduler.dart';
import 'package:flutter_notification_kit/src/data/datasources/mock_notification_remote_data_source.dart';

import 'demo_notification_catalog.dart';
import 'inbox_pull_trigger.dart';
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
    this.enableInboxPullTriggers = false,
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

  /// Whether inbox pull triggers (app open, foreground resume, periodic
  /// foreground sync) are wired. `main` enables them; tests opt in
  /// explicitly so the pending timer stays under test control.
  final bool enableInboxPullTriggers;

  @override
  State<NotificationKitDemoApp> createState() => _NotificationKitDemoAppState();
}

class _NotificationKitDemoAppState extends State<NotificationKitDemoApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final NotificationsCubit _cubit;
  InboxPullTrigger? _pullTrigger;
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
    if (widget.enableInboxPullTriggers) {
      _pullTrigger = InboxPullTrigger(pull: _pullInbox);
      WidgetsBinding.instance.addObserver(this);
      _pullTrigger!.handleForeground();
    }
    unawaited(_bootstrap());
  }

  /// One inbox pull through the existing cubit load path. Success means
  /// the sync completed: a fresh loaded state, or a genuinely empty
  /// result. A stale (cache-served) or error state counts as a failure
  /// for backoff purposes; the last good data stays visible either way.
  Future<bool> _pullInbox() async {
    await _cubit.load();
    final state = _cubit.state;
    if (state is NotificationsLoaded) {
      return !state.isStale;
    }
    return state is NotificationsEmpty;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _pullTrigger?.handleForeground();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _pullTrigger?.handleBackground();
      case AppLifecycleState.inactive:
        break;
    }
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
    // Allowlist first: a payload link may only open the catalog routes.
    // Privileged internal screens (device health, inbox shell, brand
    // checklist) and unknown routes never open from a payload.
    if (!DemoNotificationCatalog.routes.contains(link.route)) {
      return;
    }
    _activeLink = link;
    try {
      final rawId = link.arguments['notificationId'];
      final notificationId = switch (rawId) {
        int value => value,
        String value => stableNotificationId(value),
        _ => null,
      };
      if (notificationId != null) {
        await widget.rollingScheduler?.recordFired(notificationId);
      }
      await navigator.pushNamed(link.route, arguments: link);
    } finally {
      if (_activeLink == link) {
        _activeLink = null;
      }
    }
  }

  @override
  void dispose() {
    if (_pullTrigger != null) {
      WidgetsBinding.instance.removeObserver(this);
      _pullTrigger!.dispose();
    }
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
        cubit: _cubit,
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
              rollingScheduler: widget.rollingScheduler,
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
