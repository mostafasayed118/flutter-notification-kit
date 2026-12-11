import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// Audience of a demo notification.
enum DemoAudience { pharmacist, patient }

/// One of the 13 pharmacy notification types used by the example app.
///
/// These types are demo configuration only. The package itself treats the
/// notification type as an application defined string.
class DemoNotificationSpec {
  /// Creates a demo type description.
  const DemoNotificationSpec({
    required this.type,
    required this.label,
    required this.title,
    required this.body,
    required this.route,
    required this.audience,
    required this.icon,
    this.arguments = const <String, Object?>{},
  });

  /// Application defined type string.
  final String type;

  /// Short English label used by the demo screen.
  final String label;

  /// Notification title, in Arabic.
  final String title;

  /// Notification body, in Arabic.
  final String body;

  /// Absolute in app route opened when the notification is tapped.
  final String route;

  /// Route arguments carried by the payload.
  final Map<String, Object?> arguments;

  /// Whether the event targets a pharmacist or a patient.
  final DemoAudience audience;

  /// Icon shown by the demo screen.
  final IconData icon;

  /// Identifier of the related order, request, product or alert.
  String? get relatedId {
    final value =
        arguments['orderId'] ??
        arguments['requestId'] ??
        arguments['productId'] ??
        arguments['alertId'] ??
        arguments['promotionId'];
    return value?.toString();
  }

  /// Deep link payload in the format understood by the kit.
  String get payload => jsonEncode(<String, Object?>{
    'route': route,
    if (arguments.isNotEmpty) 'arguments': arguments,
  });

  /// Builds the notification shown by the example.
  AppNotification toAppNotification({String? id, DateTime? createdAt}) {
    return AppNotification(
      id: id ?? 'demo-$type',
      title: title,
      body: body,
      type: type,
      relatedId: relatedId,
      createdAt: createdAt ?? DateTime.now(),
      payload: payload,
    );
  }
}

/// The 13 documented pharmacy notification types and their demo channels.
class DemoNotificationCatalog {
  const DemoNotificationCatalog._();

  /// Demo notification types, pharmacist types first.
  static const List<DemoNotificationSpec> specs = <DemoNotificationSpec>[
    DemoNotificationSpec(
      type: 'account_status',
      label: 'Account activated',
      title: 'تم تفعيل حساب الصيدلية',
      body: 'حساب صيدلية النور اتفعل. تقدر تبدأ تستقبل طلبات المرضى.',
      route: '/account/status',
      arguments: <String, Object?>{'status': 'active'},
      audience: DemoAudience.pharmacist,
      icon: Icons.verified_user_outlined,
    ),
    DemoNotificationSpec(
      type: 'order_confirmed',
      label: 'Order confirmed',
      title: 'تم تأكيد الطلب ORD-1042',
      body: 'المخزن أكد طلبك. جاري تجهيز الأصناف.',
      route: '/orders/ORD-1042',
      arguments: <String, Object?>{'orderId': 'ORD-1042'},
      audience: DemoAudience.pharmacist,
      icon: Icons.receipt_long_outlined,
    ),
    DemoNotificationSpec(
      type: 'order_rejected',
      label: 'Order rejected',
      title: 'تم رفض الطلب ORD-1043',
      body: 'المخزن رفض الطلب بسبب عدم توفر صنفين. راجع التفاصيل.',
      route: '/orders/ORD-1043',
      arguments: <String, Object?>{'orderId': 'ORD-1043'},
      audience: DemoAudience.pharmacist,
      icon: Icons.cancel_outlined,
    ),
    DemoNotificationSpec(
      type: 'order_quantities_updated',
      label: 'Quantities updated',
      title: 'المخزن عدل كميات الطلب ORD-1044',
      body: 'اتعدلت كمية صنفين في الطلب. راجع الكميات الجديدة قبل التأكيد.',
      route: '/orders/ORD-1044',
      arguments: <String, Object?>{'orderId': 'ORD-1044'},
      audience: DemoAudience.pharmacist,
      icon: Icons.format_list_numbered,
    ),
    DemoNotificationSpec(
      type: 'order_status_changed',
      label: 'Order status changed',
      title: 'حالة الطلب ORD-1045 اتغيرت',
      body: 'الطلب بقى قيد التجهيز. هنبلغك أول ما يتشحن.',
      route: '/orders/ORD-1045',
      arguments: <String, Object?>{'orderId': 'ORD-1045'},
      audience: DemoAudience.pharmacist,
      icon: Icons.local_shipping_outlined,
    ),
    DemoNotificationSpec(
      type: 'cart_price_changed',
      label: 'Cart price changed',
      title: 'سعر صنف في السلة اتغير',
      body: 'سعر أموكسيسيلين 500 اتغير. راجع السلة قبل تأكيد الطلب.',
      route: '/cart',
      arguments: <String, Object?>{'productId': 'AMX-500'},
      audience: DemoAudience.pharmacist,
      icon: Icons.price_change_outlined,
    ),
    DemoNotificationSpec(
      type: 'product_back_in_stock',
      label: 'Product back in stock',
      title: 'أموكسيسيلين 500 متوفر تاني',
      body: 'الصنف اللي طلبت نبهك عند توفره رجع للمخزن.',
      route: '/products/AMX-500',
      arguments: <String, Object?>{'productId': 'AMX-500'},
      audience: DemoAudience.pharmacist,
      icon: Icons.inventory_2_outlined,
    ),
    DemoNotificationSpec(
      type: 'promotion',
      label: 'Approved promotion',
      title: 'عرض جديد من مخزن الشفاء',
      body: 'خصم 15% على المضادات الحيوية لمدة أسبوع.',
      route: '/promotions',
      arguments: <String, Object?>{'promotionId': 'PROMO-15'},
      audience: DemoAudience.pharmacist,
      icon: Icons.local_offer_outlined,
    ),
    DemoNotificationSpec(
      type: 'dispute_reply',
      label: 'Dispute reply',
      title: 'رد جديد على اعتراضك',
      body: 'المخزن رد على اعتراض الطلب ORD-1046. راجع سجل الاعتراض.',
      route: '/orders/ORD-1046/disputes',
      arguments: <String, Object?>{'orderId': 'ORD-1046'},
      audience: DemoAudience.pharmacist,
      icon: Icons.support_agent_outlined,
    ),
    DemoNotificationSpec(
      type: 'system_alert',
      label: 'Pharmacist system alert',
      title: 'تنبيه مهم من النظام',
      body: 'الصيانة المجدولة يوم الجمعة من 2 لـ 4 صباحا.',
      route: '/system-alerts/PH-1',
      arguments: <String, Object?>{'alertId': 'PH-1'},
      audience: DemoAudience.pharmacist,
      icon: Icons.campaign_outlined,
    ),
    DemoNotificationSpec(
      type: 'pharmacy_reply',
      label: 'Pharmacy reply',
      title: 'رد جديد من صيدلية النور',
      body: 'الصيدلية أكدت توفر 3 أصناف من طلبك. راجع الرد واختر صيدلية.',
      route: '/patient/orders/REQ-2081',
      arguments: <String, Object?>{'requestId': 'REQ-2081'},
      audience: DemoAudience.patient,
      icon: Icons.storefront_outlined,
    ),
    DemoNotificationSpec(
      type: 'patient_order_status_changed',
      label: 'Patient order updated',
      title: 'حالة طلبك REQ-2082 اتغيرت',
      body: 'طلبك بقى قيد التجهيز عند صيدلية النور.',
      route: '/patient/orders/REQ-2082',
      arguments: <String, Object?>{'requestId': 'REQ-2082'},
      audience: DemoAudience.patient,
      icon: Icons.assignment_outlined,
    ),
    DemoNotificationSpec(
      type: 'patient_system_alert',
      label: 'Patient system alert',
      title: 'تنبيه مهم لحسابك',
      body: 'فعّل التنبيهات عشان توصلك ردود الصيدليات أول ما تنزل.',
      route: '/system-alerts/PT-2',
      arguments: <String, Object?>{'alertId': 'PT-2'},
      audience: DemoAudience.patient,
      icon: Icons.notifications_active_outlined,
    ),
  ];

  /// Routes used by the demo notification types.
  static final Set<String> routes = <String>{
    for (final spec in specs) spec.route,
  };

  /// Kit configuration used by the example.
  ///
  /// The four demo sounds are bundled by the example app, not by the package.
  static const NotificationKitConfig config = NotificationKitConfig(
    androidIcon: 'ic_stat_notification_kit',
    channels: <NotificationChannelConfig>[
      NotificationChannelConfig(
        id: 'account_updates',
        name: 'Account updates',
        description: 'Pharmacy account activation and rejection',
        soundName: 'success',
        importance: NotificationImportance.high,
      ),
      NotificationChannelConfig(
        id: 'order_updates',
        name: 'Order updates',
        description: 'Order confirmation, status changes and pharmacy replies',
        soundName: 'chime',
        importance: NotificationImportance.high,
      ),
      NotificationChannelConfig(
        id: 'inventory_alerts',
        name: 'Inventory alerts',
        description: 'Quantity changes, price changes and stock availability',
        soundName: 'alert',
        importance: NotificationImportance.high,
      ),
      NotificationChannelConfig(
        id: 'order_problems',
        name: 'Order problems',
        description: 'Rejected orders and dispute replies',
        soundName: 'error',
        importance: NotificationImportance.high,
      ),
      NotificationChannelConfig(
        id: 'promotions',
        name: 'Promotions',
        description: 'Approved warehouse promotions',
        soundName: 'chime',
      ),
      NotificationChannelConfig(
        id: 'system_alerts',
        name: 'System alerts',
        description: 'Important system notices',
        soundName: 'alert',
        importance: NotificationImportance.max,
      ),
    ],
    defaultChannelId: 'order_updates',
    timeZoneName: 'Africa/Cairo',
    channelByType: <String, String>{
      'account_status': 'account_updates',
      'order_confirmed': 'order_updates',
      'order_rejected': 'order_problems',
      'order_quantities_updated': 'inventory_alerts',
      'order_status_changed': 'order_updates',
      'cart_price_changed': 'inventory_alerts',
      'product_back_in_stock': 'inventory_alerts',
      'promotion': 'promotions',
      'dispute_reply': 'order_problems',
      'system_alert': 'system_alerts',
      'pharmacy_reply': 'order_updates',
      'patient_order_status_changed': 'order_updates',
      'patient_system_alert': 'system_alerts',
    },
    knownTypes: <String>{
      'account_status',
      'order_confirmed',
      'order_rejected',
      'order_quantities_updated',
      'order_status_changed',
      'cart_price_changed',
      'product_back_in_stock',
      'promotion',
      'dispute_reply',
      'system_alert',
      'pharmacy_reply',
      'patient_order_status_changed',
      'patient_system_alert',
    },
  );
}
