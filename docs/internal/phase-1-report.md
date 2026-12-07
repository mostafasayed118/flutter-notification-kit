# Phase 1 report

Date: 2026-12-08
Branch: `feat/notification-kit`
Base: `master` at `5c6b68d`

## Scope delivered

Phase 1 builds the package core. All of it is local only and has no network,
push or Firebase dependency.

- `lib/src/models/`: `AppNotification` with the backend JSON contract and a
  stable positive 31 bit notification id, `NotificationKitConfig`,
  `NotificationChannelConfig`, `NotificationLink`,
  `NotificationPermissionStatus`, `ScheduledAppNotification`.
- `lib/src/core/`: `NotificationSchedulePolicy` for the iOS 64 pending limit,
  `NotificationScheduleTime` for wall clock conversion, `NotificationLogger`,
  the kit exception family, `NotificationLinkResolver`, and
  `LocalNotificationService` plus its `flutter_local_notifications` adapter.
- `lib/src/data/`: remote and local data source contracts, a Hive CE cache
  implementation and a remote first repository with cache fallback.
- `lib/src/domain/`: `NotificationRepository` and the `GetNotifications`,
  `MarkAsRead` and `GetUnreadCount` use cases.
- `lib/src/presentation/`: `NotificationsCubit` and its sealed state family.
- `lib/flutter_notification_kit.dart`: public barrel.

`lib/src/core/local_notification_service.dart` is the only library that
imports `flutter_local_notifications` and `permission_handler`.

## Resolved versions

Versions were re-checked on pub.dev while building. The newest `bloc` family
releases require Dart 3.14, while the installed toolchain is Flutter 3.47.5
with Dart 3.13.4, so the newest compatible releases are pinned.

| Package | Resolved |
| --- | --- |
| flutter_local_notifications | 23.0.4 |
| timezone | 0.11.2 |
| hive_ce | 2.24.0 |
| permission_handler | 13.1.1 |
| equatable | 3.0.0 |
| bloc | 9.2.2 |
| flutter_bloc | 9.1.2 |
| bloc_test | 10.0.1 |
| mocktail | 1.0.5 |
| flutter_lints | 6.0.0 |

`pubspec.lock` stays ignored for the package itself. The example lock file is
committed in Phase 2.

## Tests and coverage

full suite run after last code change: yes, local full run, 107 tests, 403/444 lines, 90.77 percent.

`flutter test --coverage` passes with 107 tests.

| Group | Tests |
| --- | --- |
| Models | 35 |
| Core helpers and link resolver | 11 |
| Data layer | 18 |
| Use cases | 3 |
| Notifications cubit | 8 |
| Local notification service adapter | 32 |

Coverage from the full run: 403 of 444 lines, 90.77 percent, above the 80
percent floor.

The adapter tests replace the plugin method channels with fakes. They exercise
the kit mapping, the iOS schedule limit, the exact alarm error translation,
launch links and tap links without testing the plugin internals.

## Gates

- `flutter analyze`: No issues found.
- `dart format --set-exit-if-changed lib test`: 0 files changed.

## Decisions and deviations

- The `bloc` family is pinned to the releases that support Dart 3.13.4 as
  recorded above. This is the planned compatibility pin, not a code change.
- The `prefer_initializing_formals` lint is disabled. The affected
  constructors take named private fields, which initializing formals cannot
  express.
- No device or emulator run happened in Phase 1. The adapter is covered
  against the plugin channel contract. Real platform behavior is verified in
  Phase 2 with the example app.
- The four generated wav files stay in `assets/sounds/` and are not part of
  this commit. They move into the example app in Phase 2.
- The Android 500 alarm limit is documented, not enforced. Only the iOS 64
  pending limit has a runtime guard, as required.
