# Notification polish audit - 2026-12-12

Read-only polish audit of the notification kit and its example app across
performance, security, clean code, clean architecture, and
maintainability. No code was changed for this document. Every finding
carries severity (Blocker/Major/Minor), file:line evidence verified
against the tree this session, impact, and a recommended fix with an
effort size (S = small, hours; M = medium, days; L = large, a planned
wave).

- Branch: `docs/gaps-workflows-audit-2026-12-12`
- Base: master merge commit `994162ab49d625a8e929dc187adfedfc274abad1`
- Scope: `lib/` (package), `example/lib/` plus example Android host
  files, both pubspecs, both analysis options files, README, CHANGELOG.
  The package has no `android/` folder of its own: all native
  declarations are host-app copies in the example.

**Blockers: 0.** No shipped-enabled code path is remotely exploitable:
the HTTP exemplar is unwired, receivers are not exported, and there is
no browsable deep-link entry. The Major findings below are pattern and
privacy risks that materialize when hosts copy the demo wiring, plus
correctness-adjacent drift risks inside the kit. Totals: **Major 20,
Minor 37** across the five areas (Performance 3/10, Security 4/6,
Clean code 5/10, Clean architecture 4/6, Maintainability 4/5).

## 1. Performance

- **P1 (Major). Cold start is gated on disk, a full prime fetch, the
  timezone database, and sequential channel creation.**
  `example/lib/main.dart:20-23` awaits the documents directory, Hive
  init, and two box opens; `:43-47` awaits a full `getNotifications()`
  prime (remote fetch + cache decode + cache write) before `runApp` at
  line 57. `lib/src/core/local_notification_service.dart:163` then
  loads the entire IANA tz database synchronously inside `initialize()`
  (the demo defers this past the first frame at
  `example/lib/demo_app.dart:112-119`, but any early show/schedule pays
  it inline), and startup creates channels one awaited platform call at
  a time (`local_notification_service.dart:188-199,392-413`; 6 channels
  in `example/lib/demo_notification_catalog.dart:229-271`) after a diff
  check whose result is only logged (`:421`).
  Impact: slowest possible first frame, on the exact path every cold
  start takes. Fix (M): drop or defer the prime fetch (see Item 1 A2),
  load tz data lazily/off the first-frame path, and create channels
  concurrently where the platform API allows.
- **P2 (Major). Rolling top-up rewrites the whole delivery-record JSON
  once per reminder.** Each scheduled reminder ends with
  `await _store.upsert(...)` (`notification_rolling_scheduler.dart:434`),
  and the Hive store's upsert is a full `readAll()` decode plus full
  `jsonEncode` persist (`:187-198`, encode at `:182`). At the default
  caps (200 Android / 400 Samsung) a full top-up is O(n) decodes and
  O(n^2) rewrite bytes, plus one pending-ids audit per reminder inside
  `schedule()` (`local_notification_service.dart:243`) and one
  permission platform query each (P5). Fix (M): batch upsert API
  (single read-modify-write per `scheduleUpcoming` pass).
- **P3 (Major). Overlapping loads are discarded, not coalesced.** The
  cubit guard is a sequence counter (`notifications_cubit.dart:25-36`):
  a superseded `load()` still runs the full repository fetch, cache
  read, and cache write and only suppresses the emit. Startup can fire
  three loads (prime `main.dart:44`, open pull `demo_app.dart:80`,
  inbox-open load `inbox_page.dart:50`) with no in-flight guard in the
  trigger (`inbox_pull_trigger.dart:76-84,100-116`). Observed on device:
  after a force-stop cancelled real alarms, a top-up still reported
  "scheduled 0" from the stale pending list (see R10). Fix (M):
  in-flight Future memoization in the trigger/cubit and a
  minimum-interval guard.
- **P4 (Minor). `initialize()` has check-then-await without an in-flight
  memo.** `_initialized` is a plain bool (`local_notification_service.dart:153-159,495-499`);
  two concurrent first calls (bootstrap racing a fast user tap) can both
  run tz-load and plugin init. Fix (S): memoize the in-flight Future.
- **P5 (Minor). Every show/schedule performs a fresh permission platform
  query** (`local_notification_service.dart:205,240,501-509`), multiplied
  by rolling top-ups (P2). Fix (M): single permission check per rolling
  pass passed through the scheduler, or a short-lived cached status
  invalidated on request/settings-return.
- **P6 (Minor). The whole cache is decoded repeatedly per operation.**
  Hive `readAll()` synchronously `jsonDecode`s the single-key payload
  and sorts on every call (`notification_local_data_source.dart:52-87`);
  one load reads it up to three times (failure path
  `notification_repository_impl.dart:71-72`, success path `:96`,
  unread count `:127-130`). Bounded at 100 items, so impact is small
  today. Fix (M): memoize the parsed cache with write invalidation;
  ranked skip until profiled (see ranked list).
- **P7 (Minor). Hive `markAsRead` wastes a read.** Line 101 reads the
  raw box value, discards it, then `readAll()` re-reads and re-decodes
  everything before a full rewrite (`notification_local_data_source.dart:100-115`,
  verified by read this session). Fix (S): delete the dead read.
- **P8 (Minor). Successful loads await the full cache write before
  returning data** (`notification_repository_impl.dart:113-119`; sync
  `jsonEncode` of all items at `notification_local_data_source.dart:90-96`),
  putting write latency and disk flush on the UI critical path. Fix (S):
  return the list first and flush the write behind the serialized-write
  queue, keeping error visibility one load later.
- **P9 (Minor). Health snapshot queries run strictly sequentially**
  (`device_capability.dart:170-186`: device info, permission, battery,
  exact-alarm), four independent platform round-trips paid on every
  health refresh. Fix (S): `Future.wait`.
- **P10 (Minor). Badge number recomputation decodes the whole cache.**
  The demo calls `repository.getUnreadCount()` (full Hive decode + sort)
  on every show and schedule (`notification_demo_page.dart:155,175`)
  just to compute one integer, then rebuilds the page. Fix (S): pass
  the cubit-derived count the page already conceptually owns (see Item 1
  A1).
- **P11 (Minor). Whole-page rebuild scope in the example UI.** Demo
  `build()` re-runs two `where` audience filters and rebuilds all 13
  eager cards on any `setState` (`notification_demo_page.dart:258-267,294-358`);
  health actions `setState` the whole page including eager lists over
  missed reminders and attempts (`device_health_page.dart:75-79,505,522`);
  the inbox `BlocBuilder` has no `buildWhen` (the listener does, an
  asymmetry at `inbox_page.dart:127-199`) and `_buildList` re-sorts a copy
  every build (`:270-274`) although the Hive layer already sorts; the
  checklist builds all 12 brands eagerly and re-partitions its ordering
  twice per build (`brand_reliability_checklist_page.dart:85-96,104-117,255-256`).
  Fix (M): scoped builders (`ListView.builder`, `buildWhen`), cached
  filtered lists, drop the redundant sort.
- **P12 (Minor). JSON serialization inside equality.** `NotificationLink.props`
  computes `_argumentsSignature`, which sorts keys and `jsonEncode`s the
  full arguments map on every `==`/`hashCode`
  (`notification_link.dart:74-82`, verified by read). The demo dedup
  compares links on every navigation, and `jsonEncode` can throw on
  non-encodable argument values, turning equality into a throwing
  operation. Fix (S): precompute the signature once at construction
  (and make it non-throwing).
- **P13 (Minor). Synchronous JSON on the UI isolate, no `compute`
  anywhere.** Payload encoding per notification
  (`app_notification.dart:164-175`) and whole-body decode in the HTTP
  exemplar (`http_notification_remote_data_source.dart:43-50`) block the
  frame for large batches; the returned list is explicitly not
  display-capped (`notification_repository_impl.dart:157-160`). Fix (M):
  chunked/`compute` parsing past a size threshold (obsoleted in part by
  the backend pagination decision, B3 in Item 1).

## 2. Security

- **S1 (Major). The inbox is persisted in plaintext with no encrypted-box
  steering.** The whole list (title, body, type, related id, payload with
  route and arguments) is one JSON string under one Hive key
  (`notification_local_data_source.dart:90-96`; fields at
  `app_notification.dart:100-109`); the example opens plain boxes
  (`main.dart:22-23`, no `encryptionCipher`), and the library accepts
  only `Box<String>` (`notification_local_data_source.dart:32-36`)
  without documenting encrypted use. Anyone with device file access or a
  backup extraction (S5) reads full notification content at rest. Fix
  (M, guidance now / API with backend auth design): document and demo an
  encrypted box, and consider a typed factory so hosts do not hand-roll
  key storage.
- **S2 (Major). No lock-screen visibility control.** Channel config has
  no visibility field (`notification_channel_config.dart:9-44`) and
  neither Android nor Darwin details set one
  (`local_notification_service.dart:465-491`; Darwin hardcodes
  `presentAlert: true`). Titles and bodies show in full on the lock
  shade by platform default (observed directly in device Row 8 shade
  screenshots). Hosts cannot choose redacted/private per channel. Fix
  (M): add a visibility setting to channel config and plumb it through.
- **S3 (Major). Payload route trust boundary is only "starts with /".**
  `NotificationLink.tryParse` accepts any non-empty route beginning with
  `/`, including `/device-health`, `/inbox`, `//...`, and segments with
  `..` (`notification_link.dart:46-54`). In the example the catalog
  allowlist runs **after** the privileged health/checklist/inbox handlers
  (`demo_app.dart:183-223`), so a payload can open those screens directly
  via `pushNamed(link.route, ...)` (`:143`), and the README teaches
  exactly that pattern. A compromised or buggy backend payload navigates
  anywhere in the host app. Fix (M): allowlist-first routing (check the
  allowlist before privileged routes) and reject `//`, `..`, and query
  segments in `tryParse`.
- **S4 (Minor). The public `NotificationLink` constructor validates
  nothing** (`notification_link.dart:10-19`); validation exists only in
  `tryParse`, while the type doc claims a validated link. Any future code
  path fed by untrusted data can construct arbitrary routes. Fix (S/M):
  assert in the constructor or funnel through a validating factory
  (API-visible change, coordinate with C2 in Item 1).
- **S5 (Minor). No backup exclusion in the example manifest.**
  `example/android/app/src/main/AndroidManifest.xml:4-7` declares no
  `android:allowBackup`, `dataExtractionRules`, or `fullBackupContent`
  (verified by grep: zero matches), so platform-default backup may export
  the plaintext Hive boxes off-device. The README sign-out section does
  not mention backup exclusion either. Fix (S): `allowBackup="false"` or
  extraction rules excluding the box files, plus a README note.
- **S6 (Minor). Identifiers and errors reach logs verbatim when the
  debug logger is enabled.** The cubit logs the raw notification id
  (`notifications_cubit.dart:75`; demo ids are order ids like
  `ORD-1042`), and `DebugNotificationLogger.warning` appends the raw
  error (`notification_logger.dart:15-18`). Mitigating: the default
  logger is a no-op everywhere (`notifications_cubit.dart:16`,
  `notification_repository_impl.dart:30`, `local_notification_service.dart:124`).
  Fix (S): hash or truncate ids at log sites; never log payloads.
- **S7 (Minor). Cache-error redaction is inconsistent.** The outer catch
  strips source snippets (`notification_local_data_source.dart:44-49,78`)
  but the per-item catch logs the raw error (`:71-79`), and the rolling
  store has no redactor. The parser interpolates the raw `createdAt`
  string into its message (`app_notification.dart:43-45`), showing how
  cached content can echo through per-item errors. Fix (S): route all
  cache-parse errors through the existing redactor.
- **S8 (Minor). `clear()` wipes the entire Hive box**
  (`notification_local_data_source.dart:117-120`); safety relies only on
  a doc comment telling hosts to use a dedicated box. A host that shares
  a box loses unrelated data on sign-out. Fix (M): delete by known keys
  (the source already owns `cacheKey`, line 38) instead of
  `_box.clear()`, or assert the dedicated-box contract in debug builds.
- **S9 (Major, exemplar only). The HTTP source is unauthenticated with no
  TLS or cleartext policy.** It accepts any caller-supplied `baseUri`,
  sends a bare GET with no headers (`http_notification_remote_data_source.dart:19-23,33-36`),
  the main manifest declares no cleartext/network-security policy, and
  INTERNET exists only in debug/profile manifests, so a release build
  wired to this file has no permission at all. Hosts copying the one
  network example inherit unauthenticated fetching. Fix (M, with
  backend): an auth-header hook and a documented https-only default;
  ranked do-with-backend (Item 1 B4).
- **S10 (Minor). Exact-alarm permission is declared unconditionally and
  prompted mid-action.** The manifest declares `SCHEDULE_EXACT_ALARM`
  always (line 3) and the demo schedule tap auto-calls
  `requestExactAlarmsPermission()` (`notification_demo_page.dart:178`)
  when exact alarms are off. Exact-alarm permission is Play-policy
  sensitive, and docs already tell no-schedule apps to omit it
  (`README.md:490-513`). Fix (S): prompt only from the explicit health
  surface (which already has the button) and keep the demo preflight
  read-only.

Checked and clean: plugin receivers are `exported="false"`
(`AndroidManifest.xml:36-47`); the only exported activity is the
LAUNCHER activity with no browsable deep-link filter; the OEM `<queries>`
block is package-visibility only (`:62-75`); no `print(` calls exist in
`lib/` or `example/lib/`.

## 3. Clean code

- **C1 (Major). `knownTypes` is dead config documented as load-bearing.**
  The kit never reads it; its own dartdoc says informational only
  (`notification_kit_config.dart:49-54`), while the README claims it
  "controls which types may open a link" (`README.md:84,334`). Hosts will
  wire security-relevant expectations to a no-op. Fix (S): docs
  correction now (Item 1 A11); enforcement-or-removal is a senior
  decision (Item 1 C7).
- **C2 (Minor). `stableNotificationId()` is public API**
  (`app_notification.dart:178-189`, exported via the barrel at
  `flutter_notification_kit.dart:13`) although only used internally;
  hosts can come to depend on the 31-bit hash internals. Fix (S/M): hide
  it (breaking, coordinate with the API-surface decision).
- **C3 (Minor). Public `static const cacheKey`** is used only inside the
  class and tests (`notification_local_data_source.dart:38-39`):
  storage-layout detail promoted to API. Fix (S): make it private with a
  test-visible constant if needed.
- **C4 (Minor). Asymmetric capability API.** `lastDeepLinkAttempts`
  exists only on the implementation (`device_capability.dart:129-131`),
  not on the exported interface (`:27-61`), forcing downcasts to an
  unexported class. Fix (S): add it to the interface (additive).
- **C5 (Minor). Dead-ish checklist getter.** `leadsWithManualWalkthrough`
  (`brand_reliability_checklist.dart:82-83`) is referenced only by its own
  test, never by the page. Fix (S): use it in the page or remove both.
- **C6 (Minor). Unregistered route constant.**
  `NotificationLinkPage.routeName = '/notification-link'`
  (`notification_link_page.dart:9-10`) is never registered (router at
  `demo_app.dart:184-222`), inviting a future `pushNamed` that silently
  hits the unknown-route page. Fix (S): remove or register.
- **C7 (Minor). The HTTP source is dead in the app flow by its own
  comment** ("not wired into the demo flow because no backend exists
  yet", `http_notification_remote_data_source.dart:6-8`); ~52 lines and an
  `http` dependency are maintained for a hypothetical contract and will
  bit-rot against the real one. Fix (S): keep as a labeled exemplar with
  its test (recommended) or delete with the dependency; do not let it
  drift silently.
- **C8 (Major). Permission state logic is triplicated across three
  pages** (`inbox_page.dart:39-110`, `notification_demo_page.dart:49-152`,
  `device_health_page.dart:56-67,144-185`), with subtly different busy
  handling (health uses one `_busy` for all actions; the others use
  `_permissionBusy`) and, per A7 in Item 1, different copy literals. The
  shared-strings file claims the paths "cannot drift apart"
  (`permission_copy.dart:3-5`); the logic already has. Fix (M/L):
  extract one permission controller used by all three surfaces.
- **C9 (Minor). Identical snackbar helper duplicated verbatim** in the
  demo page (`:249-256`) and health page (`:256-263`), with three more
  inline variants elsewhere. Fix (S): one shared extension (example-local).
- **C10 (Minor). Duplicated type-to-title map.** The inbox fallback table
  (`inbox_page.dart:317-338`) duplicates the catalog's 13 type strings;
  adding a demo type means editing two files and the map silently rots.
  Fix (S): derive fallbacks from the catalog.
- **C11 (Major). Deep-link scaffolding is duplicated four times.** Dart
  `openReliabilitySettings` vs `openSettings`
  (`device_capability.dart:188-287`) differ only in step/target strings,
  and the Kotlin host handler mirrors the same duplication
  (`MainActivity.kt:123-239`); a failure-recording fix must be made four
  times. Fix (M): one parameterized attempt runner per language.
- **C12 (Minor). Byte-identical cubit message helpers** differing only in
  the fallback string (`notifications_cubit.dart:113-125`, verified by
  read). Fix (S): one parameterized helper.
- **C13 (Major). Magic numbers with dual sources of truth.** Retention
  defaults exist in both config (`notification_kit_config.dart:16-17`)
  and the repository impl (`notification_repository_impl.dart:31-36,47,186`),
  whose dartdoc admits callers must pass values to keep one policy;
  pending limits 64/500 are inlined twice in the policy file
  (`notification_schedule_policy.dart:17-30`); the rolling scheduler
  carries a second iOS ceiling (60) beside the policy's 64
  (`notification_rolling_scheduler.dart:287-320`); example values are
  unnamed (10s delay `notification_demo_page.dart:194`, `index < 3` and
  20 days `device_health_page.dart:224,228`). Resetting one default
  without the other silently splits policy. Contrasting good pattern
  already in tree: named poll constants (`inbox_pull_trigger.dart:8-17`).
  Fix (M): single named constants owned by config/policy, impls reading
  from them.
- **C14 (Major). Inconsistent error handling and silent swallows.**
  Failures surface as typed `NotificationKitException`, `StateError`,
  `ArgumentError`, or `FormatException` depending on the layer; the
  cubit distinguishes only the typed one (`notifications_cubit.dart:114,121`),
  so the rest collapse to generic copy; `_isTransient` returns true for
  *any* unknown error, retrying programming errors three times
  (`notification_repository_impl.dart:177-189`). Swallowed without a log:
  the prime catch (`main.dart:45-47`), inbox permission catches
  (`inbox_page.dart:66-68,86-91,102-107`), demo unread-read failure
  silently keeping a stale count (`notification_demo_page.dart:74-76`),
  health missed-reminder failure (`device_health_page.dart:87-89`),
  checklist ordering failure (`brand_reliability_checklist_page.dart:54-56`),
  device-info failure returning unknown unlogged
  (`device_capability.dart:142-144`, unlike `_info()` at `:147-154` which
  logs), and channel-diff check failures (`local_notification_service.dart:422-424`).
  Fix (M): one error taxonomy at the seams (programmer errors
  unretried, platform errors typed), and logger calls at every swallow.
- **C15 (Minor). Weak lint posture where it matters most.** The root
  analyzer excludes `example/**` (`analysis_options.yaml:4-6`, verified),
  so root CI never checks the code most users copy; the example's custom
  rules block is entirely commented out
  (`example/analysis_options.yaml:18-31`); the package enables only
  `flutter_lints` plus three rules with no `public_member_api_docs`
  enforcement despite a fully public API; `implementation_imports` is
  suppressed four times in scope (all symptomatic of R1). Fix (M):
  include the example in analysis (fix the findings), enable a small
  custom rule set for both.

## 4. Clean architecture

- **R1 (Major). The barrel exports interfaces only; every implementation
  requires `src/` imports.** `flutter_notification_kit.dart:3-9` exports
  `show LocalNotificationService`, `show DeviceCapabilityService`,
  `show NotificationLocalDataSource`; `FlutterLocalNotificationService`,
  `DefaultDeviceCapabilityService`, `NotificationRepositoryImpl`,
  `HiveNotificationLocalDataSource`, and the mock live in `src/` files.
  The example pays for this with 11 `src/` imports across 4 files, each
  behind `// ignore_for_file: implementation_imports` (`main.dart:1,5-10`,
  `demo_app.dart:1,7-8`, `device_health_page.dart:1,8`,
  `notification_demo_page.dart:1,5-6`), and `README.md:239-240`
  institutionalizes the pattern in user docs. The guard test
  `test/core/public_surface_test.dart:16-40` pins the export list, so
  fixing this is a deliberate, test-breaking change. Fix (M): export the
  implementations (or factory constructors) and update the surface test
  in the same change. Senior-visible decision (Item 1 C2).
- **R2 (Major). The rolling scheduler is not exported at all.** The whole
  466-line `notification_rolling_scheduler.dart`, plus
  `NotificationSchedulePolicy` and `toZonedWallClock`, are absent from
  the barrel (`flutter_notification_kit.dart:1-23`), yet the README and
  CHANGELOG present the rolling scheduler as a headline feature
  (`README.md:245,282`; `CHANGELOG.md:18`). A first-class feature is
  reachable only through `src/` imports. Fix (M): export with R1; also
  unhide `NotificationSchedulePolicy.forTesting`
  (`notification_schedule_policy.dart:27-35`).
- **R3 (Minor). A model imports infrastructure.** `notification_link.dart:5`
  imports `core/notification_logger.dart` and takes a logger in
  `tryParse` (`:25`): dependency direction inverted (models -> core),
  unique among models. Fix (S): return the warning, let the caller log.
- **R4 (Minor). `core/` embeds persistence.** `device_capability.dart:5,75-90`
  depends on `hive_ce` and takes a raw `Box<String>?` in its constructor
  (`:82`); `HiveReminderDeliveryStore` lives inside the core scheduler
  file (`notification_rolling_scheduler.dart:131-211`), while the
  analogous Hive notification source correctly lives in `data/`.
  Inconsistent placement forces hosts to thread raw boxes through
  service constructors. Fix (M): move both Hive impls under `data/`
  behind their interfaces.
- **R5 (Minor). Repository impl shape.** It imports its own layer via a
  parent path (`notification_repository_impl.dart:6-7`) and concentrates
  retry/backoff, cache fallback, read-state overlay, trim, and write
  serialization in one 113-line method (`:62-175`); the remote seam
  stays a one-method fetch (`notification_remote_data_source.dart:4-6`),
  so retry policy cannot be tested without full fakes. Fix (M): split
  policy helpers; ranked after the backend seam lands (B1) because the
  mark-read leg rewrites this method anyway.
- **R6 (Major). Presentation layer owns domain rules that can drift.**
  The cubit counts unread (`notifications_cubit.dart:44-46`) and then
  decrements a captured count after the await (`:107`, verified: it
  never recounts `latest`; the guard at `:95-96` checks type only, so a
  reload landing during the await makes the count diverge from the list).
  The cubit also pattern-matches the data-layer exception type to build
  user copy (`:3,114,121`), and the inbox widget re-sorts and owns
  type-to-title product copy (`inbox_page.dart:270-274,317-338`).
  Repository counting (`notification_repository_impl.dart:127-130`) is
  an independent second implementation of the same rule. Fix (M):
  recount from `latest` after the await; map errors to messages in the
  domain layer.
- **R7 (Minor). The example teaches layer-skipping.** The demo page calls
  `repository.getUnreadCount()` and `repository.clear()` directly
  (`notification_demo_page.dart:69,81,227`; the unread-count use case was
  removed, `CHANGELOG.md:28`), and the health page calls services
  directly. As demo shortcuts this is understandable, but there is no
  clean seam left for a host to intercept badge or clear behavior. Fix
  (S/M): restore thin use cases or document the bypass explicitly.
- **R8 (Minor). A demo/test double ships in package `lib/`.**
  `MockNotificationRemoteDataSource` (`mock_notification_remote_data_source.dart:5-6`)
  exposes a public mutable `failOnDemand` field documented as flipped by
  the example demo page (`:23-27`): an example-only concept in the
  shipped API surface. (Checked otherwise clean: no demo catalog,
  fixtures, or seed data exist under `lib/`.) Fix (S): move it to the
  example/test tree or make the toggle immutable via constructor.
- **R9 (Minor). Health-check product scope sits in the core API.** The
  package API carries a full OEM-reliability surface
  (`lib/src/models/device_capability.dart:63-172`, deep-link attempts,
  fallback recording) built for one screen concept, and every consumer
  pays the `device_info_plus` dependency for it (`pubspec.yaml:17`).
  Fix (L): split an optional health module; ranked defer (see ranked
  list), the cost is dependency weight, not incorrectness.
- **R10 (Major, demonstrated on device). The example wires the weaker
  delivery store.** `main.dart:63-66` (verified) constructs
  `NotificationRollingScheduler` with no store, defaulting to
  `InMemoryReminderDeliveryStore` (`notification_rolling_scheduler.dart:292`);
  the persistent Hive store is instantiated nowhere in the example.
  Consequences observed this session: expected/fired records die with
  the process, and after a force-stop the plugin's persisted pending
  list and AlarmManager disagreed (top-up reported "scheduled 0" while
  no alarms were registered), because the scheduler trusts the pending
  audit over actual registrations. The demo therefore contradicts the
  persistence story told in `README.md:281-283`. Fix (M): wire
  `HiveReminderDeliveryStore` in `main.dart` (Item 1 A4) and consider
  reconciling the pending audit against AlarmManager truth.

Checked and clean: no `lib/` file imports from `example/` or from
presentation into data; the import graph otherwise flows
data -> domain/models/core, cubit -> use cases (R3 is the only inversion).

## 5. Maintainability

- **M1 (Major). README version and toolchain facts are stale.**
  `README.md:3` says version 0.2.0 against `pubspec.yaml:3` (0.3.0);
  `:16` says Dart ^3.12 against `pubspec.yaml:8` (^3.14.0); `:21`
  justifies bloc pins by a Dart 3.13.4 toolchain that the pubspec floor
  already exceeds. Fix (S): docs corrections (with A11/C1).
- **M2 (Major). The README documents a deleted API as the way to resolve
  links.** `NotificationLinkResolver` appears with a full snippet
  (`README.md:320-337`, snippet at `:324-332`); it was removed
  (`CHANGELOG.md:28`) and its absence is asserted in
  `test/core/public_surface_test.dart:52-55`. The same section claims
  `knownTypes` gates link opening (`:84`). A new user's first snippet
  will not compile. Fix (S): rewrite the router section against the
  current `NotificationLink` + host-router pattern.
- **M3 (Minor). Limits text understates enforcement.** `README.md:208`
  says the Android limit "is not enforced by the policy" while
  `notification_schedule_policy.dart:17-18,43-47` caps non-iOS pending
  at 500. Hosts may double-enforce or misdiagnose the limit exception.
  Fix (S): one sentence.
- **M4 (Major). Quick-start snippets do not compile as written.**
  `README.md:96,372-388` instantiate `FlutterLocalNotificationService`,
  `NotificationRepositoryImpl`, and `HiveNotificationLocalDataSource`
  under barrel-only imports, but the barrel exports none of them (R1).
  Fix (S): add the `src/` imports the snippets actually need (until R1
  lands), so the copy-paste path works today.
- **M5 (Minor). Changelog hygiene.** The 0.2.0 section carries two
  `### Added` headings with `### Breaking` between them
  (`CHANGELOG.md:16,24,31`, verified by grep), signalling append-only
  editing and making release-diff review harder. Fix (S): merge the
  headings at the next release edit.
- **M6 (Minor). An open product decision lives in a code comment.**
  The poll constants are "proposed defaults pending senior approval"
  (`inbox_pull_trigger.dart:3-7`, echoed `README.md:422-426`). Fix (S):
  record the decision (or its deadline) in a decision log so the
  constants stop looking settled. (Decision itself: Item 1 C3.)
- **M7 (Major). Dependency floor and drift risk.** `pubspec.yaml:8-9`
  requires Dart ^3.14.0 / Flutter >=3.44.0, a very new floor that
  excludes most of the installed base (and contradicts the README, M1).
  The runtime set is caret-ranged across fast-moving majors
  (`pubspec.yaml:14-21`: `flutter_local_notifications ^23.0.4`,
  `hive_ce ^2.24.0` a community fork with single-maintainer risk,
  `timezone ^0.11.2`, `device_info_plus ^13.3.0`,
  `permission_handler ^13.1.1`, bloc family), while `README.md:21` calls
  them pinned: carets permit minor/patch drift on every install, and a
  major bump in any forces a coordinated upgrade (`local_notification_service.dart:5-8`
  imports three of them directly). Fix (M): decide an explicit pinning
  and upgrade-cadence policy (exact pins plus lockfile discipline, or
  documented caret ranges with a tested upgrade procedure) and state
  the floor honestly in the README.
- **M8 (Minor). The example depends on an obscure UI wrapper.**
  `example/pubspec.yaml:21` (verified) brings `material_ui ^1.13.0`,
  imported in place of `package:flutter/material.dart` across the
  example: a reproducibility and supply-chain risk in the code users are
  told to copy, and it masks which APIs are stock Flutter. Fix (M):
  swap to material.dart; ranked skip for now (pure churn, zero behavior
  gain, large diff).
- **M9 (Minor). Example Android build settings invite copying mistakes.**
  `compileSdk = 37` (`build.gradle.kts:11`, bleeding edge tied to
  `androidx.core 1.19.0`) and release builds signed with debug keys
  (`:38-39`, marked TODO in code). Nothing warns a copying host.
  Fix (S): comments/docs warning at both sites; the config itself is
  acceptable for a demo.

Backend-readiness note (positive): the plumbing for a remote
mark-as-read call is complete except the remote leg. The seams, in
order, are the domain contract
(`lib/src/domain/notification_repository.dart:11-12`), the use case
(`lib/src/domain/usecases/mark_as_read.dart:11`, no change needed), the
repository impl insertion point
(`lib/src/data/notification_repository_impl.dart:122-124`, where the
ordering and retry-classification decisions live), the remote seam to
extend (`notification_remote_data_source.dart:4-6`), the HTTP exemplar
(`example/lib/http_notification_remote_data_source.dart:33-51`), the
mock to mirror (`mock_notification_remote_data_source.dart:33-45`), and
the already-wired cubit/UI
(`notifications_cubit.dart:60-110`, `inbox_page.dart:112-121`). The
ordering quirk to decide at that time: the page navigates even when
mark-as-read fails. The cached read-id overlay
(`notification_repository_impl.dart:94-111`) becomes a conflict source
once the backend is authoritative and should be revisited in the same
change (Item 1 B1).

## 6. Ranked fix list

### Do now (no backend input, no senior API decision)

1. Docs truth pass: M1, M2, M3, M4, C1 (documentation half), M5. (S)
2. Example manifest backup exclusion: S5. (S)
3. Delete the dead Hive read in `markAsRead`: P7. (S)
4. Precompute the link signature; stop throwing from equality: P12. (S)
5. `Future.wait` the health snapshot queries: P9. (S)
6. Route cache-parse errors through the redactor; log the silent
   swallows (only the logging half of C14). (S)
7. Wire the Hive delivery store and `recordFired` calls in the example:
   R10 / Item 1 A3-A4. (M)
8. Unify health permission copy with the shared constants: Item 1 A7.
   (S, with its pinned tests updated in the same change)
9. Accept `created_at` in the parser; validate repository retention
   inputs: Item 1 A8-A9. (S each)
10. Extract the shared example permission controller and snackbar
    helper: C8, C9. (M)
11. Include the example in root analysis: C15. (M)
12. Lock-screen visibility field on channel config: S2. (M)
13. Allowlist-first routing plus stricter `tryParse` validation: S3.
    (M; ship with its tests)

### Do with backend

1. Remote mark-as-read leg, read-state ownership, overlay revisit:
   Item 1 B1 (seams mapped in section 5 note).
2. Auth hook, TLS/cleartext policy, release INTERNET wiring: S9 / B4.
3. Server `unread_count` badge switch: B2 (and C1 if numeric Android
   badging is approved alongside).
4. Pagination contract and parser chunking: B3 / P13.
5. Encrypted-box key management tied to the auth design: S1.
6. Error taxonomy finalization (429, Retry-After): B6 / C14 (taxonomy
   half).

### Skip / defer

1. Split the health API out of core (R9): large, low gain.
2. Swap `material_ui` for material.dart (M8): pure churn.
3. Delete the HTTP exemplar (C7): keep it labeled; it is the only
   integration-shaped code hosts have until B8.
4. Hide `stableNotificationId` / `cacheKey`, remove dead getters (C2,
   C3, C5, C6): breaking or churn for near-zero gain; batch with the
   next deliberate API-surface change (R1/R2) if ever.
5. Memoize the parsed cache (P6) and split the repository impl (R5)
   until profiling or the backend leg (B1) forces the issue.
6. Move the mock out of `lib/` (R8): test churn outweighs the purity
   gain at this size.

## 7. Summary

Blocker 0, Major 20, Minor 37. The kit's core paths (pull/cache,
permission branching, exact scheduling, rolling fallback) are
behaviorally sound and well tested, including on device. The polish
debt concentrates in three places: host-copy patterns in the example
and README that would propagate weaknesses (S1-S3, S9, M2, M4, R10),
duplicated logic that has already started to drift (C8, C11, C13, R6),
and a public surface that hides its own headline features behind
`src/` imports (R1, R2). The ranked list above orders the fixes so the
do-now set lands without backend or senior-surface decisions.
