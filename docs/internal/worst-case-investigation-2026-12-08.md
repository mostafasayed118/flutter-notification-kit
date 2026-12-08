# Worst case investigation, 2026-12-08

Diagnostic investigation of the stable notification id and the worst cases the
owner asked for. This report is documentation only. No code, tests, versions,
workflow files, or existing docs were changed. No fix was made. No merge was
made.

- Repository: https://github.com/mostafasayed118/flutter-notification-kit
- Base branch: `master`
- Base commit: `512f9c87af7975781adedf3ba888b3f3a7a27bcf`
- Investigation branch: `docs/worst-case-2026-12-08`
- Device: Infinix X6882, serial `13372704AR007777`, Android 14, API 34,
  1080x2460
- APK: `example/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `159C0A2C269BEFBA0B38C4C9CB0E91F739DAA9D28D943E0F97D420D4F883835D`
- Size: 173,795,347 bytes, measured with `Get-Item` in a separate command.
- Build: `flutter pub get`, `flutter analyze` (No issues found), and
  `flutter build apk --debug` in `example/`, from `master` at `512f9c8`.
- The APK hash matches the value recorded in
  `docs/internal/device-run-report-2026-12-08.md`, which was also measured on
  the owner's PC and is not independently confirmed.
- No emulator was used. The physical Infinix is the authoritative target.

## How the id works, in plain words

1. The demo builds an `AppNotification` with
   `id: id ?? 'demo-$type'` at line 70 of
   `example/lib/demo_notification_catalog.dart`, inside
   `toAppNotification`. Because the demo page calls `toAppNotification`
   without an id, every press of one demo action uses the same string id. For
   example, `Show Order confirmed now` always builds `demo-order_confirmed`.
2. `AppNotification.notificationId` returns `stableNotificationId(id)` at
   line 85 of `lib/src/models/app_notification.dart`.
3. `stableNotificationId` is FNV-1a over the string code units, masked to
   32 bits and then to a positive 31 bit integer, at lines 152 to 159 of
   `lib/src/models/app_notification.dart`. The same string always produces
   the same integer, including after a process restart.
4. `show` posts with `id: notification.notificationId` at line 157 and
   `schedule` posts with `id: scheduled.notification.notificationId` at line
   190 of `lib/src/core/local_notification_service.dart`. Neither call adds a
   press counter or a timestamp to the id.
5. `cancel(int notificationId)` forwards the exact platform id it is given at
   lines 211 to 214, and `cancelAll()` clears every record for the app at
   lines 217 to 219 of `lib/src/core/local_notification_service.dart`.
6. Android keeps one notification record per platform id. Posting a second
   notification with an id already in use replaces that record. This is the
   behavior the device cases below test, not an assumption.

`demo-order_confirmed` hashes to `546838061`. The 13 demo ids are listed in
the W2 evidence below, and they match the observed `dumpsys` ids.

## Method

- Every case was driven with `adb shell uiautomator dump` plus
  `adb shell input tap`, using button bounds from the dump. The screen was
  woken with `keyevent 224` only.
- The notification records were read with
  `adb shell dumpsys notification --noredact` and parsed for the package, the
  platform id, the channel, the title, the update time, and the sound. The
  `ranker_group` summary record was excluded from the counts.
- Pending schedules were read with `adb shell dumpsys alarm` by filtering for
  the package and the `ScheduledNotificationReceiver` tag.
- The shade was inspected from screenshots pulled to the host and read
  visually. Badge state was read from home screen screenshots.
- Each case records only observed results. Cases that could not be run as
  specified are marked NOT RUN with the reason.

## Verdict table

| Case | Verdict | Requirement it maps to |
| --- | --- | --- |
| W1 | BY DESIGN | One platform id per backend id; Android replaces the record with the same id. |
| W2 | BY DESIGN | Distinct backend ids must coexist and none may be lost. |
| W3 | BY DESIGN | A pending schedule must survive a show of the same id and still fire. |
| W4 | BY DESIGN | One backend id maps to one platform notification; duplicate schedules of the same id collapse. |
| W5 | NOT RUN | Cancel one id and leave the other ids untouched. The example has no control for this step. |
| W6 | BY DESIGN | Show, cancel all, show in quick cycles must not leave stuck, duplicated, or lost records. |
| W7 | BY DESIGN | The badge must match the unread count and clear after cancel all. |
| W8 | BY DESIGN | Tapping a notification while the app process is gone must cold start the app and open the link. The force-stop variant is NOT RUN. |
| W9 | BY DESIGN | Ten distinct scheduled ids must all fire and none may be replaced. |

## W1. Double tap and triple tap the same Show action

Verdict: BY DESIGN.

Requirement: one platform id per backend id, and Android replaces a record
with an id already in use.

Steps and evidence:

- Starting state: `COUNT=0` after a fresh install and force-stop.
- Double tap on `Show Order confirmed now`. `dumpsys` result: `COUNT=1`,
  `id=546838061`, type `order_confirmed`, channel `order_updates`, sound
  `chime`. The shade screenshot shows exactly one card titled
  `تم تأكيد الطلب ORD-1042`.
- Triple tap on the same button straight after. `dumpsys` result: `COUNT=1`,
  still `id=546838061`. The shade screenshot again shows one card.
- No second id appeared, and no second card appeared.

This is the owner's reproduction. Five presses of the same action produced one
platform record. The next section proves why.

## W2. Rapid fire all 13 Show actions

Verdict: BY DESIGN.

Requirement: distinct backend ids must coexist, and no notification may be
lost.

Steps and evidence:

- Starting state: `COUNT=0`.
- All 13 demo types were shown. The tap sequence used several viewports
  because the demo list is scrollable and only three or four Show buttons fit
  on screen at once. The taps were issued viewport by viewport, not as one
  literal sub-second burst. This is a limitation of the demo layout, not of
  the package.
- Final `dumpsys` result: `COUNT=13`, with these 13 ids and types:

| id | type |
| --- | --- |
| 546838061 | order_confirmed |
| 1214742199 | account_status |
| 1489827038 | order_rejected |
| 663779033 | order_quantities_updated |
| 280019993 | order_status_changed |
| 1823659758 | cart_price_changed |
| 821557113 | product_back_in_stock |
| 1505156366 | promotion |
| 246885924 | dispute_reply |
| 1180039873 | system_alert |
| 159112975 | pharmacy_reply |
| 1907102663 | patient_order_status_changed |
| 1212050431 | patient_system_alert |

- The shade did not show 13 separate cards. It showed one grouped summary
  under `Notification Kit Demo` with the count `13` and two preview lines.
  The group summary is Android System UI grouping, not a lost notification.
  The 13 records were present in `dumpsys`.

## W3. Show, schedule the same type 10 seconds ahead, show again

Verdict: BY DESIGN.

Requirement: the pending schedule must survive a show of the same id and
still fire.

Steps and evidence:

- Starting state: `COUNT=0`.
- At about 15:43:47 the show action was tapped, then the schedule action,
  then the show action again, all within about 1.5 seconds. The record update
  after the second show was `1796737428155` (15:43:48.155).
- At 15:43:54, the record was still `id=546838061` and the update was still
  `1796737428155`. `dumpsys alarm` showed a pending
  `ScheduledNotificationReceiver` with `origWhen=2026-12-08 15:43:57.000`
  and `whenElapsed` about 2.488 seconds away. The schedule was still pending
  after the second show.
- At 15:44:07, the record update had changed to `1796737437032`
  (15:43:57.032). The pending alarm was gone, and the alarm stats showed the
  receiver had fired 11 seconds earlier. `COUNT` stayed at 1 with the same
  id.

The scheduled notification did still fire. The second show did not cancel it.
Because the schedule and the show share `id=546838061`, the fire replaced the
visible record instead of adding a second one.

## W4. Schedule the same type twice

Verdict: BY DESIGN.

Requirement: one backend id maps to one platform notification.

Two variants were run.

W4a, two schedule taps 0.6 seconds apart:

- At 15:44:32 the schedule button for `Order confirmed` was tapped twice,
  0.6 seconds apart. Both calls schedule 10 seconds ahead.
- At 15:44:40, `dumpsys alarm` showed exactly one pending
  `ScheduledNotificationReceiver` for the package, with `origWhen` at
  15:44:42.000. The second schedule did not create a second pending alarm
  with the same id.
- At 15:44:55, `COUNT=1`, `id=546838061`, update `1796737482028`
  (15:44:42.028). Only one record fired, and no pending alarm remained. The
  second schedule did not fire separately.

W4b, two schedules 10 seconds apart in wall clock time:

- A schedule was tapped at 15:45:06 and fired at 15:45:16.023
  (`update=1796737516023`).
- A second schedule was tapped at 15:45:31 and fired at 15:45:41.033
  (`update=1796737541033`).
- `COUNT` was 1 at each step, with `id=546838061`.

The package behavior is consistent with the stable id rule: two schedules of
the same id cannot become two platform notifications. The demo makes this
visible because `toAppNotification` never passes a distinct id. A caller that
wants two separate scheduled notifications must supply two distinct
`AppNotification` ids.

## W5. Show three types, cancel one, show it again

Verdict: NOT RUN for the cancel-one step.

Reason: the example app has no per-notification cancel control. The only
cancellation control is `Cancel all notifications` in the app bar, wired to
`_cancelAll` at line 121 of
`example/lib/pages/notification_demo_page.dart`, with the app bar action at
line 160. The link page has no cancel control. A search over `example/lib`
found no call to `cancel(int)` other than the stream subscription's
`cancel()`.

What was run and observed:

- Three different types were shown: `account_status` (`id=1214742199`),
  `order_confirmed` (`id=546838061`), and `order_rejected`
  (`id=1489827038`). `COUNT=3`.
- A system-level attempt was made to dismiss only the `ORD-1042` card from
  the expanded shade. The swipe removed the whole group: `COUNT=0`. That is
  a System UI group dismissal, not an app-level `cancel(id)` call, so it is
  not evidence for the cancel-one step.
- The three types were shown again, back to `COUNT=3` with the same three
  ids.
- `Cancel all notifications` from the app produced `COUNT=0`, as expected.
- Showing `Account activated` again produced `COUNT=1`,
  `id=1214742199`.

Source review: `FlutterLocalNotificationService.cancel` forwards the exact
`notificationId` to the plugin at lines 211 to 214 of
`lib/src/core/local_notification_service.dart`. The device path for
`cancel(int)` was not exercised because the demo does not expose it. This is
a demo gap, not a proven package defect.

## W6. Rapid show, cancel all, show again, three cycles

Verdict: BY DESIGN.

Requirement: no notification may be stuck, duplicated, or lost across quick
cycles.

Evidence:

| Cycle | Device clock when read | Result | Record update |
| --- | --- | --- | --- |
| 1 | 15:47:53 | `COUNT=1`, `id=1214742199` | `1796737672977` (15:47:52.977) |
| 2 | 15:48:01 | `COUNT=1`, `id=1214742199` | `1796737680419` (15:48:00.419) |
| 3 | 15:48:10 | `COUNT=1`, `id=1214742199` | `1796737689378` (15:48:09.378) |

Each cycle was show, 0.3 seconds, cancel all, 0.3 seconds, show, 0.5 seconds.
Every cycle ended with exactly one account record. No duplicate appeared, no
record stayed behind after cancel all, and the final show always came back.

## W7. Badge count with five distinct unread notifications

Verdict: BY DESIGN.

Requirement: the badge must match the unread count and clear after cancel all.

Steps and evidence:

- Five distinct types were left unread: `account_status` (1214742199),
  `order_confirmed` (546838061), `order_rejected` (1489827038),
  `order_quantities_updated` (663779033), and `order_status_changed`
  (280019993). `COUNT=5`.
- The home screen screenshot showed the `Notification Kit Demo` icon with a
  red numeric badge `5`.
- After `Cancel all notifications` from the app, `COUNT=0` and the second
  home screen screenshot showed the same icon with no badge.
- Both home screenshots were taken between the last of the five posts
  (15:48:37.652) and the W8 post at 15:49:57.823. The exact screenshot times
  were not captured.

This run did not reproduce the earlier observation of a badge showing `1`
while more than one notification was unread. With five distinct records the
badge read `5` and cleared to none after cancel all. Badge behavior is
launcher dependent and this result is specific to the XOS launcher on this
device.

## W8. App killed, tap the notification, cold start

Verdict: BY DESIGN for the process-kill variant. The force-stop variant is
NOT RUN.

Requirement: tapping a notification while the app is not running must cold
start the app and open the link page.

Force-stop variant, NOT RUN:

- A notification was posted (`order_status_changed`, `id=280019993`, update
  `1796737797823`, 15:49:57.823).
- `adb shell am force-stop com.mostafasayed.notification_kit_example` made
  `pidof` return nothing and removed the notification: `COUNT=0`.
- Android 14 force-stop clears the app's notifications, so there is nothing
  left in the shade to tap. The exact prompt action cannot be run on this
  device.

Process-kill variant, PASS:

- A notification was posted (`account_status`, `id=1214742199`, update
  `1796737841057`, 15:50:41.057), and the process was killed with
  `run-as com.mostafasayed.notification_kit_example kill -9 31198`.
- `pidof` returned nothing, and `COUNT=1`: the notification survived the
  process kill.
- The card was tapped in the shade after the kill. The app cold started with
  a new pid, `3220`, and `topResumedActivity` was
  `com.mostafasayed.notification_kit_example/.MainActivity`.
- The UI dump showed `Notification link`, `/account/status`, and `Opened from
  a notification`. The cold start opened the correct link page.

## W9. Schedule ten different types 10 seconds ahead

Verdict: BY DESIGN.

Requirement: ten distinct scheduled ids must all fire, and none may be lost or
replaced.

Evidence:

| Type | id | Fire time (device) |
| --- | --- | --- |
| account_status | 1214742199 | 15:52:42.056 |
| order_confirmed | 546838061 | 15:52:43.063 |
| order_rejected | 1489827038 | 15:52:43.016 |
| order_quantities_updated | 663779033 | 15:53:02.054 |
| order_status_changed | 280019993 | 15:53:02.023 |
| cart_price_changed | 1823659758 | 15:53:22.020 |
| product_back_in_stock | 821557113 | 15:53:22.066 |
| promotion | 1505156366 | 15:53:22.045 |
| dispute_reply | 246885924 | 15:53:39.063 |
| system_alert | 1180039873 | 15:53:39.025 |

- Final `COUNT=10`, with 10 unique ids. No id was replaced and no record was
  missing.
- The shade showed one grouped `Notification Kit Demo` summary with the count
  `10`.
- The 10 schedules were tapped in four viewport batches between 15:52:33 and
  15:53:30, about 57 seconds. The first records fired while the later
  schedules were still being entered. This is still a valid test of ten
  distinct pending and posted ids because every schedule used a different
  type and a different platform id.

## The two answers

### 1. Is the demo default id the reason the owner's double tap shows one message?

Yes. W1 proves it:

- After the double tap: `COUNT=1`, `id=546838061`, title
  `تم تأكيد الطلب ORD-1042`, shade shows one card.
- After the triple tap: still `COUNT=1`, still `id=546838061`, shade still
  shows one card.

`Show Order confirmed now` builds `demo-order_confirmed` every time because
`toAppNotification` uses the default `demo-$type`. That string hashes to
`546838061` every time. `show` passes that same integer to the plugin, and
Android replaces the existing record. The single message is the stable id
design working as specified, not a dropped notification.

### 2. Does any case show a real package defect?

No. The exercised package paths behaved as designed:

- Distinct ids coexisted (W2, W9).
- Repeating the same id replaced the record (W1, W3, W4).
- A pending schedule survived a show (W3).
- Rapid show and cancel cycles did not leave stuck or duplicated records (W6).
- The badge count was accurate and cleared (W7).
- A notification tapped after a process kill cold started the app and opened
  the link (W8).

The real limitations are in the demo and in the test surface:

- The demo gives every press of a type the same id, so a second press cannot
  create a second notification (W1).
- The demo cannot create two distinct pending notifications of the same type
  because it never passes a distinct id (W4).
- The demo has no per-notification cancel control, so W5's cancel-one step
  could not be run.
- Android force-stop removes notifications, so W8's exact force-stop flow
  cannot be run; the process-kill flow passed.

The earlier badge observation of `1` did not reproduce. That is a new
observation, not a contradiction proven from the old evidence.

## Options for the owner

These are options only. None was implemented.

1. Fix the demo id: pass a unique id per press, for example
   `demo-$type-<counter>` or a timestamp suffix, so one press always creates
   one platform id. Cost: the demo stops mirroring a stable backend id, and
   repeated presses become harder to cancel by type. The package API already
   supports a caller supplied id, so this is a demo change only.
2. Change the package id rule: not recommended. The stable hash is what lets
   the app cancel or replace a notification scheduled in an earlier run.
   Making ids unique per press would break that contract.
3. Keep the design as is: document that one backend id is one notification,
   and a repeat show of the same id updates the existing record. Cost: a user
   who presses the same demo action twice may expect two cards. A short demo
   note would remove that surprise.
4. Add a per-notification cancel control to the demo, calling
   `service.cancel(spec.toAppNotification().notificationId)`, so W5 can be
   exercised on a device. This is a demo change, not a package change.
5. For scheduling the same type twice, either pass distinct ids in the demo
   or keep one schedule per type and document that the second schedule
   replaces the first. The package behavior is consistent with the stable id
   rule either way.

## Limitations

- The demo list is scrollable, so W2's 13 Show taps were issued viewport by
  viewport, not as a single sub-second burst. The result still proves that 13
  distinct ids coexist and that none was lost.
- No per-notification cancel UI exists in the example, so W5's cancel-one
  step is NOT RUN. The system-level group dismissal removed all three
  records and is not a substitute for `cancel(id)`.
- Force-stop removes notifications on this Android 14 device, so W8's exact
  force-stop flow is NOT RUN. The process-kill flow is the valid substitute
  and it passed.
- Badge behavior is launcher dependent. The result is specific to the XOS
  launcher on the Infinix X6882.
- No emulator was used. The physical device is the authoritative target.
- No audible sound check was part of this investigation.
