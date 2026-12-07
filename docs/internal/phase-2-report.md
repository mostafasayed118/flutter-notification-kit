# Phase 2 report

Date: 2026-12-08
Branch: `feat/notification-kit`
Base: `master` at `5c6b68d`

## Scope delivered

Phase 2 adds the example app that drives the package on a device, plus the
platform setup the local notification plugin needs.

- `example/lib/demo_notification_catalog.dart`: the 13 pharmacy types, 10
  pharmacist and 3 patient, mapped onto 6 Android channels, with Arabic title
  and body copy, routes, route arguments and payloads. This catalog is demo
  configuration only. The package itself has no pharmacy types.
- `example/lib/pages/notification_demo_page.dart`: permission status and
  explanation, Android 13 runtime request, Open settings after permanent
  denial, show and schedule actions per type, iOS badge counter, exact alarm
  preflight, cancel all, and failure snackbars.
- `example/lib/demo_app.dart` and `example/lib/main.dart`: app level navigator
  key, initial link handling on cold start, stream subscription for links that
  arrive while running, and the `/notification-link` stand in route.
- `example/lib/pages/notification_link_page.dart`: shows the route and
  arguments received from a tapped notification.
- `example/test/`: catalog, screen, and app level widget tests with a fake
  `LocalNotificationService`.
- `example/android/`: `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`, plugin
  scheduled and boot receivers, core library desugaring, `compileSdk` 37, and
  the white `ic_stat_notification_kit` status bar icon.
- `example/ios/`: the four wav files added to the Runner resource phase, and
  the `UNUserNotificationCenter` delegate set with the snippet published in the
  plugin README for UIScene apps.
- `example/README.md`: run instructions, sound placement, permission flow,
  exact alarms, the iOS 64 limit, Samsung 500 alarms, OEM background caveats,
  iOS badge behavior, and the Android launcher badge caveat.
- `tools/generate_sounds.py`: now writes the wav files into
  `example/ios/Runner/` instead of root `assets/sounds/`.

The example depends on the package through a path dependency. It adds no push,
Firebase, backend, or network code.

## Resolved versions

The example adds no third party pub.dev dependency. It adds the Flutter SDK
localizations package and the local package path dependency.

| Dependency | Resolved |
| --- | --- |
| flutter_notification_kit | 0.1.0, path `..` |
| flutter_localizations | SDK |
| intl, transitively | 0.20.3 |

`example/pubspec.lock` is committed because the example is an application. The
package lock file stays ignored.

## Tests and coverage

full suite run after last code change: yes, package suite re-run after the sound move, 107 tests, 403/444 lines, 90.77 percent.

Example suite: `flutter test` passes with 18 tests.

| Group | Tests |
| --- | --- |
| Demo catalog contract | 5 |
| Demo page behavior | 9 |
| Demo app link lifecycle | 4 |

Package suite re-run after the sound move: `flutter test --coverage` passes with
107 tests and 403 of 444 lines, 90.77 percent, above the 80 percent floor.

The screen tests cover all 13 types being listed, show with an incrementing iOS
badge number, permission explanation and request, settings after permanent
denial, scheduling 10 seconds ahead, exact alarm grant and refusal, cancel all,
and a service failure that must not crash the screen. The app tests cover cold
start links, no link, a link that arrives while running, and initialization
failure.

## Gates

- Package `flutter analyze`: No issues found.
- Package `dart format --set-exit-if-changed lib test`: 0 files changed.
- Example `flutter analyze`: No issues found.
- Example `dart format --set-exit-if-changed lib test`: 0 files changed.
- `flutter test` in `example`: 18 passed.
- `flutter build apk --debug` in `example`: built
  `build/app/outputs/flutter-apk/app-debug.apk`. The APK contains
  `res/raw/chime.mp3`, `success.mp3`, `alert.mp3`, `error.mp3` and
  `res/drawable/ic_stat_notification_kit.xml`.

## Decisions and deviations

- `compileSdk` is raised to 37 for the example only. The plugin pulls
  `androidx.core 1.19.0`, which refuses to compile against 36. `targetSdk` and
  `minSdk` stay on the Flutter defaults.
- iOS changes are source reviewed only. This machine is Windows, so no iOS
  build, simulator run, or Xcode resource phase validation happened. The
  `project.pbxproj` entries were added by hand and need one macOS build before
  the example is shipped as an iOS demo.
- No device run happened in Phase 2. The Android debug APK compiles and
  packages, and the behavior is covered by widget tests against the service
  interface. Permission dialogs and real scheduled delivery are platform
  behavior and are not claimed as verified.
- The example does not use notification actions, so it does not install the
  plugin registrant callback that the README requires for action isolates.
- Android launcher badges are not tested. Only the iOS `badgeNumber` path is
  demonstrated, and the example README says so.
- The four wav files moved out of root `assets/sounds/` and live in the example
  platform folders now. The package intentionally bundles no sounds. The old
  `assets/` tree was removed after the copy.

## Next phase

Phase 3 covers the root README, license, CI workflow, and the draft PR, still on
`feat/notification-kit` with no merge.
