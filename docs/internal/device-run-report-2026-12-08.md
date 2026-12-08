# Device run report, 2026-12-08

Branch: `docs/device-run-2026-12-08`
Base: `master` at `e632c54`
Merge commit for PR #2: `e632c54a6fdfcb1c7190f55fc54658f33d93932f`
PR #2: https://github.com/mostafasayed118/flutter-notification-kit/pull/2

The example app was built from `master` after PR #2 was merged. No code or
version changes were made for this run. The Infinix X6882 table is the
authoritative result. The emulator table is a fast first pass.

## Build record

- APK: `example/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `159C0A2C269BEFBA0B38C4C9CB0E91F739DAA9D28D943E0F97D420D4F883835D` (agent-measured on the owner's PC, not independently confirmed).
- Size: 173,795,347 bytes, measured with `Get-Item` in a separate command.
- Built with `flutter build apk --debug` after `flutter pub get` and
  `flutter analyze` (No issues found) from `master` at `e632c54`.

Only the Infinix is still attached at the end of the run. The emulator shut
down after its checklist was complete.

## Devices

| Target | Serial | Model | Android | Resolution |
| --- | --- | --- | --- | --- |
| Emulator, non-authoritative | `emulator-5554` | `sdk_gphone64_x86_64`, AVD `A16_API36` | 16, API 36 | 1080x2400 physical, 1080x2160 override |
| Infinix, authoritative | `13372704AR007777` | Infinix X6882 | 14, API 34 | 1080x2460 |

## Emulator results, non-authoritative

| Item | Result | Evidence |
| --- | --- | --- |
| a. Permission flow | PASS | Fresh install showed `Notifications are denied` plus the explanation. Tapping `Allow notifications` opened `Allow Notification Kit Demo to send you notifications?`; tapping `Allow` produced `android.permission.POST_NOTIFICATIONS: granted=true` in `dumpsys package`. |
| b. Show one notification | PASS | `Show Order confirmed now` produced a `dumpsys notification` record with `id=546838061`, `channel=order_updates`, and `android.title=String (تم تأكيد الطلب ORD-1042)`. The notification was visible in the shade with the same title. |
| c. Schedule 10 seconds ahead | PASS | Exact alarms were set to `allow` with `appops`. Tapping `Schedule Order rejected in 10 seconds` was followed within the wait window by a `dumpsys notification` record on `order_problems` with `android.title=String (تم رفض الطلب ORD-1043)`. The scheduled notification fired without a manual show action. |
| d. Exact alarm refusal | PASS | With `appops ... SCHEDULE_EXACT_ALARM deny`, tapping `Schedule Order confirmed in 10 seconds` opened the platform `Alarms & reminders` screen. Pressing back returned to the app with the SnackBar `Exact alarms are disabled. Turn them on in system settings before scheduling.` The app process stayed alive. |
| e. Tap notification, link page | PASS | Tapping the posted `Account activated` card opened the `Notification link` page with route `/account/status` and argument `status: active`. Observation: an earlier tap on the older `ORD-1042` card brought the app forward without navigating; the repeat with a fresh notification passed. |
| f. Launcher badge | NON-AUTHORITATIVE, dot shown | The Pixel launcher app drawer showed a pink notification dot on the demo icon. No numeric badge was observed. Emulator launcher behavior is not authoritative. |
| g. Cancel all | PASS | After tapping `Cancel all notifications`, `dumpsys notification` had no `NotificationRecord` for the package. The app process remained alive. |

## Infinix X6882 results, authoritative

| Item | Result | Evidence |
| --- | --- | --- |
| a. Permission flow | PASS | Fresh install: `android.permission.POST_NOTIFICATIONS: granted=false`, UI showed `Notifications are denied` and the explanation. Tapping `Allow notifications` opened `Allow Notification Kit Demo to send you notifications?`; tapping `Allow` produced `android.permission.POST_NOTIFICATIONS: granted=true, flags=[ USER_SET` and the UI switched to `Notifications are allowed`. |
| b. Show one notification | PASS | `Show Order confirmed now` produced `NotificationRecord ... id=546838061 ... channel=order_updates`, `android.title=String (تم تأكيد الطلب ORD-1042)`, and `mSound= android.resource://com.mostafasayed.notification_kit_example/raw/chime`. The shade screenshot shows the card under `Notification Kit Demo`. |
| c. Schedule 10 seconds ahead | PASS | Exact alarms set to `allow` with `appops`. `Schedule Order rejected in 10 seconds` was tapped at 02:02:19. At 02:02:34, `dumpsys notification` contained an `order_problems` record with `android.title=String (تم رفض الطلب ORD-1043)`; the app process was alive. |
| d. Exact alarm refusal | PASS | Setting `appops ... SCHEDULE_EXACT_ALARM deny` force-stopped the app, which is documented platform behavior for that permission change. After relaunch, tapping `Schedule Order confirmed in 10 seconds` opened `com.android.settings/.Settings$AlarmsAndRemindersAppActivity`. Pressing back showed the SnackBar `Exact alarms are disabled. Turn them on in system settings before scheduling.` The app process stayed alive (`pidof` returned `23507`), and the screenshot shows the SnackBar with the app running. |
| e. Tap notification, link page | PASS | `Show Account activated now` posted the notification; tapping its card in the shade opened the `Notification link` page with route `/account/status` and argument `status: active`. |
| f. Launcher badge | PASS, dot shown | In the XOS app drawer the `Notification Kit Demo` icon showed a red notification dot while notifications were unread. The launcher shows numeric badges for some other apps on the home screen, but the demo icon is not on the home screen, so only the dot was observed. This is the authoritative badge result. |
| g. Cancel all | PASS | Tapping `Cancel all notifications` left no `NotificationRecord` for the package in `dumpsys notification`, and the app process stayed alive (`pidof` returned `23507`). |

## Not verified

- iOS and macOS build. There is no Mac on this machine. The iOS delegate and
  bundled sounds remain source reviewed only.
- Numeric launcher badge on the Infinix home screen. The demo icon is not on
  the home screen; the red dot in the app drawer was the observed badge.
- Audible sound. adb cannot capture speaker output here. The sound mapping was
  verified from `dumpsys` (`raw/chime`, `raw/error`) and the channel config.
- Granting exact alarms through the app settings UI on the phone. The grant was
  applied with `appops set ... allow`; the refusal path was exercised through
  the app itself.
- The emulator tap anomaly on the older `ORD-1042` card. It did not reproduce
  with a fresh notification on either target and is recorded as an observation.
- The emulator shut down after its run completed, so no further emulator checks
  were possible.
