# OEM Notification Coverage Report — flutter-notification-kit

Sessions A/B/C plan (master prompt 2026-12-10): Session A = Phases 1-3
(catalog, pre-scheduling, capability/deep-link), Session B = Phase 4,
Session C = Phase 6. This file carries one section per session. Evidence
levels are preserved everywhere: verified live / official / community /
reported / unverified-single-source are never upgraded, and only measured
numbers are reported. Firebase Test Lab is not OEM evidence.

## Session A — Phases 1-3 (2026-12-10)

Branch: `feat/notification-kit-oem-coverage-2026-12-10`, cut from master
`7fab4f99e4507b29af40ac18e22b167ac825416a`. Local commit only; no push,
no PR, no merge, no deploy. The reboot investigation is excluded here and
remains a separate follow-up ticket after Session A. R2-P3
(`f30e1b0`, local only) untouched. The 13 demo types still map to the
existing 6 channels; no channels were added.

### Phase 1 — OEM catalog (committed in this session)

`docs/internal/oem-notification-scenarios-2026-12-10.md` is the source of
truth: per-brand severity, what blocks/delays, settings paths,
intent/component with evidence level, tips, limits, and dated sources
(dontkillmyapp.com per-brand pages, Android Developers, Samsung Developer
documentation, plugin README, researched 2026-12-10).

- Samsung is the only OEM with an **official** deeplink
  (`com.samsung.android.sm.ACTION_OPEN_CHECKABLE_LISTACTIVITY`,
  `activity_type` 2 = never sleeping, Samsung Developer docs). The 500
  concurrent alarms per app/UID figure is **reported** (developer issue
  trackers), not Samsung-official; the kit ceiling is 400.
- Xiaomi, Huawei, Oppo, Vivo, Realme, Honor components are **community**
  evidence; Honor's alternate system-manager package is **unverified**
  and is not shipped.
- OnePlus: no reliable component found; fall back to battery
  settings/App Info. Transsion (Infinix XOS / TECNO HiOS): no public
  component verified; the single-author Gist component report is
  **single-source, unverified** and is not shipped — the manual
  walkthrough is the primary path.
- Verified-live row: Infinix X6882 device matrix 2026-12-09 (this
  project), including the reboot reschedule FAIL recorded as a separate
  follow-up, not proven to be OEM autostart.
- Play policy (in catalog and README): never declare
  `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` or `USE_EXACT_ALARM`; safe
  default `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`; inexact fallback
  is the default path when exact alarms are denied/revoked.
- Architecture: pre-schedule locally while the app is open (rolling
  window, re-schedule on launch/boot), API pull is a refresh.
  Pre-scheduling **reduces** Doze/OEM exposure; it does not eliminate it.

### Phase 2 — Rolling-window pre-scheduling

`NotificationRollingScheduler` (`lib/src/core/notification_rolling_scheduler.dart`):

- Window 7-14 days (constructor-validated; default 14), never a year.
  Reminders are scheduled soonest first; past reminders ignored,
  beyond-horizon counted (`skippedBeyondWindow`).
- Pending ceilings audited against `pendingNotificationIds()` on every
  call, so combined reminder + non-reminder counts stay capped: iOS 60
  (self-imposed margin under the hard 64 cap), Android 200 default,
  Samsung Android 400 (documented exception in the catalog ceiling
  table). Overflow counted as `skippedBeyondCap`; already-pending
  reminders keep their slot; repeats count as one pending notification.
- Exact-alarm denial: `schedule()` gained `requireExactAlarm` (default
  `true`, exact, unchanged behavior). With `false` it schedules
  `AndroidScheduleMode.inexactAllowWhileIdle`. The scheduler retries
  inexactly on the exact-denied `NotificationKitException`, logs the
  fallback, and records `exactAlarmFallbackUsed` in the result; other
  failures propagate.
- Missed-reminder detector: every scheduled reminder records an
  expected delivery (`ReminderDeliveryRecord`); `recordFired()` when the
  app observes delivery; records unfired past expected+grace (default
  15 min) are reported missed at schedule time and via
  `missedReminders()`. `InMemoryReminderDeliveryStore` default;
  `HiveReminderDeliveryStore` persists across restarts and skips corrupt
  entries with a warning.

### Phase 3 — Capability detection and OEM deep links

- `device_info_plus` 13.3.0 added (cached version; no network fetch
  beyond `flutter pub get` resolution). `detectDeviceBrand` is
  substring-based over brand+manufacturer (oneplus checked before
  oppo/realme; xiaomi/redmi/poco; tecno/infinix/itel -> transsion;
  nokia/hmd; google; else other).
- `DefaultDeviceCapabilityService.snapshot()` returns a
  `DeviceHealthSnapshot`: detected brand, raw manufacturer/model/sdkInt,
  notification permission (read, no prompt), exact-alarm state, and
  `batteryOptimizationIgnored` from
  `PowerManager.isIgnoringBatteryOptimizations()` — `null` means
  unknown, not off. There is no autostart-state API on any OEM and no
  such field exists.
- `openReliabilitySettings()` walks the fallthrough chain in the host
  Android activity (`flutter_notification_kit/oem_settings` channel;
  example implementation in `example/.../MainActivity.kt` + `<queries>`
  in the example manifest): OEM autostart component (Samsung: official
  Never-sleeping-apps deeplink with `activity_type` 2) -> battery
  optimization settings -> App Info. Transsion and OnePlus skip the
  component attempt. Every attempt is guarded by `resolveActivity()`,
  catches `ActivityNotFoundException`/generic failures, never blocks the
  chain, and is returned and retained as `OemDeepLinkAttempt` data
  (the Session B health-check UI is the authoritative consumer; logs
  are secondary). Without a host handler the Dart side records one
  failed App Info attempt and never throws.
- No forbidden permission was declared anywhere (example manifest still
  declares only the pre-existing `RECEIVE_BOOT_COMPLETED` and
  `SCHEDULE_EXACT_ALARM`).

### Session A gates (measured)

- Package: `flutter analyze` clean; `dart format --set-exit-if-changed
  lib test` clean; `flutter test --coverage` **240 passed, 0 failed**
  (master baseline 171; +69 new: brand detection, capability models,
  capability contract, rolling scheduler incl. Hive store, inexact
  schedule mode, channel-read failure, logger/exception constructors).
  Coverage **807/807 = 100%** of testable Dart lines (floor 99.82% met).
- Example: `flutter analyze` clean; format clean; `flutter test`
  **37 passed, 0 failed** (baseline 37).
- Example debug APK: plain `flutter build apk --debug` fails on this
  machine inside `:device_info_plus:compileDebugKotlin` ("Could not
  close incremental caches") — an environment cache-lock, reproduced
  after `flutter clean`. With `kotlin.incremental=false` temporarily
  added (then reverted) the same build succeeds
  (`Built build\app\outputs\flutter-apk\app-debug.apk`), which proves
  `MainActivity.kt` compiles. Recorded as an environment caveat, not a
  code defect.
- Not run in Session A: on-device deep-link verification (Kotlin
  compiled only; the Dart/channel contract is unit-tested with mock
  method channels). Phase 4 health-check UI remains Session B; this
  session ships the snapshot/attempt data model it consumes.

### Session A corrections (2026-12-10 review, report-only)

Review verdict on `6741c55`: ACCEPT WITH CORRECTIONS. The items below are
report-only corrections to this section (and one confirmation paragraph in
the catalog); no code, test, or manifest changed.

1. **Coverage 100% on platform-channel code — per-file contract evidence.**
   The 807/807 (100%) figure is Dart line coverage from tests using mock
   method-channel handlers. It does **not** mean any real platform channel
   was exercised on a device. Per file:
   - `lib/src/core/device_capability.dart` — payload-asserting contract
     tests in `test/core/device_capability_test.dart`:
     `reads the default device_info_plus provider` (asserts the
     `getDeviceInfo` method on `dev.fluttercommunity.plus/device_info` and
     maps the returned Android map's brand/manufacturer/model/sdkInt into
     the snapshot); `combines brand, permission, battery and exact state`
     and `reports battery state as unknown on a platform error` (assert
     `isIgnoringBatteryOptimizations` return values true/false and
     `PlatformException` -> null mapping); `parses recorded attempts and
     keeps them on the snapshot` (asserts the `openReliabilitySettings`
     argument map carries `brand: xiaomi` and parses the returned
     `attempts` list shapes, including defaults for missing fields);
     `records one failed app_info attempt without a handler`,
     `records the platform error message when the channel fails`, and
     `records the platform error code when no message is present` (assert
     the synthesized attempt's step/target/error strings).
   - `lib/src/core/local_notification_service.dart` — payload-asserting
     contract tests in `test/core/local_notification_service_test.dart`
     (fake handlers capture `MethodCall` arguments):
     `configures the plugin and creates every channel` (asserts
     `initialize` `defaultIcon` and each `createNotificationChannel`
     argument map); `schedules inexactly when exact alarms are not
     required` (asserts `platformSpecifics.scheduleMode` =
     `inexactAllowWhileIdle`); `sends Darwin details, badge and sound on
     iOS`; `maps every platform permission status`; and `still creates
     channels when reading existing ones fails` (a `PlatformException`
     from the `getNotificationChannels` handler still yields 2 channel
     creations).
   - `example/android/app/src/main/kotlin/.../MainActivity.kt` —
     **waiver invoked**: no automated test exercises this Kotlin channel
     handler; the Dart-side contract tests mock the channel and therefore
     prove only the Dart side of the contract. Kotlin evidence is
     compile-only (see item 2). The `device_info_plus` native side is
     third-party plugin code, not a kit file.
2. **`kotlin.incremental=false` workaround — machine-specific, not a repo
   change.** Verified at commit `6741c55` with zero diff, exact outputs:
   `git diff 6741c55 -- example/android/gradle.properties` produced **no
   output**, and `git diff 6741c55^ 6741c55 --
   example/android/gradle.properties` also produced **no output**; the
   file is byte-identical in the commit. The property was added only to
   the local working tree during build validation, then reverted
   (`git checkout`) before committing. The plain-build failure
   ("Could not close incremental caches" in
   `:device_info_plus:compileDebugKotlin`) is a machine-specific
   cache-lock issue on this Windows host, reproduced after
   `flutter clean`; it is not a repository defect and not a repo change.
   Plainly: the debug APK build proves the Kotlin handler **compiles
   only**. It is **NOT** a substitute for on-device verification.
3. **Evidence levels confirmed.** In the catalog, the Samsung deeplink is
   marked the only official-evidence OEM path ("Official deeplink (only
   OEM with one)", summary-table evidence column `official
   (deeplink)`), and every community component is labeled community
   (Xiaomi, Huawei, Oppo, Vivo, Realme ColorOS components, Honor's Huawei
   components). Session B must not treat community components as verified.
   Shipped-code confirmation: searches for the Transsion single-Gist
   component (`phonemaster`, `cyin.himgr`) in `lib/` and in
   `example/android/` return **no matches**; Honor ships only the Huawei
   community component, and its alternate system-manager package
   (unverified) appears nowhere in shipped code. No unverified component
   leaked into shipped code.
4. **Exact-denied fallback — Session B blocking gate.** Recording is done
   in Session A: the rolling scheduler sets/logs
   `RollingWindowResult.exactAlarmFallbackUsed` when it falls back to
   inexact scheduling. Surfacing that in the health-check screen is a
   **Session B blocking gate**; it is not done in Session A. The exact
   missing field: `exactAlarmFallbackUsed` exists only on
   `RollingWindowResult`, and `DeviceHealthSnapshot` has **NO fallback
   field** (its fields are brand/manufacturer/model/sdkInt,
   notificationPermission, batteryOptimizationIgnored, exactAlarmsAllowed,
   deepLinkAttempts), so the recorded fallback is currently **unconsumed**.
   `exactAlarmsAllowed` is a live query, not the recorded fallback.
   Session B must wire `exactAlarmFallbackUsed` into
   `DeviceHealthSnapshot` before any health-report claims ship, because
   without the field any downstream consumer silently reads "no fallback"
   as "fallback never used", which is a data-correctness bug, not a
   documentation gap.
5. **`openReliabilitySettings` attempt target distinction — verified, no
   gap.** Each `OemDeepLinkAttempt` records `step` (`samsung_deeplink`,
   `oem_component`, `battery_optimization_settings`, or `app_info`),
   `target`, `resolved`, and `launched`. The Kotlin handler stops at the
   first launched attempt, so the attempt with `launched == true`
   identifies which of the three targets actually opened; if none opened,
   every attempt has `launched == false`. Session B health data is
   therefore not ambiguous about which target opened.
6. **Residual risk (carried into Session B).** On-device deep-link
   verification has **not run**. Deep links are compiled + contract-tested
   only (mock channels for Dart payloads; compile-only for the Kotlin
   handler). This is the residual risk carried into Session B and is not
   discharged by the APK compile or by the 100% Dart coverage number.
   Extension: no on-device run exists for **any** OEM path in Session A,
   not just deep links — no OEM component, battery-settings route, or
   brand-specific behavior was exercised on any device. The only
   on-device evidence in Session A is the Kotlin compilation proof from
   the debug APK build (item 2), which proves compilation only.

### Session A corrections round 2 (2026-12-10 review, report-only)

Round-1 corrections commit: `0e4da44322b74b8d24c0cf603b0bcd1607557d82`
(`docs: Session A review corrections (report-only)`). Clean-tree
confirmation: at `0e4da44`, `git status --porcelain` produced **no
output** (empty = clean) and `git rev-parse HEAD` =
`0e4da44322b74b8d24c0cf603b0bcd1607557d82`.

Read-only verification checks (results recorded verbatim; nothing fixed
here):

(a) **Payload-assertion spot-check** — each test named in item 1 was
opened and its assertions compared against its name. Result: **all match,
no mismatches found.** `reads the default device_info_plus provider`
asserts brand `xiaomi`, manufacturer `Xiaomi`, model `2201117TG`,
sdkInt `34` from the mocked `getDeviceInfo` map; `combines brand,
permission, battery and exact state` asserts denied permission/false
exact from live queries plus `batteryOptimizationIgnored` true from the
channel return `true`; `reports battery state as unknown on a platform
error` asserts null plus the battery-state logger warning;
`parses recorded attempts and keeps them on the snapshot` asserts
argument `brand` = `xiaomi`, 3 parsed attempts (junk entry skipped),
steps/resolved/launched/error values, and snapshot retention;
`records one failed app_info attempt without a handler`,
`records the platform error message when the channel fails` (error
`kaput`), and `records the platform error code when no message is
present` (error `oem_fail`) assert the synthesized attempt fields
named. In `local_notification_service_test.dart`:
`configures the plugin and creates every channel` asserts
`defaultIcon` and both channel argument maps; `schedules inexactly when
exact alarms are not required` asserts `scheduleMode` =
`inexactAllowWhileIdle`; `sends Darwin details, badge and sound on iOS`
asserts payload `''` and present/sound/badge specifics; `maps every
platform permission status` asserts all six status-code mappings;
`still creates channels when reading existing ones fails` asserts
initialized + 2 creations after the mocked channel-read
`PlatformException`.

(b) **Component grep re-run** backing item 3, exact outputs:

```
grep "phonemaster|cyin\.himgr" lib/              -> No matches found
grep "phonemaster|cyin\.himgr" example/android/  -> No matches found
```

No grep hit appeared in either tree; no unverified component is present
in shipped code. Nothing was fixed in this round because nothing failed
either check.

### Files in this commit

Catalog `docs/internal/oem-notification-scenarios-2026-12-10.md`; this
report; `lib/src/core/notification_rolling_scheduler.dart`,
`lib/src/core/device_capability.dart`, `lib/src/models/device_brand.dart`,
`lib/src/models/device_capability.dart`; exact/inexact mode in
`local_notification_service.dart` + policy doc;
`lib/flutter_notification_kit.dart` exports (models + capability
interface; implementations stay direct-import per the established barrel
policy); `pubspec.yaml`/`example/pubspec.lock` (`device_info_plus`);
example `MainActivity.kt` channel handler + manifest `<queries>`;
README + CHANGELOG updates; package/example tests listed above.

## Session B — Phase 4 health check (2026-12-10)

Same branch `feat/notification-kit-oem-coverage-2026-12-10`, on top of
`10c4482ff06f1d3d2f94e7c293eb44e244ea5102`. One local commit; no push, no
PR, no merge, no deploy. R2-P3 untouched. The reboot investigation remains
excluded (separate follow-up ticket).

### Blocking gate closed: exact-alarm fallback wired into the snapshot

Session A's blocking gate (corrections item 4) is closed by wiring, not by
the data model alone:

- `DeviceHealthSnapshot` gained the **required** field
  `exactAlarmFallbackUsed` (`bool?`): `true` = a recorded rolling-window
  call fell back to inexact scheduling; `false` = a call was recorded and
  did not fall back; `null` = no call recorded yet (**unknown, never
  silently "fallback never used"**). The field is part of equality, and
  `null` differs from `false` in the equality test. This is a breaking
  constructor change (CHANGELOG Breaking entry): manual constructions must
  now state the value explicitly.
- `DeviceCapabilityService` gained `recordExactAlarmFallbackUsed(bool)`.
  The default implementation records stickily: once `true`, later `false`
  recordings do not erase it; the snapshot carries `null` until the first
  recording. Implementations of the interface must add the method
  (CHANGELOG Breaking entry).
- `NotificationRollingScheduler` gained the optional
  `onExactAlarmFallbackUsed` callback, invoked once at the end of every
  successful `scheduleUpcoming()` with that call's
  `RollingWindowResult.exactAlarmFallbackUsed`; it is not invoked when
  scheduling throws. Hosts wire it in one line:
  `onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed`
  (demonstrated in `example/lib/main.dart` and the README).
- Package tests prove the wiring: snapshot is `null` before recording,
  `false` after recording `false`, `true` after recording `true`, and
  sticky thereafter; the scheduler callback receives `[true, false]` for
  denied/allowed calls and nothing on failure.

### Phase 4 — health-check screen (example app)

- New `example/lib/pages/device_health_page.dart` (`/device-health`,
  reached from the demo app bar only when capabilities are wired; hidden
  otherwise). It consumes `DeviceHealthSnapshot` directly: brand +
  raw manufacturer/model/SDK, notification permission, exact-alarm state,
  battery state (`null` rendered as "state unknown", never as off), the
  fallback tile with the three distinct states above, recorded
  `OemDeepLinkAttempt`s (the attempt with `launched == true` identifies
  which target opened), Refresh and Open-reliability-settings actions
  (the latter re-reads the snapshot so retained attempts render), and an
  error state with Retry.
- When a rolling scheduler is supplied (wired in `main.dart` to the real
  service with the callback above), the page offers a demo top-up action:
  it schedules three demo reminders (+1d, +2d inside the window, +20d
  beyond it), shows scheduled/beyond-window/beyond-cap counts from the
  result, lists missed reminders from `missedReminders()`, and refreshes
  the snapshot so the recorded fallback surfaces in the tile. The widget
  test drives the real scheduler over the fake service with exact alarms
  denied and asserts the callback, the scheduled inexact attempts
  (`[true, false, false]`), the tile update, and the seeded missed
  reminder rendering.
- No autostart-state claim is made anywhere: the page states there is no
  autostart-state API on any OEM. Evidence levels are preserved:
  community OEM components are labeled community, the Samsung deeplink is
  the only official path, and no unverified component was shipped
  (Session A greps re-verified in round 2; no native code changed in
  Session B).

### Residual risk carried forward

No on-device run exists for the health page or for any OEM path; the page
is proven by widget tests over fakes (real scheduler, fake platform
service/capability). Deep links remain compiled + contract-tested only.
Module note: no native/Kotlin/manifest code changed in Session B, so the
example debug APK was not rebuilt; `flutter analyze` + the widget tests
compile the new Dart page. This residual risk is carried into Session C
unchanged; it is not discharged by the 100% Dart coverage number.

### Session B gates (measured)

- Package: `flutter analyze` clean; `dart format --set-exit-if-changed
  lib test` clean; `flutter test --coverage` **243 passed, 0 failed**
  (Session A baseline 240; +3: sticky recorder snapshot test, callback
  true/false test, callback-not-called-on-failure test; the snapshot
  equality test now also covers the new field). Coverage **812/812 =
  100%** of testable Dart lines (floor 99.82% met).
- Example: `flutter analyze` clean; format clean; `flutter test`
  **47 passed, 0 failed** (baseline 37; +8 health-page tests, +2 demo-app
  routing tests).

### Files in the Session B commit

`lib/src/models/device_capability.dart` (fallback field),
`lib/src/core/device_capability.dart` (recorder + snapshot wiring),
`lib/src/core/notification_rolling_scheduler.dart` (callback);
package tests `test/models/device_capability_test.dart`,
`test/core/device_capability_test.dart`,
`test/core/notification_rolling_scheduler_test.dart`;
example `lib/pages/device_health_page.dart`, routing in
`lib/demo_app.dart` + `lib/pages/notification_demo_page.dart`, wiring in
`lib/main.dart`, fakes in `example/test/helpers/`
(`fake_device_capability_service.dart` new, `exactDenied` in
`fake_local_notification_service.dart`), tests
`example/test/device_health_page_test.dart` (new) and
`example/test/demo_app_test.dart`; README + CHANGELOG; this report.
