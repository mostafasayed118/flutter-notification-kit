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
