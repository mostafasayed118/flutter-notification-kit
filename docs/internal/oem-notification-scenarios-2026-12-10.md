# OEM Notification Scenarios - flutter-notification-kit

Date researched: 2026-12-10. Sources: dontkillmyapp.com (per-brand OEM
behavior pages), Android Developers, Samsung Developer documentation, and
the `flutter_local_notifications` plugin README. This catalog is the
source of truth for Session A Phase 3 deep-link components: no OEM
component may be hardcoded in code before its evidence level is written
down here.

Evidence levels are part of each fact and must never be upgraded:

- **verified live** - observed on a real device in this project.
- **official** - stated by the platform/OEM vendor documentation named.
- **community** - reported by the dontkillmyapp.com community/practitioner
  sources; not vendor-official. Guard every launch with `resolveActivity()`.
- **reported** - reported figure, not an official guarantee.
- **unverified / single-source** - do not ship on this evidence alone.

Firebase Test Lab does not cover OEM behavior, so it is not evidence for
this catalog; only real-device results count. (Device-matrix evidence on
Infinix X6882 at the bottom is the only verified-live row here.)

## Summary table

| Brand / platform | Severity | Autostart setting | Battery setting | Deep-link availability | Evidence level |
|---|---|---|---|---|---|
| Xiaomi MIUI/HyperOS | worst | Autostart ON (off by default) | Battery saver: No restrictions | Component (community) + manual paths | community |
| Huawei EMUI/HarmonyOS | worst | App launch: Manage manually, all three switches ON | PowerGenie whitelist (no user setting) | Component (community) | community |
| Samsung One UI | worst | Never sleeping apps (user exception list) | Unrestricted battery (both steps required) | **Official** deeplink (only OEM with one) | official (deeplink) |
| Oppo ColorOS | high | Allow auto launch | Allow background activity | Component (community) | community |
| Vivo Funtouch OS | medium | Autostart ON | High background power consumption: allow | Component (community) | community |
| OnePlus OxygenOS | worst | Allow auto launch (per-app) | Deep optimization + Sleep standby optimization OFF; Allow background activity | No reliable component found; fall back to battery settings/App Info | community; component none |
| Realme Realme UI | medium | Allow auto-launch (app battery management) | Allow foreground/background activity; Optimize battery use OFF | ColorOS components (community) | community |
| Honor MagicOS | (inherits Huawei) | App launch: Manage automatically OFF, three switches ON | As Huawei | Huawei components (community); alternate system-manager package unverified | community; alternate package unverified |
| Infinix XOS / TECNO HiOS (Transsion) | highest for Egypt rollout | Phone Master Auto-start management: allow app | Allow background activity ON; Stop app when idle OFF | No public component verified; manual walkthrough is the primary path | community/manual; component unverified (single-Gist) |
| Stock Android / Pixel / Nokia Android One | none | n/a | Battery optimization settings (system list) | Standard official intents | official |
| iOS | none (no OEM problem) | n/a | n/a | Settings deep link only (system) | official/plugin README |

Evidence-level confirmation (Session A review, 2026-12-10): the Samsung
deeplink above is the **only** official-evidence OEM path in this catalog.
Every other OEM component (Xiaomi, Huawei, Oppo, Vivo, Realme, Honor) is
**community** evidence and must be labeled and treated as such - community
components are not verified. The unverified rows (Transsion single-Gist
component, Honor alternate system-manager package) are not shipped in
code; Session B must not treat any community component as verified.

## Per-brand pending-alarm ceilings (kit policy, not platform guarantees)

| Scope | Kit pending ceiling | Basis |
|---|---|---|
| iOS (rolling window) | 60 | Self-imposed safety margin under the hard 64 per-app cap (legacy Apple doc + plugin README; modern `UNUserNotificationCenter` docs do not restate the number). |
| Android default | 200 | Conservative default chosen for this kit (see Play policy / architecture sections). |
| Samsung Android | 400 | Documented exception: margin under the reported 500 concurrent alarms per app/UID figure. The 500 figure is **reported** (developer issue trackers: Tasks, Flet, Notifee), **not** a Samsung-official guarantee, so 400 is a margin under a reported figure, not a platform limit. Do not confuse with the Samsung Clock app UI limit of 100 alarms. |
| Enforcement | - | `NotificationSchedulePolicy` still enforces the hard platform limits (iOS 64) for direct `schedule()` calls; the rolling scheduler applies the lower kit ceilings above within them. |

## Xiaomi MIUI / HyperOS - severity: worst

- **What blocks/delays:** Autostart OFF by default. Battery saver freezes
  the app unless set to No restrictions. Security Cleaner force-stops
  apps. MIUI Optimization can break background tasks. Settings can
  re-enable themselves after major updates.
- **Settings paths:** Settings > Apps > Manage apps > [app] > Autostart ON;
  same app page > Battery saver > No restrictions.
- **Intent/component (community, NOT official - guard with
  `resolveActivity()`):** `com.miui.securitycenter` /
  `com.miui.permcenter.autostart.AutoStartManagementActivity`.
- **Tips:** Lock the app in Recents (drag card down).
- **Limits:** OEM killers can still delay/drop alarms for apps not
  configured as above; re-check after major MIUI/HyperOS updates.
- **Sources:** https://dontkillmyapp.com/xiaomi (2026-12-10, community);
  https://dontkillmyapp.com/ (2026-12-10).

## Huawei EMUI / HarmonyOS - severity: worst

- **What blocks/delays:** Protected Apps / App Launch with "Manage
  automatically". PowerGenie kills everything not on the Huawei
  whitelist; no user setting can add apps (ADB uninstall is the only fix
  and is NOT a viable instruction for pharmacists). No Google services on
  recent Huawei phones; distribute via AppGallery or direct APK.
- **Settings paths:** Settings > Battery > App launch > [app] > Manage
  manually, then turn ON Auto-launch, Secondary launch, and Run in
  background (all three).
- **Intent/component (community):** `com.huawei.systemmanager` /
  `com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity`.
- **Tips:** All three launch switches are required; missing one still
  allows kills.
- **Limits:** PowerGenie whitelist is closed to users; coverage on
  non-whitelisted apps cannot be promised.
- **Sources:** https://dontkillmyapp.com/huawei (2026-12-10, community).

## Samsung One UI - severity: worst

- **What blocks/delays:** Sleeping apps (unused ~3 days: Job/Alarm/
  Foreground Service restricted); Deep sleeping apps (unused ~16 days:
  no notifications or updates in background at all); Never sleeping apps
  is the user exception list. **Both** steps are needed: Unrestricted
  battery AND Never sleeping apps.
- **Settings paths:** Settings > Battery > Background usage limits;
  Settings > Apps > [app] > Battery > Unrestricted.
- **Intent/component (OFFICIAL - the only OEM with an official deeplink,
  Samsung Developer docs):** action
  `com.samsung.android.sm.ACTION_OPEN_CHECKABLE_LISTACTIVITY`, package
  `com.samsung.android.lool`, extra `activity_type` (`0` = sleeping,
  `1` = deep sleeping, `2` = never sleeping). The kit uses
  `activity_type = 2`.
- **Limits:** 500 concurrent alarms per app/UID is **reported**
  (developer issue trackers), NOT Samsung-official; kit ceiling is 400
  (see ceiling table). Do not confuse with the Samsung Clock app UI
  limit of 100 alarms.
- **Sources:** Samsung Developer documentation (official deeplink,
  researched 2026-12-10) https://developer.samsung.com/ ;
  https://dontkillmyapp.com/samsung (2026-12-10, community).

## Oppo ColorOS - severity: high

- **What blocks/delays:** Auto-start disabled by default; background
  services killed within ~2 minutes of screen-off; restrictions can
  re-enable after major updates.
- **Settings paths:** App info > Allow auto launch; App info > Battery
  usage > allow background activity.
- **Intent/component (community):** `com.coloros.safecenter` /
  `com.coloros.safecenter.permission.startup.StartupAppListActivity`.
- **Limits:** Re-check after ColorOS major updates.
- **Sources:** https://dontkillmyapp.com/oppo (2026-12-10, community).

## Vivo Funtouch OS - severity: medium

- **What blocks/delays:** Autostart is a special permission; a High
  background power consumption gate blocks background work when off.
- **Settings paths:** Settings > More settings > Applications > Autostart
  ON; Settings > Battery > High background power consumption > allow app.
- **Intent/component (community):** `com.vivo.permissionmanager` /
  `com.vivo.permissionmanager.activity.BgStartUpManagerActivity`.
- **Sources:** https://dontkillmyapp.com/vivo (2026-12-10, community).

## OnePlus OxygenOS - severity: worst

- **What blocks/delays:** Deep optimisation / Adaptive Battery is the
  main killer; Sleep standby optimisation disables network overnight;
  the battery optimisation setting is reported to revert randomly.
- **Settings paths:** Settings > Battery > Battery optimization >
  Advanced optimization - turn OFF Deep optimization and Sleep standby
  optimization; per-app Battery usage > Allow background activity ON,
  Allow auto launch ON.
- **Intent/component:** **None reliable found.** Fall back to battery
  settings + App Info + manual steps. Do not invent a OnePlus component.
- **Limits:** Settings may revert randomly (reported); re-check via
  health check / missed-reminder detection.
- **Sources:** https://dontkillmyapp.com/oneplus (2026-12-10, community);
  component absence = no reliable component found at research time.

## Realme Realme UI - severity: medium

- **What blocks/delays:** Shares the ColorOS base. App quick freeze
  blocks notifications and background running; Power saving / Super
  power saving terminates background processes.
- **Settings paths:** Settings > Battery > Power saving settings > App
  battery management > [app]: turn ON Allow auto-launch, Allow
  foreground activity, Allow background activity; turn OFF Optimize
  battery use.
- **Intent/component (community):** same ColorOS components as Oppo
  (`com.coloros.safecenter` /
  `com.coloros.safecenter.permission.startup.StartupAppListActivity`).
- **Sources:** https://dontkillmyapp.com/realme (2026-12-10, community).

## Honor MagicOS - no DKMA page

- **What blocks/delays:** Inherits the Huawei App Launch system.
- **Settings paths:** Settings > Apps > App launch > [app]: turn OFF
  Manage automatically; turn ON Auto-launch, Secondary launch, Run in
  background.
- **Intent/component (community):** same Huawei components
  (`com.huawei.systemmanager` /
  `com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity`).
  Honor devices with Google services may use a different system-manager
  package - **unverified**; do not ship that variant.
- **Sources:** no dontkillmyapp.com page (404 at research time,
  2026-12-10); Huawei App Launch inheritance per
  https://dontkillmyapp.com/huawei (2026-12-10, community) plus the
  researched Honor paths above.

## Infinix XOS / TECNO HiOS (Transsion) - severity: highest for Egypt rollout

- **What blocks/delays:** Phone Master (sometimes XManager) Auto-start
  management; Battery Lab / Power Marathon; Screen off push block /
  Screen off sleep; Power Boost; App Booster limited to 4 apps. Per
  dontkillmyapp.com on Tecno, the app can be completely halted, like
  frozen in time, until the user returns manually.
- **Settings paths:** Phone Master > Toolbox > Auto-start management >
  allow app; Settings > App management > App list > [app] > Battery >
  Allow background activity ON, Stop app when idle OFF.
- **Intent/component:** **No public component verified.** A single-author
  Gist reports `com.transsion.phonemaster` /
  `com.cyin.himgr.autostart.AutoStartActivity` - **single-source,
  unverified; do NOT ship on that evidence alone.** The manual walkthrough
  IS the primary path; Transsion component attempts are skipped entirely.
- **Verified-live evidence (this project, device matrix 2026-12-09):** on
  Infinix X6882 (Android 14): tap-to-route foreground PASS, tap-to-route
  terminated PASS, permission deny/grant PASS, exact-alarm grant/revoke
  PASS, badge PASS, sound PASS on retest; **reboot reschedule FAIL** (boot
  receiver declared, scheduled prefs survived reboot, phone unlocked
  before due time, yet no alarm re-registered by due+23 s; OEM autostart
  suspected, NOT proven - see the separate reboot follow-up ticket).
- **Sources:** https://dontkillmyapp.com/tecno (2026-12-10, community);
  single-author Gist component report (2026-12-10, unverified - not
  shipped); device matrix report
  `docs/internal/notification-kit-device-matrix-report-2026-12-09.md`
  (verified live, this project).

## Stock Android / Pixel / Nokia Android One - severity: none

- **What blocks/delays:** Doze defers `setExact`/`setWindow`;
  `setExactAndAllowWhileIdle` and `setAlarmClock` fire in Doze. App
  Standby buckets: Restricted bucket = 1 alarm/day; an untouched app
  moves to Restricted after 8 days on Android 13. Android 13+
  `POST_NOTIFICATIONS` runtime permission. Android 12+
  `SCHEDULE_EXACT_ALARM`, denied by default on Android 14 for most newly
  installed apps targeting Android 13+; `USE_EXACT_ALARM` only for
  alarm/calendar apps. Alarms are cleared on reboot; reschedule on boot.
- **Standard intents (official, safe):**
  `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` (no permission),
  `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` (restricted - see Play
  policy; do not ship), `ACTION_APPLICATION_DETAILS_SETTINGS`,
  `ACTION_REQUEST_SCHEDULE_EXACT_ALARM`.
- **Queryable (official):** `PowerManager.isIgnoringBatteryOptimizations()`,
  `AlarmManager.canScheduleExactAlarms()`. You cannot query autostart
  state on any OEM (no API); the honest signals are these two, the
  notification permission status, and outcome monitoring (missed-reminder
  detector).
- **Sources:** https://developer.android.com/develop/background-work/background-tasks/battery-optimizations
  (2026-12-10, official);
  https://developer.android.com/develop/background-work/background-tasks/alarms/exact
  (2026-12-10, official);
  https://developer.android.com/develop/ui/views/notifications/notification-permission
  (2026-12-10, official).

## iOS - no OEM problem

- **Limits:** Hard 64 pending notifications cap, silently discarded
  (legacy Apple documentation + plugin README; modern
  `UNUserNotificationCenter` docs do not restate the number). Kit rolling
  ceiling is 60 (margin, not a platform limit).
- **Authorisation:** can be denied/provisional; the app cannot re-prompt
  after denial - deep-link to Settings. Provisional authorisation
  delivers quietly to Notification Center.
- **Entitlements:** Time Sensitive (iOS 15+, needs capability, user can
  turn off per app and per Focus). Critical Alerts need a special Apple
  entitlement; do not plan on it.
- **Badge:** per-notification `content.badge`; iOS does not
  auto-increment or auto-clear - the app must set the count and clear it
  (set to 0) when the user opens the app or reads items.
- **Sources:** `flutter_local_notifications` plugin README (2026-12-10);
  Apple `UNUserNotificationCenter` documentation (2026-12-10, official -
  does not restate the 64 cap).

## Play policy

Do not ship REQUEST_IGNORE_BATTERY_OPTIMIZATIONS or USE_EXACT_ALARM. The direct one-tap battery exemption dialog is restricted; a pharmacy reminder app is not clearly in Android acceptable use cases (enterprise VoIP without FCM, safety, task automation, peripheral companion). That is an argument, not a clearance. The safe default is ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS (the system list, no permission, no declaration, no policy risk). SCHEDULE_EXACT_ALARM is allowed (user-granted) but is itself restricted on Play for non-alarm/calendar apps; treat the inexact fallback as the DEFAULT path, not an edge case. When SCHEDULE_EXACT_ALARM is denied or revoked mid-window, reschedule inexact, log it, and surface it in the health check screen (Phase 4).

## Architecture

A scheduled local notification is stored by AlarmManager and fires without the app running and without network. A notification that must first be pulled from the API needs the app (or a background job) to run first. OEM killers hurt pull-then-show far more than a pre-scheduled reminder. Therefore: pre-schedule locally at the moment the app is open and data is fetched (rolling window), treat the API pull as a refresh, not as the delivery mechanism, and re-schedule on every app launch and on BOOT_COMPLETED. Pre-scheduling REDUCES exposure to Doze and OEM killers; it does NOT eliminate it (Doze and OEM killers can still delay or drop alarms).

The goal is best-effort coverage with documented evidence levels, not a
guarantee across all OEMs.
