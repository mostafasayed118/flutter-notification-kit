# Notification gaps and workflows verification - 2026-12-12

Read-only verification of every notification workflow in the kit and the
example app. No code was changed for this document. Device evidence for the
rows marked "device" was captured during the companion physical-device run
(Item 2, same session) and stored outside the repository under
`%TEMP%\opencode\device-audit\` (screenshots and uiautomator dumps, never
committed).

- Branch: `docs/gaps-workflows-audit-2026-12-12`
- Base: master merge commit `994162ab49d625a8e929dc187adfedfc274abad1`
  (local and remote agreed at STEP 0; PR #17 merge present, so the run
  proceeded).
- Package version at base: `0.3.0` (`pubspec.yaml:3`).
- Method: source read at the base commit, test names read from the test
  files, and one physical-device pass (Infinix X6882, Android 14) for the
  workflow rows a device can prove. Line references below were verified
  against the tree at the base commit this session.

Verdict key: **DONE** = implemented, tested, and traced end to end.
**GAP** = present but broken, half-wired, or demo-only where a kit/host
consumer would expect a complete path. **BLOCKED** = cannot complete
without an external input named in the gap register.

## 1. Completeness matrix

Layer shorthand: UI -> `NotificationsCubit`
(`lib/src/presentation/cubit/notifications_cubit.dart`) -> use cases
(`lib/src/domain/usecases/`) -> `NotificationRepositoryImpl`
(`lib/src/data/notification_repository_impl.dart`) -> remote/local data
sources. Shade scheduling/show bypasses the cubit: UI ->
`FlutterLocalNotificationService`
(`lib/src/core/local_notification_service.dart`).

| ID | Workflow | Trigger and layer path | Implementation (file:line) | Test evidence (by test name) | Verdict |
| --- | --- | --- | --- | --- | --- |
| W01 | Inbox pull on app open | App start -> `handleForeground()` -> cubit `load()` -> get-notifications use case -> repository -> remote fetch -> Hive cache -> Loaded state -> inbox list | `example/lib/demo_app.dart:77-81,89-96`; `example/lib/inbox_pull_trigger.dart:76-84`; `example/lib/main.dart:42-47` (extra prime pull, see A2) | `pull triggers fire on open, resume, and interval, and stop in background` (`example/test/demo_app_test.dart`); inbox pull trigger suite (`example/test/inbox_pull_trigger_test.dart`, 7 tests); device Row 6 (fresh install seeded 13 unread on open) | DONE |
| W02 | Pull on resume | Lifecycle `resumed` -> `handleForeground()` -> same load path as W01; `paused/hidden/detached` cancels the timer | `example/lib/demo_app.dart:99-110`; `example/lib/inbox_pull_trigger.dart:81-92` | `repeated foreground resumes do not duplicate the timer`; `timer is cancelled when the app goes to background` (`inbox_pull_trigger_test.dart`); device Row 6 resume | DONE |
| W03 | Periodic foreground sync | After each pull a `Timer` re-arms: 60s poll, backoff to 5min after 3 consecutive failures, success resets | `example/lib/inbox_pull_trigger.dart:8-17,68-73,100-116`; constants are documented as proposed defaults pending senior approval (`inbox_pull_trigger.dart:3-7`) | `custom constants drive interval, threshold, ceiling, and reset`; `a throwing pull counts as a failure and success resets` (`inbox_pull_trigger_test.dart`) | DONE (defaults unapproved, see C3) |
| W04 | Repository fetch, retry, cache fallback | Cubit load -> repository: remote fetch with 10s timeout, max 3 attempts, jittered backoff from 500ms; non-empty cache short-circuits to stale data on first failure; success merges cached read-ids and writes the trimmed cache | `lib/src/data/notification_repository_impl.dart:31-32,47,62-120,177-189`; remote seam `lib/src/data/datasources/notification_remote_data_source.dart:6` | `falls back to the cache when the remote source fails`; `returns stale cache when the remote call times out and cache has data`; `keeps cached read state on top of fresh remote data` (`test/data/notification_repository_impl_test.dart`) | DONE |
| W05 | Unread count | Three local sources: cubit derives count from the loaded list; repository `getUnreadCount()` counts cache only (no use case exists); demo home page reads the repository into its own `setState` field | `lib/src/presentation/cubit/notifications_cubit.dart:44-46`; `lib/src/data/notification_repository_impl.dart:127-130`; `example/lib/pages/inbox_page.dart:283-286`; `example/lib/pages/notification_demo_page.dart:60-65,79-89,327-330` | `shows items newest first and the unread count` (`inbox_page_test.dart`); `getUnreadCount counts unread cached notifications` (repository test); device Row 6 (inbox 13 unread, see mark-read) | GAP (home text is not bound to the cubit, so periodic pulls do not re-render it; see A1) |
| W06 | Launcher / iOS badge | Badge number is caller-supplied per `show`/`schedule` only; Android receives only the channel `showBadge` flag, no numeric badging; pulls and mark-as-read never push a badge | `lib/src/core/local_notification_service.dart:53,203-213,267,476-491`; `example/lib/pages/notification_demo_page.dart:154-161,173-196,360-364` | `sends Darwin details, badge and sound on iOS`; `forwards the badge number on iOS` (`local_notification_service_test.dart`) | GAP (device Row 6: launcher showed a dot only, never the unread number; see C1) |
| W07 | Mark read (local state) | Inbox tile tap -> cubit `markAsRead` -> use case -> repository serialized local write -> Hive read-modify-write -> item replaced read, count decremented; failure emits a failed state with a 10s Retry snackbar | `example/lib/pages/inbox_page.dart:112-121,129-137,245-263,293-295`; `lib/src/presentation/cubit/notifications_cubit.dart:60-111`; `lib/src/data/notification_repository_impl.dart:122-124`; `lib/src/data/datasources/notification_local_data_source.dart:100-115` | `marks an item read and opens its link`; `shows a 10 second SnackBar with Retry when markAsRead fails` (`inbox_page_test.dart`); `marks one notification as read` (Hive source test); device Row 6 (13 to 12 unread) | DONE for local state per the current owner decision (remote leg is B1) |
| W08 | 13 demo notification types | Example catalog declares 10 pharmacist + 3 patient types; UI splits the two audiences and renders one card per type | `example/lib/demo_notification_catalog.dart:86-217`; `example/lib/pages/notification_demo_page.dart:262-267,332-358` | `contains exactly the 13 documented pharmacy types` (`demo_notification_catalog_test.dart`) | DONE (demo configuration; the kit treats type as an app-defined string) |
| W09 | 6 notification channels | Example config declares 6 channels with distinct sounds; kit creates every channel at init and diff-checks existing channels | `example/lib/demo_notification_catalog.dart:227-304`; `lib/src/core/local_notification_service.dart:188-199,392-442` | `configures the plugin and creates every channel`; `config is valid and every type maps to a channel with a sound` (`demo_notification_catalog_test.dart`); device Row 7 (dumpsys: all 6 channels present with sound resources, vibration enabled) | DONE |
| W10 | Tap to route, foreground | Plugin foreground callback parses the payload into a `NotificationLink` on a broadcast stream; demo waits a frame, dedups, and pushes the named route | `lib/src/core/local_notification_service.dart:188-191,511-516`; `lib/src/models/notification_link.dart:25-72`; `example/lib/demo_app.dart:76,132-149,183-224` | `emits taps that arrive while the app is running`; `opens a link that arrives while the app is running`; `does not push the same link page twice`; device Row 8 foreground PASS | DONE |
| W11 | Tap to route, background | No `onDidReceiveBackgroundNotificationResponse` is registered anywhere in `lib/` or `example/lib/` (verified by grep this session: zero matches). A background-process tap still routed on the test device through the launch activity intent, but there is no Dart background-delivery callback | `lib/src/core/local_notification_service.dart:187-191` (foreground callback only); launch-details fallback `lib/src/core/local_notification_service.dart:326-336` | No distinct background-tap test exists (foreground tap and launch-link tests only) | GAP (device Row 8 background PASS by launch intent; callback path is half-wired, see A10) |
| W12 | Tap to route, terminated | Process dead: content intent recreates the activity; `_bootstrap()` calls `initialize()` then `initialLink()` from launch details and opens the link | `lib/src/core/local_notification_service.dart:326-336`; `example/lib/demo_app.dart:112-122,132-149` | `initializes the service and opens the launch link`; `returns no launch link when the app was not launched`; device Row 8 terminated PASS (process killed, new pid after tap, link page `/orders/ORD-1043`) | DONE |
| W13 | Permission passive copy (neutral) | Passive `permissionStatus()` reads only; neutral copy on home card, inbox banner, and health tile; blocked copy appears only after a request on that same surface returned permanently denied | `lib/src/core/local_notification_service.dart:338-341,557-566`; `example/lib/permission_copy.dart:7-12,22-31`; home `example/lib/pages/notification_demo_page.dart:60-64,103-118,374-390`; inbox `example/lib/pages/inbox_page.dart:50-69,201-221`; health `example/lib/pages/device_health_page.dart:98-101,290-298` | `pulls do not clear the denied banner`; `pulls do not clear the permanently denied banner`; `home card and inbox show the same denied copy` (`demo_app_test.dart`); device Rows 1 and 4 passive checks PASS | DONE |
| W14 | Permission request-on-tap branching (D4-DETECT) | Every enable tap calls `requestPermission()` and branches on the result: granted = success copy, denied = neutral explainer with retry, permanentlyDenied = blocked copy plus Settings path (only then) | `lib/src/core/local_notification_service.dart:343-346`; `example/lib/pages/notification_demo_page.dart:120-152,413-435`; `example/lib/pages/inbox_page.dart:71-110,227-238`; `example/lib/pages/device_health_page.dart:144-167,417-435` | `explains and requests the Android 13 permission` (`notification_demo_page_test.dart`); `maps a requested permission`; `reads and requests the Android permission` (service test); device Rows 2, 3, 4 PASS (D4 verdict in section 4) | DONE |
| W15 | OEM health check | Health page refresh = device-info provider + passive permission + battery channel query + exact-alarm check + recorded fallback + deep-link attempts; guidance card is gated live on the snapshot | `lib/src/core/device_capability.dart:156-186`; `lib/src/models/device_capability.dart:108-171`; `example/lib/pages/device_health_page.dart:69-114,265-273,342-413` | `combines brand, permission, battery and exact state`; `carries the recorded exact-alarm fallback, stickily, once recorded` (`device_capability_test.dart`); `fallback tile shows the used state when recorded` and siblings (`device_health_page_test.dart`); device Row 9 PASS | DONE (copy drift and disabled-scheduling tile are A7/A12) |
| W16 | Brand reliability checklist | 12-brand data table in example code; detected brand sorts first; Transsion is the only priority entry with per-step destinations; every other brand is marked research-only | `example/lib/brand_reliability_checklist.dart:10-31,68-96,105-125`; `example/lib/pages/brand_reliability_checklist_page.dart:47-57,222-296` | `transsion entry has no OEM button, samsung has deeplink`; `transsion walkthrough steps are tappable with expected targets` (`brand_reliability_checklist_page_test.dart`); device Row 9 (Transsion steps 1-4 shown) | GAP (11 of 12 brands are research-only by their own data; see D3) |
| W17 | Exact-alarm scheduling | `schedule()` = ensure-init, scheduling-enabled guard, future-time check, permission check, pending-limit policy (iOS 64 / Android 500), serialized `zonedSchedule` with exact mode; platform exact-alarm errors are translated to a typed exception | `lib/src/core/local_notification_service.dart:224-294,276-281`; `lib/src/core/notification_schedule_policy.dart:17-19,43-48`; `lib/src/core/notification_schedule_time.dart:9-21` | `schedules a one shot notification without repeat components`; `translates the exact alarm platform error`; `serializes concurrent schedules at the iOS pending limit` (service test); device Rows 8 and 10 (schedules fired on the +10s demo path) | DONE |
| W18 | Inexact fallback | Only the rolling scheduler retries inexactly: on the translated exact-alarm message it flips to inexact for the rest of the pass and records the fallback once per falling-back call. Direct `schedule()` has no fallback; the demo schedule buttons preflight and refuse without exact permission | `lib/src/core/notification_rolling_scheduler.dart:411-441`; `lib/src/core/local_notification_service.dart:276-281`; `example/lib/pages/notification_demo_page.dart:173-204` | `falls back to inexact scheduling when exact is denied`; `invokes the fallback callback exactly once when the fallback is used`; `does not schedule when the exact alarm permission is refused` (`notification_demo_page_test.dart`); device Row 10 PASS | GAP (fallback exists in one of two scheduling paths; semantics decision is C5) |
| W19 | Rolling window and missed-reminder detector | Scheduler audits pending ids, fills cap minus pending soonest-first within a 7-14 day window (Android cap 200, Samsung 400, iOS static 60), upserts delivery records; missed = expected, past grace (15min default), never fired | `lib/src/core/notification_rolling_scheduler.dart:287-320,341-449,454-456`; example wiring `example/lib/main.dart:63-66` (no store passed, so the in-memory default is used) and health-page button `example/lib/pages/device_health_page.dart:215-235,482-486` | `schedules soonest first and skips past and beyond-window`; `caps iOS at 60 pending notifications`; `reports missed reminders and stops after firing is recorded`; `persists records, replaces by id and marks fired` (scheduler tests) | GAP in the example: `recordFired` is never called anywhere in `example/lib` (verified by grep) and the persistent Hive store is never wired, so the demo detector false-positives missed reminders after a restart (see A3/A4) |
| W20 | Scheduling opt-out (`schedulingEnabled: false`) | Config flag: init skips timezone loading but still initializes the plugin and channels; `schedule()` throws a named `StateError`; exact-alarm helpers report false without touching the platform; `show` and inbox paths are unaffected | `lib/src/models/notification_kit_config.dart:13,31-44`; `lib/src/core/local_notification_service.dart:162-172,228-231,316-367` | `defaults schedulingEnabled to true` (config test); `schedule throws a named StateError`; `exact alarm helpers report false while disabled` (service test) | DONE in the kit (health tile and rolling-scheduler interactions are A12; device row 11 is NOT RUN by design) |
| W21 | Retention limits | Config defaults 30 days / 100 items with validation (items at least 1, age non-negative); repository trims on cache write only and returns the full untrimmed merged list; repository constructor performs no validation and config values reach it only if the host passes them manually | `lib/src/models/notification_kit_config.dart:16-17,56-62,114-119`; `lib/src/data/notification_repository_impl.dart:23-26,35-36,113-119,154-175`; `example/lib/main.dart:38-39` | `cache retention defaults to 30 days and 100 items`; `rejects a non-positive cache item limit`; `retention honors configured age and item limits`; `trims notifications older than 30 days from the cache write`; `keeps only the 100 most recent notifications in the cache` | GAP (write-only enforcement, unvalidated repository inputs, manual plumbing; see A9 and C4) |
| W22 | Logout clear | No logout action exists on this branch: grep for logout/sign-out in `example/lib` returns zero matches. The package capability exists unused-for-logout: repository `clear()` -> Hive whole-box clear, documented "for example on sign out". The logout-clear implementation lives only on the stacked draft branch (gate intact, not merged) | `lib/src/domain/notification_repository.dart:17-19`; `lib/src/data/notification_repository_impl.dart:133`; `lib/src/data/datasources/notification_local_data_source.dart:117-120`; only `clear()` call in the example is Cancel-all (`example/lib/pages/notification_demo_page.dart:227`) | `clear delegates to the local cache`; `clears every cached notification` (no logout test on this branch) | BLOCKED (senior gate on clear-on-logout; device row 12 NOT RUN, no branch switching) |
| W23 | Backend contract implementation | The expectations document exists and is complete as a document (section 3 below). No backend implementation exists: the runtime remote in the example is the in-memory mock; the HTTP source is an unwired exemplar with no auth headers, no pagination, and no mark-read or unread-count calls | `docs/internal/backend-contract-expectations-2026-12-11.md:13-65`; `example/lib/http_notification_remote_data_source.dart:6-8,14-52` (header comment: not wired, no backend exists yet); `example/lib/main.dart:34` uses the mock | `times out when a request exceeds the configured timeout` (`http_notification_remote_data_source_test.dart`, 2 tests total for the exemplar) | BLOCKED (backend API shape not delivered; see register B) |

Counts: **DONE 14** (W01, W02, W03, W04, W07, W08, W09, W10, W12, W13,
W14, W15, W17, W20), **GAP 7** (W05, W06, W11, W16, W18, W19, W21),
**BLOCKED 2** (W22, W23).

## 2. End-to-end traces for the non-trivial workflows

Each trace is trigger -> layer path -> state change -> UI result, verified
against source this session. Workflows named broken, half-wired, or
demo-only are called out explicitly.

- **Pull chain (W01-W04).** Open/resume/interval -> `InboxPullTrigger`
  generation counter -> `_pullInbox()` -> cubit `load()` (sequence guard:
  only the latest load may emit) -> `GetNotifications` -> repository
  (10s timeout, 3 attempts, jitter; non-empty cache returns stale on first
  failure) -> merged list with cached read-ids overlaid -> serialized
  trimmed cache write -> Loaded/Empty (or stale Loaded / Error). Broken
  edge: cold start fires the `main.dart` prime pull **and** the open pull,
  and opening the inbox fires a third load; the guards discard stale
  emits, not duplicate fetches (A2). Demo-only: the whole trigger layer is
  example code; the kit has no sync trigger of its own.
- **Mark-read chain (W07).** Inbox tile tap -> cubit guard (must be Loaded,
  item must exist and be unread) -> use case -> serialized Hive
  read-modify-write -> `copyWith(isRead: true)`, count decremented with a
  floor of 0 -> navigation still happens even if the write failed (failure
  shows the Retry snackbar). Half-wired edge: the inbox trailing envelope
  icon does **not** toggle read; it cancels the platform notification, does
  not update cubit or cache, and has no error handling (A5). Cancel-all
  (`notification_demo_page.dart:224-236`) clears the Hive box but does not
  reset the cubit, so the inbox keeps stale state until its next load (A6).
- **Tap routing (W10-W12).** Foreground: plugin callback -> parsed link on
  the broadcast stream -> frame wait -> dedup by route+arguments signature
  -> `pushNamed`. Terminated: launch details -> same `_openLink`. Background
  (process alive, no foreground callback): routed on the test Infinix via
  the launch intent (device Row 8), but no background callback is
  registered, so there is no Dart delivery while backgrounded (W11/A10).
  Half-wired edge on every surface: a shade tap neither marks the item read
  nor records a rolling-scheduler firing; only inbox-list taps do.
- **Permission surfaces (W13/W14).** All three surfaces (home card, inbox
  banner, health tile) read passively and render neutral copy. Blocked
  copy and the Settings button appear on a surface only after that
  surface's own `requestPermission()` returned permanentlyDenied. The
  health page re-implements the same state machine with its own literal
  labels instead of the shared `permission_copy.dart` constants (A7).
- **Exact schedule and fallback (W17/W18).** Demo schedule button ->
  exact-permission preflight (refusal = snackbar, nothing scheduled) ->
  `service.schedule()` exact mode. Rolling top-up -> per-reminder
  `service.schedule()` -> translated exact-alarm error -> inexact retry ->
  sticky persisted fallback record -> health tile. The fallback record
  fires only on a real inexact retry; before that the tile correctly
  reads "not recorded yet" (device Row 10 observed all three states).
- **Health snapshot (W15).** Page open -> four sequential platform queries
  -> tiles render brand, permission, exact alarms, battery (unknown is
  rendered as unknown, never as off), fallback (unknown until recorded) ->
  guidance card appears when any tile is in a bad state. With
  `schedulingEnabled: false` the exact tile reads "not allowed",
  indistinguishable from a real denial (A12).

Demo-only subsystems (confirmed by source headers and the backend
expectations doc section 3): the inbox pull trigger and lifecycle wiring,
the permission copy constants, the 13-type/6-channel demo catalog, the
inbox page, the device health page, the brand checklist data and page, and
the link/unknown-route pages. The kit itself provides the cubit,
repository, and services only. Hosts must reimplement the trigger and
screen layers; nothing in the kit ships them.

## 3. Backend contract expectations (W23 detail)

Source: `docs/internal/backend-contract-expectations-2026-12-11.md`
(provisional, pending backend input; push cancelled by team decision,
in-app pull plus local shade only). The kit expects, at minimum:

1. **Actor/account:** a list endpoint returning the signed-in account's
   notifications as one cacheable list; account scoping comes from app
   auth, the kit has no auth concept (doc line 22).
2. **Endpoint and response shape:** one GET-style pull returning the full
   list; each item carries a stable, unique-forever `id` (the kit hashes
   it to the local shade id, so instability breaks cancellation), a
   canonical `type`, `title`/`body` strings, optional `route`, optional
   `relatedId`, and a required ISO-8601 `created_at` (doc lines 22-28).
3. **Read state:** open question Q1. Today read state is local-only and
   `markAsRead` writes only the cache; a server mark-as-read endpoint is
   required for parity and must be idempotent, returning the updated
   `unread_count` when that field exists (doc lines 29, 31).
4. **Server change handling:** a notification deleted server-side is
   simply absent from the next pull (whole-list cache replacement drops
   it locally; no tombstones expected, Q7, doc line 34). A server
   `unread_count`, when delivered, switches the badge source from the
   local count (doc line 30).
5. **Idempotency:** pull is naturally safe; mark-as-read must succeed
   silently for already-read or already-deleted ids; redelivery of the
   same id on later pulls is the normal case (doc line 33).
6. **Versioning:** no versioning scheme exists yet; the doc records none
   and flags pagination (Q4) and error taxonomy (Q5) as open. Any
   versioning rule is future backend input (doc lines 32, 58-60).
7. **Failure mapping:** non-2xx needs at least an HTTP status (JSON
   `code`/`message` if available). Timeouts, network errors, 5xx, and
   status-less failures are transient (3 jittered attempts); parse errors
   and 4xx are permanent (doc line 35, matching
   `notification_repository_impl.dart:177-189`). Note the current mapping
   treats 429 as permanent because only status >= 500 retries.

Known doc/code mismatch found this session: the doc requires the field
`created_at` (line 28) but the parser reads only `createdAt`
(`lib/src/models/app_notification.dart:37-39`, verified by grep). A
snake_case backend payload would fail parsing today (see A8).

## 4. Device confirmation summary (companion run)

From the physical-device pass (full evidence outside the repository):
Row 1 never-asked neutral PASS; Row 2 grant path PASS; Row 3 denied-once
neutral with retry PASS; Row 4 permanent denial PASS with the explicit D4
device verdict below; Row 5 ask-every-time NOT RUN (the device dialog
offers no such control, only Allow and Don't allow); Row 6 pull/unread/
mark-read observed (13 to 12) but launcher-badge agreement FAIL (dot only,
no number); Row 7 channels PASS; Row 8 tap routing PASS (foreground,
background, terminated); Row 9 health/checklist/battery-settings PASS;
Row 10 exact fire plus revoked-fallback persistence PASS; Row 13 reboot
reschedule PASS with delayed delivery (see the polish audit and final
report notes). Rows 11 and 12 were NOT RUN by design (config-time opt-out
has no device toggle in the example; logout is absent from this build).

**D4 device verdict (explicit):** on the Infinix (Android 14), passive
reads never claimed permanent denial, even after the system flag became
permanent (USER_SET + USER_FIXED): a freshly opened health page still
read "Notifications not enabled" and the inbox banner stayed neutral. The
blocked copy and the Open settings path appeared only after an enable tap
whose `requestPermission()` result was permanentlyDenied, on that surface.
Tapping Open settings opened the system App Info page for the example app
(`com.android.settings/.applications.InstalledAppDetails`). D4-DETECT
behaves as designed on device.

## 5. Gap register

### A. Fixable now (no backend delivery, no senior decision needed)

Each item states the smallest complete fix and its test.

- **A1. Home unread text is not bound to the cubit (W05).** Smallest fix:
  rebuild the home counter from cubit state (BlocBuilder/listener around
  the counter text in `notification_demo_page.dart`) instead of the
  page-local field. Test: extend `demo_app_test.dart` pull-trigger test so
  a background pull updating the cubit re-renders the home count.
- **A2. Duplicate cold-start fetches (W01).** Prime pull in `main.dart:44`,
  open pull in `demo_app.dart:80`, and inbox-open load in
  `inbox_page.dart:50` can all fetch back to back. Smallest fix: drop the
  prime pull (the open pull already seeds the count) or add a
  minimum-interval/no-op-if-fresh guard to the trigger. Test: trigger
  suite plus a demo-app test counting remote fetches across cold start.
- **A3. `recordFired` is never called in the example (W19).** Every
  scheduled reminder past its grace period will report as missed in the
  demo regardless of delivery. Smallest fix: call
  `rollingScheduler.recordFired(notificationId)` from the demo tap handlers
  (`demo_app.dart` `_openLink` and the inbox open path). Test: scheduler
  test already covers the API (`reports missed reminders and stops after
  firing is recorded`); add a demo-app widget test that a shade-tap route
  records the firing.
- **A4. Persistent delivery store is not wired in the example (W19).**
  `main.dart:63-66` constructs the scheduler with the in-memory default.
  Smallest fix: open a Hive box and pass `HiveReminderDeliveryStore` in
  `main.dart`, mirroring the capability box wiring. Test: existing store
  persistence test (`persists records, replaces by id and marks fired`)
  plus a demo restart smoke in the health page test.
- **A5. Inbox trailing icon is mislabeled and unsafe (section 2).** It
  cancels the platform notification without updating state and without
  error handling. Smallest fix: either remove the button or label it as
  cancel with a try/catch and a state refresh. Test: inbox widget test for
  the chosen behavior (no existing test pins the icon).
- **A6. Cancel-all does not reset cubit state (section 2).** Smallest fix:
  after `repository.clear()`, reload or reset the cubit from the demo page
  so a subsequently opened inbox cannot show pre-clear rows as fresh.
  Test: `resets the unread count after cancel all` exists for the counter;
  add an inbox-state assertion after cancel-all.
- **A7. Health page permission copy drift (W13/W15).** The health page
  uses its own literals ("Notifications not enabled" / "Notifications
  blocked") instead of the shared constants. Smallest fix: import
  `permission_copy.dart` (or move the strings into the tile labels) so the
  three surfaces cannot drift. Test: existing health tile tests pin the
  labels and must be updated to the shared strings in the same change.
- **A8. Parser accepts only `createdAt`, doc requires `created_at`
  (section 3).** Smallest fix: accept `json['createdAt'] ?? json['created_at']`
  in `AppNotification.fromJson`. Test: parser test with a snake_case
  payload (`throws FormatException when createdAt is invalid` sibling).
- **A9. Repository retention inputs are unvalidated (W21).** A negative
  `maxCachedItems` reaches `sublist` unchecked. Smallest fix: validate in
  the repository constructor (ArgumentError) mirroring config validation.
  Test: constructor tests for negative items and negative age.
- **A10. No background tap callback is registered (W11).** Smallest kit
  fix: pass an `onDidReceiveBackgroundNotificationResponse` that parses
  the payload and forwards valid links onto the same broadcast stream, so
  a live background isolate delivers like the foreground path. Test:
  service test with the fake platform asserting the callback is registered
  and forwards a valid link (mirrors `emits taps that arrive while the app
  is running`).
- **A11. README describes deleted/dead surfaces (W23 adjacent).** The
  README documents a removed `NotificationLinkResolver` (lines 320-337),
  claims `knownTypes` controls link opening (line 84), states the Android
  pending limit is unenforced (line 208), and carries a stale version and
  Dart floor (lines 3, 16, 21). Smallest fix: docs-only corrections in the
  same change. Test: none (docs), public-surface test unchanged.
- **A12. `schedulingEnabled: false` leaks into health and rolling
  behavior (W15/W20).** The health exact tile cannot distinguish disabled
  from denied, and the rolling scheduler propagates the disabled
  `StateError` uncaught. Smallest fix: add a `schedulingEnabled` field to
  `DeviceHealthSnapshot` (additive), render a disabled-specific tile, and
  make `scheduleUpcoming` return a skipped result instead of throwing.
  Tests: snapshot test for the new field; scheduler test for the disabled
  early return; health tile test for the disabled label.

### B. Blocked on backend API shape

- **B1. Remote mark-as-read (W07 remote leg, Q1).** The seam is identified
  (`notification_remote_data_source.dart` gains a mark-read call;
  `notification_repository_impl.dart:122-124` gains the remote leg with an
  ordering and retry decision), but read-state ownership is unanswered.
- **B2. Server `unread_count` and badge source switch (W06, doc line 30).**
- **B3. Pagination versus full-list contract (Q4).** The kit returns the
  full untrimmed list; a paginated backend needs page size, ordering, and
  a completeness signal.
- **B4. Auth, token handling, and TLS policy for the HTTP source.** The
  exemplar sends a bare GET with no headers and no cleartext policy
  (`http_notification_remote_data_source.dart:19-36`).
- **B5. Canonical type set, routes, and `relatedId` conventions (Q3/Q6).**
- **B6. Error taxonomy beyond status, including 429 semantics (Q5).**
- **B7. Deletion confirmation (Q7): absence-on-next-pull versus tombstones
  or a changes-since feed.**
- **B8. Wiring the HTTP remote into the example app** (depends on B1-B7;
  today the mock is the runtime remote).
- **B9. Server-side session revocation on logout** (client clear exists
  only on the stacked branch; token invalidation is backend scope).

### C. Blocked on senior decision

- **C1. Numeric launcher badge on Android and badge-sync semantics (W06).**
  Needs a badging dependency decision and an API decision (who pushes the
  number, and when: on sync, on mark-read, or both).
- **C2. Public barrel exports (W19 adjacent).** Implementations (including
  the rolling scheduler, a README headline feature) are reachable only via
  `src/` imports behind lint ignores; expanding the barrel changes the
  pinned public-surface test and the public API contract.
- **C3. Poll constants approval (W03).** 60s/5min backoff/3 failures/5min
  ceiling are recorded in code as proposed defaults pending senior
  approval (J-P1-20).
- **C4. Retention read-path enforcement (W21).** Trimming on read changes
  the documented "full untrimmed return" contract and stale-fallback
  contents.
- **C5. Automatic exact-to-inexact fallback inside `service.schedule()`
  (W18).** Today only the rolling scheduler falls back; moving the
  fallback into the service changes a public contract.
- **C6. Clear-on-logout merge decision (W22).** The implementation exists
  on the draft stacked branch; its gate text requires senior agreement to
  clear-on-logout before merge. Not this session, never without owner GO.
- **C7. `knownTypes` semantics.** Enforce filtering, or remove the field?
  Either is an API decision; until then the field is informational only
  (A11 fixes the documentation).
- **C8. "Instant notice" wording.** New workflow documentation describes
  instant notices (account activation, warehouse order arrival, agent
  disconnect), which sits against the standing team decision to cancel
  push and use in-app pull. Recorded as an open confirmation item; no code
  consequence taken this session.

### D. Blocked on device or iPhone

- **D1. iOS behavior is source- and test-only.** iOS badge numbers,
  provisional/limited permission mapping, and the 64-pending limit have
  no device evidence this session.
- **D2. Autostart state has no API on any OEM.** Manual walkthrough steps
  are the design; the health screen cannot report autostart state.
- **D3. Non-Transsion checklist entries are research-only (W16).** OEM
  components for Xiaomi/Huawei/Honor/Oppo/Realme/Vivo and the Samsung
  deeplink are unverified on their own devices.
- **D4. OEM boot-delivery variance.** On the test Infinix, rescheduled
  alarms were absent in the first two post-boot dumpsys captures and
  present (identical original trigger times) by the third, after unlock
  completed. Boot delivery timing is device-dependent.
- **D5. Samsung deeplink and other brand components** need their own
  hardware (same item as D3, called out because the Samsung path is the
  only non-manual component claim).

## 6. Known conflicts recorded (not resolved here)

- Patient registration as a separate account in the same app (new workflow
  document) versus the team decision of two separate apps.
- Order states simplified in the new workflow document versus the fuller
  list in the original requirements.
- The pharmacist-side patient-request module is not named explicitly in
  the new workflow document.
- The "instant notice" wording (C8) versus the pull-based delivery
  decision.

## 7. Summary

DONE 14, GAP 7, BLOCKED 2 across 23 workflows. Fixable-now gaps: A1-A12.
Blocked on backend: B1-B9. Blocked on senior: C1-C8. Blocked on device or
iPhone: D1-D5. No workflow that requires a device was marked PASS on
source evidence alone, and no row that could not run on the device was
marked PASS.
