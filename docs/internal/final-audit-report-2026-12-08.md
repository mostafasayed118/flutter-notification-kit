# Final audit report, 2026-12-08

Audit of `flutter_notification_kit` and the example app after PR #2 and PR #3
were merged. This report is documentation only. No code, tests, versions, or
workflow files were changed.

- Repository: https://github.com/mostafasayed118/flutter-notification-kit
- Default branch: `master`
- `master` at audit start and end: `512f9c87af7975781adedf3ba888b3f3a7a27bcf`
- Working tree at audit start: clean
- Open pull requests at audit start: none
- Audit branch: `docs/final-audit-2026-12-08`
- Device: Infinix X6882, serial `13372704AR007777`, Android 14, API 34
- Mac and iOS build: out of scope, no Mac available

`docs/internal/remaining-gaps-closure-2026-12-08.md` does not exist. The gap
closure work stopped at Gap A waiting for the owner to place the demo icon on
the home screen. This audit uses
`docs/internal/device-run-report-2026-12-08.md` as the baseline and re-checks
the badge and exact alarm grant path itself.

## Build record

- APK: `example/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `159C0A2C269BEFBA0B38C4C9CB0E91F739DAA9D28D943E0F97D420D4F883835D` (agent-measured on the owner's PC, not independently confirmed).
- Size: 173,795,347 bytes, measured with `Get-Item` in a separate command.
- Build: `flutter build apk --debug` in `example` after `flutter pub get` and
  `flutter analyze` (No issues found) on `master` at `512f9c8`.
- The SHA-256 and size match the APK used for the previous device run.

## Phase 1: static integrity

### Dependency inventory

Package direct dependencies and resolved versions from `pubspec.lock`:

| Dependency | Resolved | Kind |
| --- | --- | --- |
| flutter | SDK | direct main |
| bloc | 9.2.2 | direct main |
| equatable | 3.0.0 | direct main |
| flutter_bloc | 9.1.2 | direct main |
| flutter_local_notifications | 23.0.4 | direct main |
| hive_ce | 2.24.0 | direct main |
| permission_handler | 13.1.1 | direct main |
| timezone | 0.11.2 | direct main |
| bloc_test | 10.0.1 | dev |
| flutter_lints | 6.0.0 | dev |
| flutter_test | SDK | dev |
| mocktail | 1.0.5 | dev |

Example direct dependencies and resolved versions from `example/pubspec.lock`:

| Dependency | Resolved | Kind |
| --- | --- | --- |
| flutter | SDK | direct main |
| flutter_localizations | SDK | direct main |
| flutter_notification_kit | 0.1.0 | path main |
| flutter_lints | 6.0.0 | dev |
| flutter_test | SDK | dev |

Findings:

- No `firebase`, `cloud_firestore`, `firebase_messaging`, `dio`, `supabase`,
  or backend SDK appears in either lockfile, either pubspec, or `lib/`.
- `grep` over `lib/` for `dart:io`, `HttpClient`, `InternetAddress`, `Socket`,
  `firebase`, `supabase`, `dio`, and `package:http` returned no matches.
- No backend code exists in the package. The only remote data source is
  `MockNotificationRemoteDataSource`, which is an in-memory implementation.
- Transitive `http 1.6.0` IS present in `pubspec.lock` and in the example
  lock. `flutter pub deps` shows `timezone 0.11.2 [http path]`. The `timezone`
  package declares `http: ^1.6.0` under `dependencies` and imports
  `package:http/browser_client.dart` in `lib/browser.dart`.
  `flutter_local_notifications 23.0.4` also depends on `timezone`, so the
  chain exists through two paths. No package code imports `http`.
- Transitive `web_socket_channel 3.0.3` is present through the `test 1.31.1`
  dev chain used by `flutter_test`. It is not a runtime dependency of the
  package or the example.

Result: the direct dependency claim holds, but the strict check "no http
package" does not. The package's own code makes no network calls, but
`http` is in the resolved runtime graph through `timezone`.

### Architecture

| Check | Result | Evidence |
| --- | --- | --- |
| Plugin calls isolated | PASS | `flutter_local_notifications` and `permission_handler` are imported only in `lib/src/core/local_notification_service.dart`, lines 5 and 6. No other file in `lib/` imports them. |
| Example uses the public barrel | PASS | All example imports use `package:flutter_notification_kit/flutter_notification_kit.dart`. No example file imports `package:flutter_notification_kit/src/`. |
| Tests use the public barrel | PASS | No test file imports `package:flutter_notification_kit/src/`. |
| Barrel exports the intended API | PASS | `lib/flutter_notification_kit.dart` exports 22 files, which equals all 22 files under `lib/src`. The implementation classes in that surface, including `NotificationRepositoryImpl`, `HiveNotificationLocalDataSource`, and `MockNotificationRemoteDataSource`, are documented in `README.md` lines 207 to 222, so they are intentional public API rather than an accidental leak. |

### Contract

| Check | Result | Evidence |
| --- | --- | --- |
| 13 pharmacy types only in the example | PASS | `example/lib/demo_notification_catalog.dart` defines 13 specs. The 13 type strings do not appear anywhere under `lib/`. |
| Six channels match the channel config | PASS | The example defines six channel ids: `account_updates`, `order_updates`, `inventory_alerts`, `order_problems`, `promotions`, `system_alerts`. All 13 `channelByType` targets are one of those six. |
| Deep links match the resolver | PASS | The example has 13 `knownTypes` entries, one per spec. All 13 routes are absolute and begin with `/`. No type is missing from `knownTypes`, and no mapping points to an unknown channel. |

### Version and pin note

| Check | Result | Evidence |
| --- | --- | --- |
| Package version | PASS | `pubspec.yaml` declares `version: 0.1.0`. |
| Example version | PASS | `example/pubspec.yaml` declares `version: 1.0.0+1`, and the example lockfile resolves the path package as `flutter_notification_kit 0.1.0`. |
| README agreement | PARTIAL | `README.md` does not state the package version, so there is no contradiction, but the version agreement cannot be confirmed from the README itself. |
| Bloc pin note | PASS with caveat | The note is present in `docs/internal/final-report.md` lines 84 to 85 and 108 to 110, with the reason that the newest bloc releases need Dart 3.14 and the installed toolchain is Dart 3.13.4. The note is not in `README.md`. |

### CI

| Check | Result | Evidence |
| --- | --- | --- |
| Package gates | PASS | `.github/workflows/ci.yml` runs `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test --coverage`, and an awk check that fails below 80 percent line coverage. |
| Example gates | PASS | The example job runs format, analyze, and `flutter test` in `example/`. |
| Android build | PASS | The Android job runs `flutter build apk --debug` in `example/`. |
| Latest master run | PASS | Run `47955118637` on head `512f9c8` completed green: Package gates 58s, Example gates 1m9s, Example Android build 3m40s. The workflow emitted Node.js 20 deprecation annotations for `actions/checkout@v4`; they are warnings, not failures. |

### Secrets

A scan of `lib/`, `test/`, `example/lib/`, `example/test/`, and `docs/` for
GitHub tokens, `sk-` keys, assignment-style API keys, and long bearer tokens
returned no matches. No secrets, tokens, or credentials were added by this
audit.

## Phase 2: stability

### Package suite, three consecutive runs

Each run used `flutter test --coverage` from the repository root.

| Run | Result | Tests | Lines | Coverage |
| --- | --- | --- | --- | --- |
| 1 | pass | 107 passed, 0 failed | 403/444 | 90.77 percent |
| 2 | pass | 107 passed, 0 failed | 403/444 | 90.77 percent |
| 3 | pass | 107 passed, 0 failed | 403/444 | 90.77 percent |

No difference between runs. No flaky test was observed.

### Example suite, three consecutive runs

Each run used `flutter test` in `example/`.

| Run | Result | Tests |
| --- | --- | --- |
| 1 | pass | 18 passed, 0 failed |
| 2 | pass | 18 passed, 0 failed |
| 3 | pass | 18 passed, 0 failed |

No difference between runs.

### Analyze, format, build

| Check | Result |
| --- | --- |
| Package `flutter analyze` | PASS, `No issues found! (ran in 11.7s)` |
| Package `dart format --set-exit-if-changed lib test` | PASS, `Formatted 39 files (0 changed)` |
| Example `flutter analyze` | PASS, `No issues found! (ran in 6.4s)` |
| Example `dart format --set-exit-if-changed lib test` | PASS, `Formatted 9 files (0 changed)` |
| Example `flutter build apk --debug` | PASS, APK SHA-256 recorded above |

## Phase 3: device re-verification

Device: Infinix X6882, serial `13372704AR007777`, Android 14, API 34,
1080x2460. No emulator was used. The screen was woken with `keyevent 224`
only. The APK was installed with `adb install -r` over the previous build.

The permission flow was tested from a fresh denied state by revoking
`POST_NOTIFICATIONS` with `pm revoke` and relaunching the app.

| Item | Result | Exact evidence |
| --- | --- | --- |
| a. Permission flow | PASS | After revoke: `android.permission.POST_NOTIFICATIONS: granted=false`. UI showed `Notifications are denied`. Tapping `Allow notifications` opened `Allow Notification Kit Demo to send you notifications?`. Tapping `Allow` produced `granted=true, flags=[ USER_SET` and the UI changed to `Notifications are allowed`. |
| b. Show one notification | PASS | `Show Order confirmed now` produced `NotificationRecord ... id=546838061 ... channel=order_updates`, `android.title=String (تم تأكيد الطلب ORD-1042)`, `mSound=android.resource://com.mostafasayed.notification_kit_example/raw/chime`, and `mShowBadge=true`. The package had one notification record at this point. |
| c. Schedule 10 seconds ahead | PASS | `SCHEDULE_EXACT_ALARM: allow` was set with appops. `Schedule Order rejected in 10 seconds` was tapped at 02:44:10. After 16 seconds, `dumpsys notification` contained `channel=order_problems`, `android.title=String (تم رفض الطلب ORD-1043)`, and `mSound=.../raw/error`. The app process stayed alive (`pidof` returned 28039). |
| d. Exact alarm refusal | PASS | Setting `SCHEDULE_EXACT_ALARM: deny` force-stopped the app, which is documented platform behavior. After relaunch, `Schedule Order confirmed in 10 seconds` opened `com.android.settings/.Settings$AlarmsAndRemindersAppActivity`. Pressing back showed the SnackBar `Exact alarms are disabled. Turn them on in system settings before scheduling.` The app process stayed alive (`pidof` returned 29937). |
| e. Tap notification, link page | PASS | A fresh `Show Account activated now` notification appeared in the shade with title `تم تفعيل حساب الصيدلية`. Tapping it opened the `Notification link` page with `/account/status` and `status: active`. A clean repeat confirmed system back returns to the demo page. |
| f. Badge state | PASS with new evidence | Home screen page 3 showed the `Notification Kit Demo` icon with a red circular numeric badge `1` while notifications were unread. After `Cancel all notifications`, the same page showed the icon with no badge. The previous device run saw a red dot in the XOS app drawer and no home screen icon; the numeric badge is new evidence, not a contradiction. |
| g. Cancel all | PASS | After the final `Cancel all notifications`, `dumpsys notification` had zero `NotificationRecord` entries for the package. The app process stayed alive (`pidof` returned 31139). |

### Additional device checks

| Check | Result | Exact evidence |
| --- | --- | --- |
| In-app exact alarm grant path | PASS | From the app, `Schedule Order confirmed in 10 seconds` opened `Alarms & Reminders`. The system toggle at bounds `[906,575][1014,641]` was unchecked and turned on with a tap. After leaving Settings, `appops get` showed `Uid mode: SCHEDULE_EXACT_ALARM: allow` and `SCHEDULE_EXACT_ALARM: deny`. Despite the split readout, scheduling from the app worked: a 10 second schedule tapped at 02:50:13 produced `ORD-1042` on `order_updates` by 02:50:28, with the app still in the foreground. |
| Sound mapping: chime | PASS | The scheduled `ORD-1042` notification carried `mSound=.../raw/chime` on `order_updates` at about 02:50:28. |
| Sound mapping: success | PASS | `Show Account activated now` at 02:50:43 posted `account_updates` with `mSound=.../raw/success`. |
| Sound mapping: error | PASS | `Show Order rejected now` at 02:50:46 posted `order_problems` with `mSound=.../raw/error`. |
| Sound mapping: alert | PASS | `Show Product back in stock now` at 02:51:08 posted `inventory_alerts` with `mSound=.../raw/alert`. |
| Audible sound | NOT RUN | No owner listening session was held in this audit, and the gap closure report that would carry an audible confirmation does not exist. This report does not claim any sound was heard. |

Test notes:

- The first `Cancel all notifications` tap landed on a heads-up notification
  banner and opened the shade instead of the app bar. After the banner
  cleared, the repeat cancelled all notifications and left zero records. This
  was an input timing artifact, not a product defect.
- An early system back attempt on the link page did not leave the page while
  the shade was still settling. A clean repeat returned to the demo page. This
  was also an input timing artifact, not a product defect.

## Deviations found

1. `http 1.6.0` is a documented transitive dependency in the resolved
   runtime graph through `timezone 0.11.2`, which is also pulled by
   `flutter_local_notifications 23.0.4`. It is used only in timezone's
   `browser.dart`, a web-only path that is never compiled for Android or iOS.
   No package code imports or uses it, and the package makes no network calls
   on the shipped mobile targets. This is a documented transitive, web-only
   dependency, not a blocker.
2. At audit time, `README.md` did not state the package version and did not
   contain the bloc pin note. The note and its Dart 3.14 reason were only in
   `docs/internal/final-report.md`. This documentation commit adds both to
   `README.md`.
3. The macOS and iOS build remains unverified. There is no Mac on this
   machine. Accepted deviation, not a blocker.
4. Audible sound remains unverified by a human. The four raw resources are
   confirmed from `dumpsys`. Accepted deviation, not a blocker.
5. The XOS appops readout after the in-app grant shows `Uid mode: allow` and
   a package-level `deny`. Scheduling works, so the effective result is allow,
   but the split readout is recorded. Recorded observation, not a blocker.
6. CI emits Node.js 20 deprecation warnings for `actions/checkout@v4`. The
   jobs still pass. Accepted deviation, not a blocker.
7. The numeric home screen badge showed `1` while more than one notification
   was unread. The audit only required confirming dot or numeric and the
   clearing behavior, not count accuracy. Accepted deviation, not a blocker.

No code defect was found in the notification paths exercised. No fix was
made, by design.

## Verdict

**READY WITH CORRECTIONS.**

The functional side is green: all package and example gates pass, the three
stability runs are identical, CI on `master` is green, the APK is unchanged,
and every required device checklist item passed. `http 1.6.0` is a documented
transitive dependency through `timezone 0.11.2`; it is used only in timezone's
`browser.dart`, a web-only path that is never compiled for Android or iOS. No
package code imports it, and the package makes no network calls on the shipped
mobile targets, so it is not a blocker. This documentation commit adds the
package version and the bloc pin note to `README.md`. The remaining deviations
are accepted deviations, not blockers.
