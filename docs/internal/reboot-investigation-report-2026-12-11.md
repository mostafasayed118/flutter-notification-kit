# Reboot investigation report - scheduled notification does not fire after reboot (Infinix X6882)

Date: 2026-12-11. Scope: report-only investigation of device-matrix
Row 3 FAIL ("reboot reschedule does not fire on Infinix X6882",
2026-12-09). No fix was attempted, no app/settings state was changed,
and no code was modified in this phase.

Base: branch `feat/notification-kit-oem-coverage-2026-12-10` at
`498f33cf6773e54c6c3bdb7d28b40aed1aa19ada` (Phase 1 HEAD), tree clean.
Intervening commit vs the Phase 1 STEP 0 base `9f1edfa…` is docs-only
(verified: `git diff --stat 9f1edfa..HEAD` = 1 docs file, +104), so the
Phase 1 STEP 0 metrics stand for this code: package 253 passed,
coverage 854/854 = 100%, example 77 passed (measured fresh at Phase 1
STEP 0 at `9f1edfa…`; code unchanged since `1ac85492…`).

Device: physical Infinix X6882, serial `13372704AR007777`, Android 14
(SDK 34), as reported by `adb shell getprop ro.product.model` /
`ro.build.version.release`. No emulator was used. Only
`adb shell input keyevent 224` (wake) was used - keyevent 26 was never
sent. No system permission dialog was tapped by automation.

## Verdict

**Row 3 FAIL reproduced under controlled conditions (valid run below):
the scheduled notification was verified registered in AlarmManager
before reboot, the device was rebooted before the due time, and after
boot - including after unlock, when bare `BOOT_COMPLETED` broadcasts
were delivered to other apps - this app's boot receiver never ran, no
alarm was restored, and the notification was never posted.**

The failure is narrowed to the broadcast-delivery layer on this
device build: the kit/plugin wiring is verified correct from source
and from the on-device package dump (Section 3), so no kit code bug
was identified. Whether Transsion XOS suppresses cold-start broadcast
delivery for apps without its autostart allowance (hypothesis,
Section 5) versus some other OEM delivery restriction cannot be
finally separated without a second, non-Infinix device - none was
connected (`adb devices` shows only `13372704AR007777`). This phase
therefore stops at "no kit bug found; delivery-layer failure on this
OEM build, single-device limitation" and does not fix anything, per
the phase abort criteria.

## 1. Valid run timeline (redo 2)

All times host/device local (+02:00); both clocks agreed to the second
in the captures taken (`adb shell date` vs host `Get-Date`).

| Host time | Event |
|---|---|
| 04:20:34.905 | Tap "Schedule Account activated in 10 seconds" (`notification_demo_page.dart` schedules +10s, `:181`) |
| 04:20:36.545 | `dumpsys alarm` complete: our alarm pending (below) |
| immediately after | `adb reboot` issued (same shell invocation) |
| 04:20:45.000 | Alarm due time (`origWhen`) - device offline/booting |
| 04:21:24.559 | `sys.boot_completed=1` (polls=9 after `adb wait-for-device`) |
| 04:21:28.478 | Locked-state captures: alarm/notification/logcat |
| ~04:21:5x | Wake (keyevent 224) + `wm dismiss-keyguard` + swipe up (no credentials exist on this device lockscreen; no permission dialog involved) |
| 04:22:03.164+ | Bare `android.intent.action.BOOT_COMPLETED` deliveries to other apps appear in logcat |
| 04:22:19.058 | Post-unlock captures: alarm/notification/logcat |

Pre-reboot registration (from `pre2-reboot-alarm.txt` lines 211–213,
read this session):

> `RTC_WAKEUP #1: Alarm{… uId=10452 … packageName=com.mostafasayed.notification_kit_example …}`
> `type=RTC_WAKEUP origWhen=2026-12-11 04:20:45.000 window=0 exactAllowReason=permission …`
> tag `*walarm*:com.mostafasayed.notification_kit_example/com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver`

So the alarm was registered, exact (`window=0`), due 04:20:45 -
before reboot was issued. A "did not fire" result here cannot be
explained by "was never scheduled".

Two further pending alarms for the package existed pre-reboot (the
rolling scheduler's future entries): due 2026-12-12 03:32:43
(`window=+1h0m0s0ms`, pre2 line 547) and 2026-12-13 03:32:43
(pre2 line 638). Both were also gone post-boot (Section 2), i.e. the
restore path did not run at all - not merely the overdue entry.

### Earlier run (redo 1) - inconclusive, superseded

First attempt: tap 04:18:51.357, dump 04:18:52.575 showing the alarm
pending due 04:19:01.000 (`pre-reboot-alarm.txt` line 241), reboot
issued 04:19:05 - about 4s *after* the due time, so a pre-shutdown
fire could not be excluded. It was discarded as inconclusive and
re-run as redo 2 above, where reboot preceded the due time. Redo 1's
post-boot captures likewise showed no restored alarm, but only redo 2
is used for the verdict.

## 2. Post-boot evidence (redo 2)

Locked-state capture (04:21:28, before unlock): `dumpsys alarm`
contains **zero** lines for the package; logcat contains no
`ScheduledNotificationBootReceiver` and no process start for the app
(only incidental mentions: storage/Hiber config lines). At this point
the device had not yet been unlocked, and bare `BOOT_COMPLETED`
(lines without `LOCKED_`) do not appear in the log at all yet - only
`LOCKED_BOOT_COMPLETED` traffic (e.g. Transsion's own receivers
starting at 04:21:24). A locked device explains non-delivery at this
stage, so this capture alone proves nothing.

Post-unlock capture (logcat 17,016 lines; window starting 04:22:03):

- Bare `BOOT_COMPLETED` is delivered to other components from
  04:22:03.164 onward (multiple receivers log it: `AppInitBroadcast`,
  dialer, wifi/bluetooth, security service, debug logger…).
- **`ScheduledNotificationBootReceiver` occurrences: 0.**
- **`Start proc … notification_kit_example` occurrences: 0.** The
  app process was never started for the broadcast.
- `dumpsys alarm` (04:22:19): **0 pending alarms** for the package
  (`alarm_pkg_count=0`), "Past-due non-wakeup alarms: (none)".
- `dumpsys notification`: no active notification record for the
  package; the active records are system/OEM ones (`android`,
  `com.transsion.zahooc`). The scheduled "Account activated"
  notification was never posted.

Because other apps demonstrably received bare `BOOT_COMPLETED` in the
same window while this app was never started, the restore path
(`FlutterLocalNotificationsPlugin.rescheduleNotifications`, plugin
source Section 3) never executed on this device in this run.

## 3. Kit/plugin wiring - verified correct from source

- Locked plugin: `flutter_local_notifications` 23.0.4, direct main
  (`pubspec.lock` lines 217–224).
- Example manifest (`example/android/app/src/main/AndroidManifest.xml`):
  `RECEIVE_BOOT_COMPLETED` permission (line 2);
  `ScheduledNotificationReceiver` exported=false (lines 36–37);
  `ScheduledNotificationBootReceiver` exported=false (line 39) with
  actions `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`,
  `QUICKBOOT_POWERON`, `com.htc.intent.action.QUICKBOOT_POWERON`
  (lines 40–45). The plugin's own library manifest declares no
  receiver (read this session: `AndroidManifest.xml` lines 1–5), so
  the app-manifest declaration above is the operative registration.
- Plugin receiver (`ScheduledNotificationBootReceiver.java` 23.0.4,
  lines 13–22): on `ACTION_BOOT_COMPLETED` (and the other three
  actions) calls `FlutterLocalNotificationsPlugin.rescheduleNotifications(context)`.
- `rescheduleNotifications` (`FlutterLocalNotificationsPlugin.java`
  lines 239–256): loads persisted scheduled notifications and
  re-schedules each one (`scheduleNotification` / `zonedScheduleNotification`
  / `repeatNotification`). Had it run, the two future rolling alarms
  would have been re-registered at minimum.
- On-device package dump (`pre-dumpsys-package.txt`, pre-reboot):
  boot receiver registered in the Receiver Resolver Table for
  `BOOT_COMPLETED` (lines 34–38); `RECEIVE_BOOT_COMPLETED: granted=true`
  (line 120); User 0 state `stopped=false notLaunched=false
  hidden=false suspended=false` (line 124) - the stopped-state
  explanation is excluded; `POST_NOTIFICATIONS: granted=true`
  (line 139).

## 4. Permission / battery state around the runs

- Pre-reboot alarm: `exactAllowReason=permission`, `window=0` (exact)
  in both runs. `appops` `SCHEDULE_EXACT_ALARM`: `allow` pre-reboot
  and again post-reboot (uid + mode lines both `allow`); the package
  dump lists the `SCHEDULE_EXACT_ALARM` permission flag as
  `granted=false` (line 122) while AppOps allows it - on Android 14
  the AppOp governs, and the pre-reboot exact registration above is
  the operative evidence. (An older removal-history entry
  `exact_alarm_permission_revoked` at 03:31 in the first dump belongs
  to the earlier D5 AppOp test, not to these runs.)
- `dumpsys deviceidle whitelist` (post-reboot capture): the package
  is **not** listed (grep empty) - normal for a non-exempt app;
  whitelist exemption is not required for `BOOT_COMPLETED` delivery.
- Home screen at investigation start read "Battery optimization
  applies" (r01 capture) - consistent with non-whitelist status.
- `appops RUN_IN_BACKGROUND` / `WAKE_LOCK`: "No operations. Default
  mode: allow" - no explicit AppOp restriction recorded for the app.

## 5. Interpretation (bounded by the single device)

Established: alarm registered pre-reboot → reboot before due →
device booted → unlock triggered bare `BOOT_COMPLETED` delivery to
other apps → this app's receiver never started, nothing restored,
nothing posted. Kit and plugin wiring around the receiver are
correct as far as source and package state can show.

Not established: *why* the broadcast never started this app's
process. The log contains Transsion's `Hiber` app-state machinery
touching this package at boot (`pkgName: … add to third app list`,
`uid:10452 enter DefaultState`, 04:21:23), consistent with XOS
managing cold-start/background behavior for third-party apps - the
usual Transsion autostart gating is the obvious hypothesis, but it is
a hypothesis: no setting was inspected or changed in this phase, and
no second device was available to separate "OEM restriction" from a
kit-side defect that only manifests here. What can be said from
sources: there is no kit code path left to blame that the evidence
points to - manifest, receiver, reschedule logic, permissions, and
AppOps are all in their expected states; the break is between the
system broadcast and process start.

Suggested follow-up (owner decision, not done here): grant this app
its XOS autostart allowance (Phone Master / app settings) and re-run
exactly this procedure. If restore then works, the cause is OEM
autostart gating and the user-facing guidance is "allow autostart";
if it still fails, escalate with these logs to a kit-bug ticket
against the then-current commit. Either way this report is the
pre-fix evidence record; no fix is proposed in this phase.

## Evidence files (temp, this session)

Under `C:\Users\ASUS\AppData\Local\Temp\opencode\reboot-inv-2026-12-11\`:
`pre-dumpsys-package.txt`, `pre-reboot-alarm.txt`,
`pre2-reboot-alarm.txt`, `post-reboot-{alarm,notification,logcat}.txt`
(redo 1), `post2-reboot-{alarm,notification,logcat}.txt` (locked),
`post2-unlock-{alarm,notification,logcat,windowpolicy}.txt`,
`post2-windowpolicy.txt`, UI captures `r01/r02/r10`.

## Limitations

- Single device (Infinix X6882); no non-Infinix comparison was
  possible - `adb devices` listed only `13372704AR007777` throughout.
- Redo 1 was inconclusive (due time before reboot issue) and is
  superseded by redo 2; both reboots used `adb reboot` (recorded
  command), keyevent 224 only for wake.
- The unlock step used `wm dismiss-keyguard` + swipe; this device's
  lockscreen has no credential prompt. No permission dialog was
  interacted with.
- Logcat was captured via `adb logcat -d` after each stage; very
  early boot messages before buffer start are not covered, but the
  decisive window (bare `BOOT_COMPLETED` deliveries to other apps,
  04:22:03+) is fully inside the captured buffer.
