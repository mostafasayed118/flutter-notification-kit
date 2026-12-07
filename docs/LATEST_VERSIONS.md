# احدث اصدارات الـ Packages - مفحوصة من pub.dev

تاريخ الفحص: 2026-12-06. القاعدة (قرار الفريق): كل الـ packages المستخدمة
لازم تكون احدث اصدار. الاصدارات هنا هي الاحدث في تاريخ الفحص، والـ agent
يعيد فحصها قبل التثبيت، ويثبت ما يجده، ويسجل ما ثبته، ويلتزم بـ pubspec.lock.

ملاحظة التوفيق بين "احدث اصدار" و"تثبيت الاصدارات": الاحدث يتحل وقت
الاعداد، وبعدها pubspec.lock يتسجل (commit) فكل اجهزة الفريق تستخدم نفس
الاصدارات بالظبط، واي تحديث لاحق يبقى PR مستقل.

## الاشعارات والاختبار (ميزة الاشعارات)

| Package | احدث اصدار 2026-12-06 | ملاحظة |
|---|---|---|
| flutter_local_notifications | 23.0.4 | يحتاج Flutter >= 3.44 و Dart ^3.12 |
| timezone | 0.11.2 | مع flutter_local_notifications للجدولة |
| mocktail | 1.0.5 | للـ mocks في الاختبار |
| bloc_test | 10.0.1 | لاختبار الـ Cubit |
| flutter_secure_storage | 11.2.0 | للتوكن، يحتاج Flutter >= 3.19 |
| hive_ce | 2.24.0 | للكاش، وليس hive الاصلي |
| hive_ce_flutter | 2.6.0 | مع hive_ce |

## باقي خطة الشهر الاول

| Package | احدث اصدار 2026-12-06 | ملاحظة |
|---|---|---|
| permission_handler | 13.0.2 | يحتاج Flutter >= 3.24 |
| go_router | 18.1.5 | يحتاج Flutter >= 3.44 |
| dio | 5.11.1 | |
| retrofit | 4.10.0 | مع retrofit_generator و build_runner |
| get_it | 9.3.0 | |
| flutter_image_compress | 2.5.1 | |
| skeletonizer | 3.0.0 | يحتاج Flutter >= 3.32 |
| connectivity_plus | 7.3.2 | |
| intl | 0.20.3 | |
| flutter_lints | 6.0.0 | او very_good_analysis حسب قرار السينيور |

## لا تستخدم (مهم)

| Package | السبب |
|---|---|
| firebase_messaging | الـ Push ملغي بقرار الفريق |
| flutter_app_badger 1.5.0 | اخر اصدار يشترط Dart اقل من 3.0، لا يعمل مع Dart 3 |
| app_badge 0.0.2 | نفس المشكلة: Dart اقل من 3.0، لا يعمل مع Dart 3 |
| hive (الاصلي) | متوقف من 2022، البديل hive_ce |

## الـ Badge

لا توجد package محدثة لـ Dart 3 تعمل شارة ايقونة التطبيق (launcher badge)
على Android. الحل المعتمد:

- iOS: رقم الشارة من flutter_local_notifications نفسه
  (badgeNumber في iOSNotificationDetails).
- Android: الشارة تعتمد على الـ launcher والنظام، ولا package محدثة
  تتحكم فيها. لا يبنى عليها اختبار حاسم.
- داخل التطبيق (شارة عدد غير المقروء على جرس الاشعارات): ودجت مخصص،
  او package `badges` 4.0.1 (Dart ^3.13) وهي ودجت داخل التطبيق فقط،
  وليست شارة ايقونة نظام.
