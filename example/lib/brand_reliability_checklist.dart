import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// One brand entry in the reliability checklist.
///
/// Body steps are Arabic only - English technical terms live exclusively in
/// [termsEn] (rendered as a separate chips row, never inline in Arabic
/// sentences). Manual paths come from the Phase 1 catalog
/// (`docs/internal/oem-notification-scenarios-2026-12-10.md`).
///
/// Prioritisation basis, stated explicitly so it is not mistaken for a
/// survey result: **no pharmacist-survey list exists in this repo, so no
/// survey priority was invented.** Transsion is the sole [priority] entry
/// because the Phase 1 catalog marks it the highest priority for the Egypt
/// rollout and Infinix X6882 is the project's only verified-live device
/// family (device-matrix behaviors verified live on that device; the Phone
/// Master manual path itself remains community/manual evidence with no
/// public component verified, which is why its entry skips the OEM button).
/// Every other brand is labeled [researchOnly]. A future pharmacist survey
/// can override this priority. Samsung additionally carries the official
/// deeplink (see [termsEn]).
class BrandChecklistEntry {
  /// Creates one checklist entry.
  const BrandChecklistEntry({
    required this.brand,
    required this.titleAr,
    required this.stepsAr,
    required this.termsEn,
    this.stepDestinations = const <OemSettingsDestination?>[],
    this.stepNoTargetReasonsAr = const <String?>[],
    this.priority = false,
    this.researchOnly = true,
  });

  /// Brand family this entry describes.
  final DeviceBrand brand;

  /// Arabic title (brand name in Arabic).
  final String titleAr;

  /// Illustrated manual steps, Arabic body text only.
  final List<String> stepsAr;

  /// English technical terms, rendered as chips in a separate row.
  final List<String> termsEn;

  /// Optional per-step settings destinations, parallel to [stepsAr]
  /// (same length when non-empty). A null entry means the step cannot
  /// open a settings page through the existing opener; it must then
  /// carry a reason in [stepNoTargetReasonsAr]. Entries that leave this
  /// empty render their steps as plain text.
  final List<OemSettingsDestination?> stepDestinations;

  /// Optional per-step reasons, parallel to [stepsAr] (same length when
  /// non-empty). Non-null entries explain, in Arabic, why a step opens
  /// nothing and what the user does manually instead. Null for steps
  /// that open a destination.
  final List<String?> stepNoTargetReasonsAr;

  /// Catalog-prioritised entry (Egypt rollout priority; see the basis
  /// note on [BrandChecklistEntry]).
  final bool priority;

  /// Not survey-confirmed: treat the guidance as research-only.
  final bool researchOnly;

  /// Whether a community OEM autostart component may be attempted.
  /// Samsung is excluded: it has the official deeplink instead.
  bool get hasOemComponent => switch (brand) {
    DeviceBrand.xiaomi ||
    DeviceBrand.huawei ||
    DeviceBrand.honor ||
    DeviceBrand.oppo ||
    DeviceBrand.realme ||
    DeviceBrand.vivo => true,
    _ => false,
  };

  /// Whether the Samsung Never-sleeping-apps deeplink button applies.
  bool get hasSamsungDeeplink => brand == DeviceBrand.samsung;

  /// Whether the manual walkthrough leads (no component attempted).
  bool get leadsWithManualWalkthrough =>
      brand == DeviceBrand.transsion || brand == DeviceBrand.oneplus;
}

/// Checklist entries in display order (priority first, then catalog order).
const List<BrandChecklistEntry> brandChecklistEntries = <BrandChecklistEntry>[
  BrandChecklistEntry(
    brand: DeviceBrand.transsion,
    titleAr: 'إنفينيكس وتيكنو',
    priority: true,
    researchOnly: false,
    stepsAr: <String>[
      'افتح مدير الهاتف ثم صندوق الأدوات ثم إدارة البدء التلقائي',
      'اسمح للتطبيق بالبدء التلقائي من القائمة',
      'افتح إدارة التطبيقات ثم قائمة التطبيقات ثم اختر التطبيق',
      'ادخل على البطارية واسمح بنشاط الخلفية وأوقف إيقاف التطبيق عند الخمول',
    ],
    termsEn: <String>[
      'Phone Master',
      'Auto-start management',
      'Allow background activity',
      'Stop app when idle',
    ],
    // Steps 1-2 happen inside Phone Master itself: no verified public
    // component opens it (single-source Gist only, per the Phase 1
    // catalog) and no settings page performs the in-app autostart
    // toggle, so both carry an explicit manual reason instead of a
    // destination. Step 3 opens this app's App Info directly; step 4
    // opens battery-optimization settings (the platform handler falls
    // back to App Info when that page cannot be opened).
    stepDestinations: <OemSettingsDestination?>[
      null,
      null,
      OemSettingsDestination.appInfo,
      OemSettingsDestination.batteryOptimization,
    ],
    stepNoTargetReasonsAr: <String?>[
      'لا يمكن فتح مدير الهاتف تلقائيا من هنا لعدم وجود مكوّن موثّق؛ '
          'افتحه يدويا ثم صندوق الأدوات ثم إدارة البدء التلقائي.',
      'يتم هذا التبديل يدويا داخل مدير الهاتف بعد الخطوة السابقة؛ '
          'لا توجد صفحة إعدادات تفتحه تلقائيا.',
      null,
      null,
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.samsung,
    titleAr: 'سامسونج',
    stepsAr: <String>[
      'افتح الإعدادات ثم البطارية ثم حدود استخدام الخلفية',
      'أضف التطبيق إلى قائمة التطبيقات التي لا تنام أبدا',
      'افتح صفحة التطبيق في الإعدادات ثم البطارية واختر غير مقيد',
    ],
    termsEn: <String>[
      'Never sleeping apps',
      'Unrestricted',
      'Background usage limits',
      'Official deeplink',
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.xiaomi,
    titleAr: 'شاومي',
    stepsAr: <String>[
      'افتح الإعدادات ثم التطبيقات ثم إدارة التطبيقات ثم اختر التطبيق من القائمة',
      'شغّل خيار البدء التلقائي للتطبيق',
      'من صفحة التطبيق نفسها ادخل على موفر البطارية واختر بدون قيود',
    ],
    termsEn: <String>['Autostart', 'Battery saver', 'No restrictions'],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.huawei,
    titleAr: 'هواوي',
    stepsAr: <String>[
      'افتح الإعدادات ثم البطارية ثم تشغيل التطبيق',
      'اختر التطبيق وفعّل الإدارة اليدوية',
      'شغّل الخيارات الثلاثة معا: التشغيل التلقائي والتشغيل الثانوي والعمل في الخلفية',
    ],
    termsEn: <String>[
      'App launch',
      'Manage manually',
      'Auto-launch',
      'Secondary launch',
      'Run in background',
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.oppo,
    titleAr: 'أوبو',
    stepsAr: <String>[
      'افتح معلومات التطبيق من الإعدادات',
      'اسمح بالتشغيل التلقائي للتطبيق',
      'ادخل على استخدام البطارية واسمح بنشاط الخلفية',
    ],
    termsEn: <String>['Allow auto launch', 'Allow background activity'],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.vivo,
    titleAr: 'فيفو',
    stepsAr: <String>[
      'افتح الإعدادات ثم مزيد من الإعدادات ثم التطبيقات',
      'افتح البدء التلقائي وشغّل التطبيق',
      'ادخل على البطارية ثم استهلاك الطاقة المرتفع في الخلفية واسمح للتطبيق',
    ],
    termsEn: <String>['Autostart', 'High background power consumption'],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.honor,
    titleAr: 'هونر',
    stepsAr: <String>[
      'افتح الإعدادات ثم التطبيقات ثم تشغيل التطبيق',
      'أوقف الإدارة التلقائية للتطبيق',
      'شغّل الخيارات الثلاثة معا: التشغيل التلقائي والتشغيل الثانوي والعمل في الخلفية',
    ],
    termsEn: <String>[
      'App launch',
      'Manage automatically',
      'Auto-launch',
      'Secondary launch',
      'Run in background',
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.realme,
    titleAr: 'ريلمي',
    stepsAr: <String>[
      'افتح الإعدادات ثم البطارية ثم إعدادات توفير الطاقة',
      'ادخل على إدارة بطارية التطبيقات ثم اختر التطبيق',
      'شغّل السماح بالتشغيل التلقائي ونشاط المقدمة ونشاط الخلفية',
      'أوقف خيار تحسين استخدام البطارية للتطبيق',
    ],
    termsEn: <String>[
      'Allow auto-launch',
      'Allow foreground activity',
      'Allow background activity',
      'Optimize battery use',
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.oneplus,
    titleAr: 'ون بلس',
    stepsAr: <String>[
      'افتح الإعدادات ثم البطارية ثم تحسين البطارية ثم التحسين المتقدم',
      'أوقف التحسين العميق وتحسين وضع الاستعداد أثناء النوم',
      'من صفحة التطبيق اسمح بنشاط الخلفية والتشغيل التلقائي',
    ],
    termsEn: <String>[
      'Deep optimization',
      'Sleep standby optimization',
      'Allow background activity',
      'Allow auto launch',
    ],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.nokia,
    titleAr: 'نوكيا',
    stepsAr: <String>[
      'افتح الإعدادات ثم التطبيقات ثم اختر التطبيق',
      'ادخل على البطارية واختر غير مقيد إن ظهر الخيار',
      'أو افتح قائمة تحسين البطارية من الإعدادات واستثنِ التطبيق',
    ],
    termsEn: <String>['Battery optimization', 'Unrestricted'],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.google,
    titleAr: 'جوجل بكسل',
    stepsAr: <String>[
      'افتح الإعدادات ثم التطبيقات ثم اختر التطبيق',
      'ادخل على البطارية واختر غير مقيد إن ظهر الخيار',
      'أو افتح قائمة تحسين البطارية من الإعدادات واستثنِ التطبيق',
    ],
    termsEn: <String>['Battery optimization', 'Unrestricted'],
  ),
  BrandChecklistEntry(
    brand: DeviceBrand.other,
    titleAr: 'أجهزة أخرى',
    stepsAr: <String>[
      'افتح إعدادات التطبيق من صفحة معلومات التطبيق',
      'اسمح بنشاط الخلفية من إعدادات البطارية الخاصة بالتطبيق',
    ],
    termsEn: <String>['App info', 'Allow background activity'],
  ),
];
