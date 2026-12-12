# OEM Notification Coverage Report - flutter-notification-kit

Sessions A/B/C plan (master prompt 2026-12-10): Session A = Phases 1-3
(catalog, pre-scheduling, capability/deep-link), Session B = Phase 4,
Session C = Phase 6. This file carries one section per session. Evidence
levels are preserved everywhere: verified live / official / community /
reported / unverified-single-source are never upgraded, and only measured
numbers are reported. Firebase Test Lab is not OEM evidence.

## Session A - Phases 1-3 (2026-12-10)

Branch: `feat/notification-kit-oem-coverage-2026-12-10`, cut from master
`7fab4f99e4507b29af40ac18e22b167ac825416a`. Local commit only; no push,
no PR, no merge, no deploy. The reboot investigation is excluded here and
remains a separate follow-up ticket after Session A. R2-P3
(`f30e1b0`, local only) untouched. The 13 demo types still map to the
existing 6 channels; no channels were added.

### Phase 1 - OEM catalog (committed in this session)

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
  **single-source, unverified** and is not shipped - the manual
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

### Phase 2 - Rolling-window pre-scheduling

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

### Phase 3 - Capability detection and OEM deep links

- `device_info_plus` 13.3.0 added (cached version; no network fetch
  beyond `flutter pub get` resolution). `detectDeviceBrand` is
  substring-based over brand+manufacturer (oneplus checked before
  oppo/realme; xiaomi/redmi/poco; tecno/infinix/itel -> transsion;
  nokia/hmd; google; else other).
- `DefaultDeviceCapabilityService.snapshot()` returns a
  `DeviceHealthSnapshot`: detected brand, raw manufacturer/model/sdkInt,
  notification permission (read, no prompt), exact-alarm state, and
  `batteryOptimizationIgnored` from
  `PowerManager.isIgnoringBatteryOptimizations()` - `null` means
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
  close incremental caches") - an environment cache-lock, reproduced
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

1. **Coverage 100% on platform-channel code - per-file contract evidence.**
   The 807/807 (100%) figure is Dart line coverage from tests using mock
   method-channel handlers. It does **not** mean any real platform channel
   was exercised on a device. Per file:
   - `lib/src/core/device_capability.dart` - payload-asserting contract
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
   - `lib/src/core/local_notification_service.dart` - payload-asserting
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
   - `example/android/app/src/main/kotlin/.../MainActivity.kt` -
     **waiver invoked**: no automated test exercises this Kotlin channel
     handler; the Dart-side contract tests mock the channel and therefore
     prove only the Dart side of the contract. Kotlin evidence is
     compile-only (see item 2). The `device_info_plus` native side is
     third-party plugin code, not a kit file.
2. **`kotlin.incremental=false` workaround - machine-specific, not a repo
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
4. **Exact-denied fallback - Session B blocking gate.** Recording is done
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
5. **`openReliabilitySettings` attempt target distinction - verified, no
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
   not just deep links - no OEM component, battery-settings route, or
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

(a) **Payload-assertion spot-check** - each test named in item 1 was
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

## Session B - Phase 4 health check (2026-12-10)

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
  `onExactAlarmFallbackUsed` callback. **Corrected in the Session B fix
  round (see below): it fires only on the inexact-fallback path**
  (exact alarm denied for a reminder that is then scheduled inexactly),
  exactly once per `scheduleUpcoming()` pass that falls back, with `true`;
  never on a normal exact schedule and never on a failed schedule. (The
  original Session B wording - "once at the end of every successful
  scheduleUpcoming()" - was wrong and is superseded by this bullet; firing
  on every success would record `false` on normal exact schedules and
  corrupt the null/false/true semantic.) Hosts wire it in one line:
  `onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed`
  (demonstrated in `example/lib/main.dart` line 61 and the README).
- Package tests prove the wiring: snapshot is `null` before recording,
  `false` after recording `false`, `true` after recording `true`, and
  sticky thereafter (once `true`, a later `false` never erases it;
  `false` may be overwritten by a later `true`). Regression tests:
  `does not invoke the fallback callback on a non-fallback successful
  schedule` (exact alarms available, exact schedule used, callback list
  stays empty, `RollingWindowResult.exactAlarmFallbackUsed` is `false`)
  and `invokes the fallback callback exactly once when the fallback is
  used` (two denied reminders, callback list is exactly `[true]`), plus
  the existing not-called-on-failure test, and
  `snapshot stays null after an exact schedule and records a real
  fallback` in `test/core/device_capability_test.dart`, which wires the
  real scheduler callback to the real `DefaultDeviceCapabilityService`
  recorder and asserts `null` after an exact pass and `true` after a
  denied pass. Wiring confirmation: `example/lib/main.dart` line 61 is
  `onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed,`
  inside the `NotificationRollingScheduler(...)` construction (read from
  the file this round).

### Phase 4 - health-check screen (example app)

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
  (Session A greps re-verified in round 2).

### Residual risk carried forward

No on-device run exists for the health page or for any OEM path; the page
is proven by widget tests over fakes (real scheduler, fake platform
service/capability). Deep links remain compiled + contract-tested only.
Module note (updated in the fix round): native/Kotlin **did** change
(`openOemSettingsDestination` handler in `MainActivity.kt`). The plain
debug APK build still fails on this machine in
`:device_info_plus:compileDebugKotlin` ("Could not close incremental
caches", same infra failure as Session A); with a **temporary**
`kotlin.incremental=false` in the working tree the debug APK built
successfully, and the temporary flag was then reverted. That is Kotlin
**compilation** proof only. The new `openOemSettingsDestination` handler
is **behaviorally unverified** - not merely "compilation proof": no run
has exercised its per-destination behavior (OEM component / Samsung
deeplink / battery list / App Info selection, resolve-checking, and
attempt recording) on any device. This residual risk is carried into
Session C unchanged; it is not discharged by the 100% Dart coverage
number.

**Owed on-device list (explicit, Session B corrections round):**

1. The health page (`/device-health`) on a real device.
2. The checklist page (`/device-health/checklist`) on a real device.
3. The `openOemSettingsDestination` handler on at least one OEM
   deep-link path - **Transsion first**, since it is the Priority brand,
   then at least one component-brand path for the resolve-checked OEM
   component attempt.

**Item 3 verification - `kotlin.incremental=false` revert.** Command run
against the Session B fix commit, exact output pasted verbatim:

```
$ git diff 3c11b4b3c1838fb4b121477ccdb0ce1e56f56728 -- example/android/gradle.properties
```

Exact output (between the markers):

```
--- begin git diff output ---
--- end git diff output ---
```

The output is empty (exit 0): the temporary workaround is truly
zero-diff against `3c11b4b`; no `kotlin.incremental` line remains in
`example/android/gradle.properties`.

### Session B fix round - Fixes 1–6 evidence (REJECT review)

Session B commit `4de8383` was **REJECTED**: the callback fired on every
successful schedule, and four of five Phase 4 requirements were missing
from the report. This fix round (one local commit on top of `4de8383`)
lands all six fixes. Phase 4 is claimed complete only with this
evidence:

- **FIX 1 - callback firing semantics.** `NotificationRollingScheduler`
  now invokes `onExactAlarmFallbackUsed` only inside the
  exact-denied/inexact-retry branch, guarded so it fires exactly once per
  falling-back pass; the unconditional end-of-success call was removed.
  Sticky semantics confirmed in `DefaultDeviceCapabilityService`:
  `false` may be overwritten by a later `true`; once `true` it is never
  erased by a later `false`; `null` (not recorded) is distinct from
  `false`. Tests: `does not invoke the fallback callback on a
  non-fallback successful schedule`, `invokes the fallback callback
  exactly once when the fallback is used`, existing
  `does not report through the callback when scheduling fails`, and
  `snapshot stays null after an exact schedule and records a real
  fallback` (real scheduler + real recorder). Wiring: `example/lib/main.dart`
  **line 61**:
  `onExactAlarmFallbackUsed: capabilities.recordExactAlarmFallbackUsed,`
- **FIX 2 - per-item settings buttons.** The health page gained a
  Settings section with one button per item: Notifications → app
  settings (`LocalNotificationService.openNotificationSettings`, Android
  App Info / iOS Settings, via the existing `openAppSettings()` seam),
  Exact alarms and reminders → the system exact-alarm screen
  (`requestExactAlarmsPermission()`), Battery optimization →
  `openSettings(batteryOptimization)` (battery-settings list, App Info
  only on failure), Autostart → `openSettings(oemAutostart)`
  resolve-checked on the platform side - except Transsion/OnePlus, whose
  button opens App Info and is labeled as manual guidance (no component
  is attempted, matching the catalog). Permission/exact buttons are
  hidden when no notification service is wired; all buttons disable
  while busy. New targeted API: `DeviceCapabilityService.openSettings(
  OemSettingsDestination)` with an `openOemSettingsDestination` channel
  handler in `MainActivity.kt` (battery destination falls back to App
  Info only when the battery page cannot open; `oemAutostart` launches
  only the OEM component/Samsung deeplink; `appInfo` launches App Info
  only). Package contract tests cover arguments, parsing, retained
  attempts, and synthesized failures (no handler / PlatformException).
  Widget tests: `per-item settings buttons open their destinations`,
  `permission and exact buttons hidden without the service`,
  `transsion autostart button goes to App Info`.
- **FIX 3 - brand checklist (Arabic, illustrated steps).** New
  `example/lib/pages/brand_reliability_checklist_page.dart` +
  data in `example/lib/brand_reliability_checklist.dart`, sourced from
  the Phase 1 catalog. Body steps are Arabic only (numbered illustrated
  rows); English technical terms appear only as chips in a separate row
  (a data test asserts no `[A-Za-z]{3,}` appears in any Arabic step).
  Buttons are ordered (a) OEM component when the brand has one,
  (b) battery settings, (c) App Info, (d) Samsung deeplink, Samsung
  only. Transsion/OnePlus skip (a) entirely and lead with the pathway
  the catalog describes (Transsion: Phone Master walkthrough).
  Prioritisation honesty: **no pharmacist-survey brand list exists in
  this repo** (searched; none found), so none was invented - Transsion
  is marked Priority as the catalog's Egypt-rollout priority and only
  verified-live family (Infinix X6882), and every other entry is labeled
  `Research only` until a survey list is supplied. The detected brand's
  entry sorts first. The checklist is reachable from the health screen
  guidance card (`health-open-checklist`) and as the named route
  `/device-health/checklist`. Tests (new
  `example/test/brand_reliability_checklist_page_test.dart`):
  Arabic-steps purity, Transsion priority/no-OEM, detected-brand-first,
  button presence/absence per brand, targeted-destination taps.
- **FIX 4 - snapshot gating.** There is **no onboarding flag anywhere**.
  `_needsGuidance(snapshot)` is recomputed on every snapshot read
  (init, Refresh, post-action refresh): guidance shows when
  `notificationPermission != granted` **or** `!exactAlarmsAllowed` **or**
  `batteryOptimizationIgnored != true` (including `null`/unknown) **or**
  `exactAlarmFallbackUsed == true` **or** the missed list is non-empty.
  A permission revoked after onboarding therefore re-surfaces guidance
  on the next refresh. Test: `guidance re-surfaces when permission is
  revoked later` (healthy → hidden; revoke → tap Refresh → guidance +
  checklist button visible).
- **FIX 5 - miss detector re-shows the checklist.** The health page now
  reads `NotificationRollingScheduler.missedReminders()` on every
  refresh (not only after a manual top-up) and feeds the result into the
  same gating: a non-empty missed list makes `_needsGuidance` true, the
  card text calls out missed reminders / reverted settings, the missed
  rows render standalone (`health-missed-count`,
  `health-missed-<reminderId>`), and the checklist button is shown.
  Test: `a detected miss surfaces the checklist guidance` (seeded missed
  record in the real store, no top-up tap → guidance + checklist button
  + missed row; tapping opens the checklist page).
- **FIX 6 - permission-denied inbox banner.** `InboxPage` reads
  `LocalNotificationService.permissionStatus()` on init and renders a
  banner (`inbox-permission-banner`) above the list whenever the status
  is not granted. Denied: "Notifications are off…" with an
  `inbox-open-settings` button that deep-links via
  `openNotificationSettings()` (Android: app settings; iOS: Settings -
  `openAppSettings()`). Permanently denied: distinct "Notifications are
  blocked… cannot ask again - open Settings" copy (no re-prompt claim)
  with the same settings deep-link, and the status is re-read after
  returning. Tests: `shows a banner when notifications are denied` and
  `shows a banner when notifications are permanently denied` (both assert
  the banner, its copy, and one settings-open call).

### Session B gates (measured, after the fix round)

Before the fix round (commit `4de8383`): package 243 passed, coverage
812/812 = 100%; example 47 passed.

After the fix round (this commit, measured this round):

- Package: `flutter analyze` clean; `dart format --set-exit-if-changed
  lib test` clean; `flutter test --coverage` **248 passed, 0 failed**
  (+5 vs `4de8383`: two callback regression tests replacing the old
  callback-outcome test, one real-wiring snapshot test, three
  `openSettings` contract tests; the snapshot equality test already
  covered the new field). Coverage **845/845 = 100%** of testable Dart
  lines, no uncovered `DA` lines (floor 812/812 met). Platform-channel
  code is covered by the recorded contract tests above; the Kotlin
  handler is behaviorally unverified (temporary-flag APK build was
  compilation proof only, reverted zero-diff) - see Residual risk and
  the owed on-device list there.
- Example: `flutter analyze` clean; `dart format
  --set-exit-if-changed lib test` clean; `flutter test` **59 passed,
  0 failed** (+12 vs `4de8383`: +5 health-page tests, +2 inbox banner
  tests, +5 checklist tests).
- Bidirectional shared-code trigger applied: the fix touches shared
  package code used by the example (`openSettings`, callback), so both
  full suites were run, as above. CI remains the backstop, not a
  substitute.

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

Fix-round commit additionally touches: `lib/src/models/device_capability.dart`
(`OemSettingsDestination`), `lib/src/core/device_capability.dart`
(`openSettings`), `lib/src/core/notification_rolling_scheduler.dart`
(callback-on-fallback-only), `MainActivity.kt`
(`openOemSettingsDestination`), example `brand_reliability_checklist.dart`
+ `pages/brand_reliability_checklist_page.dart`, health/inbox/demo wiring,
tests `device_health_page_test.dart`, `inbox_page_test.dart`,
`brand_reliability_checklist_page_test.dart` (new), package
`device_capability_test.dart` / `notification_rolling_scheduler_test.dart`;
README callback wording; this report.

## Session C - Phase 6 inbox pull triggers (2026-12-10)

Branch: `feat/notification-kit-oem-coverage-2026-12-10`, base
`c9391eca3e0e08f09fdf3dea33fbe7758c602471` (Session B corrections tip),
tree clean at STEP 0. Base measured before any edit: package 248 passed,
coverage 845/845 = 100%, example 59 passed - exactly the Session B
corrections values. Local commit only (this section's commit); no push,
no PR, no merge, no deploy. Sessions A and B were not redone: no package
`lib/` or `test/` file was touched, the Session A rolling-window scheduler
is unchanged, and the Session B permission gating/banners/missed-reminder
state are unchanged (pull wiring only). R2-P3 (`f30e1b0`) untouched; reboot
investigation and device-verification defects D1/D4/D5 are excluded here
and were not fixed.

### What shipped (example app only)

`example/lib/inbox_pull_trigger.dart` (new): `InboxPullTrigger` pulls on
app open / foreground resume, then once per interval while resumed;
background (`paused`/`hidden`/`detached`) cancels the timer entirely - no
background polling. A generation guard plus cancel-on-foreground means
repeated resumes never stack timers. After the failure threshold of
consecutive failures the interval backs off, capped at the ceiling; any
success resets it. A throw from the pull callback counts as a failure.

Wiring (`example/lib/demo_app.dart`, enabled from `example/lib/main.dart`;
the widget flag defaults off so existing widget tests stay timer-free):
`_pullInbox()` reuses the existing `NotificationsCubit.load()` - no second
fetch path. Success is a fresh (non-stale) loaded state or a genuinely
empty result; a stale (cache-served) or error state counts as a failure for
backoff, and the last good data plus `isStale` survive via the existing
repository/cubit semantics. The pull never fires OEM component/deep-link
attempts; user-facing actions from the inbox still route through the
existing paths (Session B banner settings deep-link unchanged). The inbox
page now carries sync-copy stating badge and sound fire on sync, not per
notification.

Timings are four named constants in the example app only -
`kInboxPollInterval` 60s, `kInboxBackoffInterval` 5m,
`kInboxBackoffFailureThreshold` 3, `kInboxMaxPollInterval` 5m ceiling -
with a test asserting the trigger logic reads them. These are proposed
defaults pending senior approval of the exact interval (J-P1-20); senior
has NOT approved the exact values. No new kit API was needed.

### Session C gates (measured)

- Package: `flutter analyze` clean; `dart format
  --set-exit-if-changed lib test` clean (49 files, 0 changed);
  `flutter test --coverage` **248 passed, 0 failed**, coverage
  **845/845 = 100%** - unchanged from base (floor held; no package code
  changed, so no new testable Dart lines to cover).
- Example: `flutter analyze` clean (the first run reported 5
  `prefer_initializing_formals` infos in the new trigger file; fixed by
  switching to initializing formals, re-run clean);
  `dart format --set-exit-if-changed lib test` clean (23 files, 0 changed);
  `flutter test` **67 passed, 0 failed** (+8 vs base 59: 7 trigger unit
  tests in `example/test/inbox_pull_trigger_test.dart` - defaults are the
  proposed values, trigger reads the constants, custom threshold/ceiling/
  reset, timer cancelled on background, no duplicate timer on repeated
  resumes, throw counts as failure, dispose blocks pulls - plus 1
  widget wiring test in `demo_app_test.dart` counting real repository
  pulls across open/resume/interval/background/dispose via a new
  `getNotificationsCalls` counter in the fake repository). Focused runs
  during the work: trigger suite 7/7 after adding `fake_async ^1.3.3` as a
  direct dev dependency (already pinned transitive at 1.3.3; lockfile
  change is dependency-type only), and demo/inbox suites green with the
  wiring in place.
- Bidirectional shared-code trigger: the example wiring consumes kit cubit
  states but no shared package code changed; both full suites were run
  anyway, as above. CI remains the backstop, not a substitute.

### Files in the Session C commit

Example `lib/inbox_pull_trigger.dart` (new), `lib/demo_app.dart`
(lifecycle observer + pull wiring + opt-in flag), `lib/main.dart`
(enable flag), `lib/pages/inbox_page.dart` (badge/sound-on-sync copy);
example tests `test/inbox_pull_trigger_test.dart` (new),
`test/demo_app_test.dart`, `test/helpers/fake_notification_repository.dart`;
`example/pubspec.yaml` + `pubspec.lock` (`fake_async` direct dev);
README (Session C subsection); this report.

### Session C corrections (2026-12-10 review, ACCEPT WITH CORRECTIONS)

**full suite run after last code change: yes, sha
d0efaeede6e1d146f9bc491031a7dc41cf0a22ea** (current gate state at that
commit: package 248 passed, coverage 845/845; example 73 passed).
Separately, for the Session C initializing-formals-fix question: sha
`9c2cd0d702f3ed90172e29e36c0e5e62c936fd20` - the last Session C code
change was the initializing-formals fix in `inbox_pull_trigger.dart`;
after that fix the example analyze was re-run clean, and BOTH full suites
then ran after the fix - package `flutter test --coverage` (248 passed,
845/845) and example `flutter test` (67 passed) - all contained in that
commit. The corrections round then re-verified STEP 0 at that sha by
measurement (branch `feat/notification-kit-oem-coverage-2026-12-10`, tree
clean, 248 passed, 845/845 = 100%, example 67 passed), then added tests
only (no library code changed) and re-ran both full suites after the last
test change (numbers below).

First-pull evidence (new widget tests in `demo_app_test.dart`, each drives
the real app-open pull with `enableInboxPullTriggers: true` and asserts
`tester.takeException()` is null - never crashes - plus a concrete text
state - never a blank screen):

- `first pull shows the empty state when the inbox is empty` - asserts
  `getNotificationsCalls == 1` after the app-open pull, then
  `No notifications yet.` findsOneWidget in the inbox.
- `first pull with cached data shows the stale offline line` - stale fake
  result with one cached row asserts
  `Showing cached notifications. You are offline.` (the stale signal) and
  the cached row title both findOneWidget.
- `first pull failure with no data shows an error and retry` - throwing
  fake asserts `offline` and `Retry` both findOneWidget.

**Explicit deviation from the prompt wording:** the corrections prompt
asked for "empty state plus the stale signal" on a first pull with no
last good data. The measured behavior differs: a stale signal exists
only with cached rows, so an empty first pull shows the empty state and
a cached first pull shows the stale signal (and a first pull that fails
with no cache shows the error state above). Rationale (source-verified):
`NotificationRepositoryImpl` returns `isStale: true` only in its
`cached.isNotEmpty` branch - stale means rows served from cache after a
remote failure; with no cached rows it rethrows, and the cubit emits
Error rather than an empty+stale state. A combined empty+stale state
therefore does not exist in the shipped semantics; the three tests above
evidence each outcome explicitly (never blank, never crashing) instead
of asserting a combined state the code cannot produce.

Banner/checklist preservation under pulls (new widget tests, each asserts
the repository call count increased after a foreground-resume pull, then
asserts the Session B state is still rendered):

- `pulls do not clear the denied banner` - `inbox-permission-banner` key
  and `Notifications are off` text persist after the pull.
- `pulls do not clear the permanently denied banner` - banner key,
  `Notifications are blocked`, and `cannot ask again` persist.
- `pulls do not clear the missed-reminder checklist guidance` -
  `health-guidance`, `health-open-checklist`, `Missed reminders: 1`, and
  `health-missed-pull-preserve-miss` persist after the pull.

Fallback-chain statement (unconditional): any user-facing action
surfaced from a pull result routes through the existing fallback chain -
battery-optimization settings, then App Info - via the unchanged
Session A/B settings paths; the pull itself never fires OEM component
attempts - it only calls the existing `NotificationsCubit.load()`.

Example coverage: the example is reported as test counts per the
Sessions A/B precedent (package coverage 845/845 = 100% is the floor; no
example ratio is claimed as a gate). Measured for the new code only, from
the final example `flutter test --coverage` lcov:
`example/lib/inbox_pull_trigger.dart` **30/30** DA lines covered (overall
example lcov measured 798/870 in the same run, reported here as a count
only, not as a floor).

Corrections-round gates (measured fresh): focused demo+inbox+trigger set
**35 passed**; then full package `flutter analyze` clean, `dart format`
clean (49 files, 0 changed), `flutter test --coverage` **248 passed**,
**845/845 = 100%**; full example `flutter analyze` clean, `dart format`
clean (23 files, 0 changed), `flutter test --coverage` **73 passed**
(+6 vs 67: the six evidence tests above). This corrections commit touches
only `example/test/demo_app_test.dart` and this report; no library code
changed.

Local-commit statement: the Session C, corrections, and this corrections
commit are local and unpushed and therefore not independently verifiable
from GitHub.

## D1/D4/D5 fixes - device-verification defects (2026-12-10)

Branch: `feat/notification-kit-oem-coverage-2026-12-10`, base
`32c49fe58b8c1bea11309ce9cc14fb943398f5e1` (Session C corrections round 2
tip), tree clean apart from this fix round's edits at STEP 0. Base
measured before any edit: package 248 passed, coverage 845/845 = 100%,
example 73 passed. **full suite run after last code change: yes** - both
full suites below ran on the final code in this commit (measured at the
working tree on base `32c49fe…`, before the local commit was cut).
Sessions A, B, and C were not redone; the Session A scheduler is
unchanged; D2/D3, P4/P5/P6, the reboot investigation, and R2-P3 were not
touched. No new dependency, no new platform channel, no new opener.
Local commit only; no push, no PR, no merge, no deploy.

Corrections round (review: ACCEPT WITH CORRECTIONS; base
`1ac85492dfdd8827e0f20d29114c3c7608da44fb`, STEP 0 at that HEAD measured
253 passed / 854/854 / example 77 passed): report-text only - D4
reframed as "copy unified, detection gap open" with the detection gap
recorded as named follow-up D4-DETECT, the merely-denied assertion
confirmed in the existing test, the D1 steps 1–2 App Info fallback
explicitly justified (not routed), all new test names enumerated, and
the D5 example wiring site pointed to by file and line. No code or test
changed in this round, so no D1/D4/D5 redo and no detection-gap fix.

### D5 - exact-alarm fallback record now persists across restarts

Root cause: `DefaultDeviceCapabilityService._exactAlarmFallbackUsed` was
in-memory only, so a recorded fallback reset to `null` (unknown) after a
process restart, violating the Session B sticky design.

Fix (`lib/src/core/device_capability.dart`): the constructor gains an
optional `Box<String>? capabilityBox` - the kit's existing Hive layer
(`hive_ce`, already a dependency; no new dependency added), following the
established pattern of the other Hive-backed kit stores whose box
lifecycle the app owns. When a box is supplied, the constructor seeds
the record from key `exactAlarmFallbackStorageKey`
(`'exact_alarm_fallback_used'`, storing `'true'`/`'false'`; any other
stored value reads as unknown/`null`) and `recordExactAlarmFallbackUsed`
keeps its sticky semantics (once `true`, never erased) and writes the
recorded value through to the box. The recorder signature is unchanged
(synchronous `void`), so the write is issued without awaiting it. Without
a box, behavior is exactly as before (in memory only). The example wires
this in `example/lib/main.dart`: line 23 opens the box
(`final capabilityBox = await Hive.openBox<String>('device_capabilities');`)
and line 52 passes `capabilityBox: capabilityBox` to
`DefaultDeviceCapabilityService` - persistence is active in the app, not
only in tests.

Tests (new group `persisted exact-alarm fallback record (D5)` in
`test/core/device_capability_test.dart`, RED first - compile failure on
the missing parameter/key - then GREEN; the 5 tests, by name):
`null until first recording against a fresh/empty store`;
`recorded fallback survives a fresh instance over the same store` (box
closed and reopened from disk - simulating a new process, not a new
object sharing in-memory state); `false recorded first is overwritten
by a later true` (including a fresh instance reading back `false`
before the overwrite); `true is never erased by a later false`;
`an unrecognized stored value reads as unknown`.

### D4 - copy unified, detection gap open (one shared copy source for both permission paths)

Both paths now render constants from one shared source,
`example/lib/permission_copy.dart`: `kPermanentlyDeniedPermissionCopy`
("Notifications are blocked. The app cannot ask again - open Settings to
turn them on.") for the permanently-denied state
(`NotificationPermissionStatus.permanentlyDenied`, Android USER_FIXED),
and `kDeniedPermissionCopy` for the merely-denied state - the counterpart
constant is `NotificationPermissionStatus.denied` (the Dart counterpart
of the Android USER_SET / denied-once flag). The home permission card
(`example/lib/pages/notification_demo_page.dart`, request path) and the
inbox banner (`example/lib/pages/inbox_page.dart`, status path) both use
these constants, so the two paths cannot drift again. The home card
previously used its own short strings ('Notifications are denied' /
'Notifications are blocked'); its two existing test pins were updated to
the shared copy. The health page's compact snapshot labels
('Notifications denied' / 'Notifications blocked' in `_permissionLabel`)
are a different, short-label surface and are unchanged.

**Follow-up defect D4-DETECT (superseded 2026-12-12 by the decided
section below; the text that follows is the round record):** unifying
the copy does not make the Android
*status* path able to detect USER_FIXED. In the locked upstream
`permission_handler_android` 14.2.1, `PermissionManager.checkPermissionStatus`
documents that a status check can never resolve to permanently-denied
on Android (the OS reports a permanently denied permission exactly like
a never-requested or just-denied one; only the request path, via
`toPermissionStatus`, can resolve to permanently denied). So on a real
Android device the inbox status path can still read `denied` where the
request path would resolve `permanentlyDenied`, and the user-visible
symptom (plain denied copy in the inbox for a permanently denied user)
is not yet fixed on device. The same-copy guarantee holds whenever the
state *is* permanently denied (the request path, and the status path on
platforms/fakes that can report it). **Decision owner requested**
(senior/kit-owner decision: accept request-path-only detection, change
kit permission-status semantics, or track an upstream
`permission_handler` change) - fixing D4-DETECT would change
permission-status semantics and likely needs a new kit API or an
upstream change, which is an abort condition, so it is explicitly NOT
fixed in this round. **D4 device verification is blocked on D4-DETECT**
(see the device table below); no device PASS is claimed for D4.

Tests (RED first, then GREEN): two new cross-path widget tests in
`example/test/demo_app_test.dart`, by name:
`home card and inbox show the same permanently denied copy` (asserts
the exact permanently-denied copy on both paths in the
`permanentlyDenied` state) and `home card and inbox show the same
denied copy`. The latter explicitly asserts the plain denied copy in
`NotificationPermissionStatus.denied` - not merely that the two paths
match: it sets `FakeLocalNotificationService(permission:
NotificationPermissionStatus.denied)` (`demo_app_test.dart:518-520`)
and asserts the exact text 'Notifications are off. Reminders will not
arrive until they are turned on.' on the home card (lines 530-536) and
again on the inbox (lines 542-548). Plus the two updated home-card pins
in `example/test/notification_demo_page_test.dart` (existing tests, not
counted in the +4).

### D1 - Phone Master walkthrough steps are tappable (or say why not)

The Transsion entry in `example/lib/brand_reliability_checklist.dart`
gains parallel per-step data: `stepDestinations` and
`stepNoTargetReasonsAr` (test-asserted to match `stepsAr` in length).
Step mapping:

1. "Open Phone Master > Toolbox > Auto-start management" - **no
   destination**. Reason (Arabic, always visible under the step):
   Phone Master cannot be opened automatically from here because no
   verified component exists (the single-source Gist component in the
   Phase 1 catalog is explicitly unverified and not shipped; Transsion
   component attempts remain skipped entirely per Sessions A/B); open
   Phone Master manually, then Toolbox, then Auto-start management.
2. "Allow the app's autostart from the list" - **no destination**.
   Reason (Arabic): this toggle is performed manually inside Phone
   Master after step 1; no settings page opens or performs it.
3. "App management > app list > choose the app" - destination
   `OemSettingsDestination.appInfo` (opens this app's App Info directly).
4. "Battery: allow background activity, stop idle-stop" - destination
   `OemSettingsDestination.batteryOptimization` (battery-optimization
   settings; the existing platform handler falls back to App Info when
   that page cannot be opened).

Why the App Info fallback is deliberately not used for steps 1–2:
routing them through the existing fallback chain (`openReliabilitySettings`:
component → battery-optimization settings → App Info; Transsion skips
the component) would open the battery-optimization list or this app's
own App Info page. Neither is Phone Master and neither contains this
app's autostart toggle *inside* Phone Master - step 1's target is a
page in a different OEM app, and step 2's toggle lives in that app's
own list, unreachable from system App Info. Landing the user on their
own app's page could be mistaken for step completion while leaving the
actual Phone Master action undone. App Info is the right destination
only where the step's target genuinely lives in this app's system
settings (step 3, and as the platform handler's fallback for step 4).
For steps 1–2 an explicit reason plus the manual Phone Master
instruction is therefore the honest behavior, not a missing fallback.

All four steps render tappable (keys
`checklist-step-transsion-1`..`4`, minimum 48dp target) through the same
existing opener as the checklist buttons
(`_open` → `capabilities.openSettings(destination)`, same platform
channel; no second channel or opener built). Steps 1–2 invoke no
opener; tapping one surfaces its documented reason in a SnackBar, and
the reason is also permanently visible inline (keys
`checklist-step-reason-transsion-1`/`2`) - nothing is silently static.
Other brands' steps are unchanged plain rows (D1 is scoped to the
Phone Master walkthrough); the Transsion entry still has no OEM button.

Tests (RED first - compile failure on the missing fields - then GREEN;
the 2 tests, by name): `transsion steps declare destinations and
no-target reasons` (data test asserting the exact destination list
`[null, null, appInfo, batteryOptimization]`, non-empty Arabic reasons
for steps 1–2, null reasons for steps 3–4, and no inline English
technical terms in the reasons) and `transsion walkthrough steps are
tappable with expected targets` (widget test asserting all four step
keys exist under the Transsion card, both reason keys render the
documented reason text, tapping step 3 invokes the opener with
`appInfo`, tapping step 4 with `batteryOptimization`, and tapping steps
1 and 2 shows the reason SnackBar while never invoking the opener).

### Device verification - D1/D5 PASS (device measurements), D4 BLOCKED on D4-DETECT (detection gap; device available)

In the fixes round `adb devices` was empty at session start and again
at the end; no emulator was used and no device evidence was faked.
Device verification was then run on the connected Infinix X6882
(serial `13372704AR007777`, Android 14 / SDK 34): debug APK installed
with `adb install -r`, UI driven by uiautomator-bounds taps, screenshots
and `dumpsys activity` top-activity records captured per step (evidence
files `06-d1-step3-tap.png`, `08-d1-step4-tap.png`,
`04-d1-step1-tap.png`, `05-d1-step2-tap.png`,
`23-health-fallback-used.png`, `24-health-after-restart.png` plus their
uiautomator XML dumps, kept locally with the verification session; no
system permission dialog was tapped). Results:

Local/unpushed statement: commits `968738c` (D1/D4/D5 corrections) and
`6b2b11a` (this device verification) are local and unpushed and
therefore not independently verifiable from GitHub. The device evidence
below is owner-relayed (captured in the verification session and
reported here; the screenshots and uiautomator dumps are kept locally,
not committed).

Scope of the PASS rows: D1 and D5 are PASS on the device measurements
below only. Final closure of the D1/D4/D5 workstream awaits review of
the *contents* of `968738c`, which is pending - the docs-only check
below does not by itself close the workstream (see the
unreviewed-contents statement under the mechanical-skip premise).

| Defect | Required on-device evidence (Infinix X6882) | Result |
|---|---|---|
| D1 | Tap a Phone Master walkthrough step; screenshot + dumpsys showing Phone Master or the fallback target opens | PASS - device measurements only (steps 3–4 open their targets; steps 1–2 reason-only, justification quoted below) |
| D4 | Reach USER_FIXED; screenshot both home-card and inbox paths showing the same permanently-denied copy | BLOCKED on D4-DETECT (detection gap; device available) - D4 is not device-verified |
| D5 | Trigger/set a fallback, kill the process, relaunch; health page still shows the fallback as used | PASS - device measurements only |

D1 measured per step (Transsion entry, detected brand first; health
brand tile read `transsion (INFINIX · Infinix X6882 · Android 34)`):
step 1 tap → SnackBar with the step-1 reason, `topResumedActivity`
stayed `com.mostafasayed.notification_kit_example/.MainActivity`;
step 2 tap → SnackBar with the step-2 reason, activity unchanged;
step 3 tap → `topResumedActivity=com.android.settings/.applications.InstalledAppDetails`
(App Info for "Notification Kit Demo"); step 4 tap →
`topResumedActivity=com.android.settings/.Settings$HighPowerApplicationsActivity`
("Battery Optimization" list opened directly, no App Info fallback
needed). No Phone Master page was opened and none is claimed: steps 1–2
show their documented reason exactly as designed. The justification for
steps 1–2 being reason-only (why App Info is not the right fallback for
these two steps), reproduced from the D1 fix section above so it can be
evaluated here:

> Why the App Info fallback is deliberately not used for steps 1–2:
> routing them through the existing fallback chain (`openReliabilitySettings`:
> component → battery-optimization settings → App Info; Transsion skips
> the component) would open the battery-optimization list or this app's
> own App Info page. Neither is Phone Master and neither contains this
> app's autostart toggle *inside* Phone Master - step 1's target is a
> page in a different OEM app, and step 2's toggle lives in that app's
> own list, unreachable from system App Info. Landing the user on their
> own app's page could be mistaken for step completion while leaving the
> actual Phone Master action undone. App Info is the right destination
> only where the step's target genuinely lives in this app's system
> settings (step 3, and as the platform handler's fallback for step 4).
> For steps 1–2 an explicit reason plus the manual Phone Master
> instruction is therefore the honest behavior, not a missing fallback.

What steps 1–2 actually verify on device: tapping each one surfaces its
documented reason (SnackBar, with the reason also permanently visible
inline) and opens no settings page - the honest manual Phone Master
instruction path, with nothing silently static.

D5 measured: exact alarms denied via uid AppOp
(`appops set --uid … SCHEDULE_EXACT_ALARM deny`; health then read
'Exact alarms not allowed' with fallback still 'not recorded yet').
First top-up scheduled 0 (the `health-demo-*` reminders were already
pending, so no exact attempt occurred); after Cancel-all cleared
pending notifications ('All notifications cancelled.'), the second
top-up reported 'scheduled 2, beyond window 1' and the health tile
flipped to 'Exact-alarm fallback was used / Some reminders were
scheduled inexactly.'. The persisted box
`app_flutter/device_capabilities.hive` (44 bytes) contains
`exact_alarm_fallback_used` → `true` (`strings` output). Then
`am force-stop` (pidof empty), cold relaunch, and the health tile
still read 'Exact-alarm fallback was used' - the record survived the
process restart. The exact-alarm AppOp was restored to `allow`
afterwards (verified via `appops get`).

D4-DETECT note for the D4 row: the device was connected (available) for
this verification - the block is the detection gap, not device
availability. Even with a connected device, the inbox *status* path may
not reach USER_FIXED (permission_handler_android 14.2.1 status checks
can never resolve permanently-denied), so the device check cannot
confirm the D4 fix until the detection gap is resolved. **D4 is not
device-verified.**

Mechanical-only skip premise - `968738c` is docs-only (measured):
`git show --stat 968738c38d95f46e4562737c2fd1902e5283254d` reports
`1 file changed, 102 insertions(+), 48 deletions(-)` touching only
`docs/internal/oem-notification-coverage-report-2026-12-10.md`;
`git diff --stat 1ac85492dfdd8827e0f20d29114c3c7608da44fb
968738c38d95f46e4562737c2fd1902e5283254d` reports the same single path -
`docs/internal/oem-notification-coverage-report-2026-12-10.md | 150
++++++++++++++-------`, `1 file changed` - confirmed by
`git diff --name-only` between the two hashes listing only
`docs/internal/oem-notification-coverage-report-2026-12-10.md`. No code
or test file changed in `968738c`; code is unchanged since `1ac85492`.

Unreviewed-contents statement: the contents of `968738c` are
unreviewed. The docs-only evidence above proves only that the commit
changed no code or tests; it does not constitute a review of the 6
D1/D4/D5 correction items in that commit (D4-DETECT follow-up defect
with decision owner, D4 device-row note, D1 steps 1–2 fallback
justification, merely-denied assertion, test enumeration, D5 wiring
pointer). Final D1/D4/D5 workstream closure therefore awaits that
content review, not just the docs-only check.

Full-suite wording (reconciled, one wording only): the 253 passed /
coverage 854/854 = 100% / example 77 passed result is **measured fresh
at STEP 0 of this round at HEAD
`168b01a84214e216cf39602c274c9204cc533a18`** - it belongs to that hash
for this round (code unchanged since `1ac85492`, so the identical
result holds here); it is not cited from a prior run.

### D4-DETECT - decision brief (open, blocked on decision)

The D4-DETECT entry above stands as recorded. A source-verified
decision brief for the decision owner now exists at
`docs/internal/d4-detect-decision-brief-2026-12-11.md` (gap
established from the locked `permission_handler_android` 14.2.1
source and upstream docs; not device-verified - the
platform-interface docs, the upstream permanently-denied guide, and
pub.dev latest-version check; two-path map with file:line; options
a–f evaluated; one recommendation with rationale; the exact
forwardable question). Status was open at that round and is now
**decided 2026-12-12** (see the next section, which supersedes the
open/blocked status). No device PASS is claimed for D4 by this record.
This section does not restate the brief's analysis.

### D4-DETECT - DECIDED 2026-12-12: neutral passive copy, request on tap

> Decided 2026-12-12: passive permission-status copy stays neutral and never claims permanent denial before a request result; every enable action calls `requestPermission()` on tap and branches on that result (granted continues, denied keeps the neutral explainer with retry, permanentlyDenied offers the Settings path).

Decision (owner, 2026-12-12; web research plus both reviewers
agreeing): passive permission-status copy stays neutral and never
claims permanent denial before a request result; every enable action
calls `requestPermission()` on tap and branches on that result
(granted continues, denied keeps the neutral explainer with retry,
permanentlyDenied offers the Settings path). This section supersedes
the open/blocked D4-DETECT lines above.

Platform-limit evidence: in the locked `permission_handler_android`
14.2.1 (example `pubspec.lock` at this HEAD), a status check cannot
resolve to permanently-denied on Android: the OS reports a
permanently denied permission through the status path exactly like a
never-requested or just-denied one, and only the request path can
resolve to permanently denied (returning it immediately, with no
dialog, when permanently denied). A passive read therefore cannot
honestly distinguish `denied` from `permanentlyDenied` on Android.

Rejected alternatives: (1) persisting a `permanentlyDenied` verdict
or an asked-before flag and inferring permanent denial from it -
rejected because a stored verdict goes stale when the user changes
Settings or reinstalls, and upstream guidance is never to persist
the verdict; no such persistence was added (grep proof below).
(2) Changing kit permission-status semantics or adding a new kit API
to detect permanent denial passively - rejected as unnecessary once
passive copy is neutral and detection happens on the request path.
(3) Waiting for an upstream `permission_handler` change - rejected
because the request-path contract already gives an honest signal at
tap time. The brief's options a-f remain in
`docs/internal/d4-detect-decision-brief-2026-12-11.md`.

Passive-path audit (every passive permission-status display path,
with file:line at implementation): inbox banner passive read at
`example/lib/pages/inbox_page.dart:56` (initState refresh,
`_refreshPermissionStatus` at line 54) rendering through
`_buildPermissionBanner`; home permission card passive read at
`example/lib/pages/notification_demo_page.dart:105`
(`_refreshPermission` at line 103, called from initState line 63)
rendering through `_buildPermissionCard`; health-check tile passive
snapshot read at `lib/src/core/device_capability.dart:180`
(`notificationPermission: await _notifications.permissionStatus()`)
rendered by `_permissionLabel` in
`example/lib/pages/device_health_page.dart`. No other passive
permission display path exists in `lib/` or `example/lib/` (audit
command: `rg -n "permissionStatus|permanentlyDenied|requestPermission"
lib example/lib --glob "*.dart"`; the only copy surfaces are the
three above plus the shared constants).

Implementation (example code only; no `lib/` change): shared copy in
`example/lib/permission_copy.dart` (`kDeniedPermissionCopy` at line
22 is the neutral passive copy for every non-granted passive status;
`kPermanentlyDeniedPermissionCopy` at line 29 is request-result
only). Inbox: `_enableNotifications` at
`example/lib/pages/inbox_page.dart:71` calls `requestPermission()`
on tap; the blocked copy and the `inbox-open-settings` button appear
only when `_permissionBlockedAfterRequest` (line 44) was set by that
tap returning permanentlyDenied; otherwise the banner shows the
neutral copy with `inbox-enable-notifications` (line 235). Home
card: `_requestPermission` at
`example/lib/pages/notification_demo_page.dart:120` sets the flag
(line 54, assigned line 129); passive permanentlyDenied now shows
the neutral copy (line 382) and the `request-permission` button,
and only the flagged state shows the blocked copy and
`open-settings`. Health page: `_enablePermission` at
`example/lib/pages/device_health_page.dart:144` calls
`requestPermission()` on tap (line 151); `_permissionLabel`
(lines 293-297) returns the neutral `Notifications not enabled` for
both passive non-granted statuses and `Notifications blocked` only
when flagged; the `health-enable-permission` button (line 422)
shows for passive non-granted states and the
`health-open-permission` settings button (line 428) only when
flagged. No surface calls `requestPermission()` from screen open,
resume, or refresh (only the three tap handlers above).

No-persistence grep proof: `rg -n
"hasAsked|permissionAsked|askedPermission|permanentlyDenied.*[Pp]ersist|persist.*[Pp]ermission|SharedPreferences"
lib example/lib --glob "*.dart"` returned no matches (exit 1) after
implementation. The only Hive use is the existing notification and
capability stores; no permission verdict or asked-history key exists.

Tests (RED first: 7 failures on the pre-change code across the four
example test files, then GREEN): changed assertions, by test name -
inbox `shows a banner when notifications are denied` (now asserts
`requestCalls` 0 and `openSettingsCalls` 0 on passive display, no
`inbox-open-settings`, then tap enable gives `requestCalls` 1);
inbox `shows a banner when notifications are permanently denied`
renamed to `passive permanent denial shows neutral copy until
request returns it`; demo page `opens the system settings after a
permanent denial` renamed to `passive permanent denial stays
neutral until request returns it` (blocked copy text also changed:
the em dash is gone, now two sentences); demo app `pulls do not
clear the permanently denied banner` (now neutral copy plus zero
request/settings calls across resume); demo app `home card and
inbox show the same permanently denied copy` renamed to `home card
and inbox show neutral copy for passive permanent denial`; health
`per-item settings buttons open their destinations` (permission leg
now taps `health-enable-permission` and asserts `requestCalls` 1,
`openSettingsCalls` 0); health `permission and exact buttons hidden
without the service` (also asserts no enable button). New test:
health `passive permanent denial is neutral until request returns
it`. The README permission section now documents this pattern
(neutral passive copy, request on tap, branch on result, platform
limit, no persisted verdict).

### Gates (measured, final code)

Focused during work: package `test/core/device_capability_test.dart`
**21 passed**; example demo+inbox+demo-page+checklist set **50 passed**.
Final: package `flutter analyze` clean; `dart format
--set-exit-if-changed lib test` clean (49 files, 0 changed);
`flutter test --coverage` **253 passed** (+5 D5 tests vs 248), coverage
**854/854 = 100%** (+9 lines, no uncovered `DA` lines - floor raised,
not breached). Example: `flutter analyze` clean; `dart format` clean
(24 files, 0 changed, +1 `permission_copy.dart`); `flutter test`
**77 passed** (+4 vs 73, enumerated: D4 `home card and inbox show the
same permanently denied copy` and `home card and inbox show the same
denied copy`; D1 `transsion steps declare destinations and no-target
reasons` and `transsion walkthrough steps are tappable with expected
targets`; existing pins updated where the shared copy replaced the
home card's short strings). Bidirectional shared-code trigger applied: this round
touches shared package code used by the example
(`capabilityBox` on `DefaultDeviceCapabilityService`), so both full
suites were run, as above. CI remains the backstop, not a substitute.

Files in this commit: `lib/src/core/device_capability.dart` (+ package
tests); example `lib/main.dart`, `lib/permission_copy.dart` (new),
`lib/brand_reliability_checklist.dart`,
`lib/pages/brand_reliability_checklist_page.dart`,
`lib/pages/inbox_page.dart`, `lib/pages/notification_demo_page.dart`
(+ example tests); `README.md`; this report.
