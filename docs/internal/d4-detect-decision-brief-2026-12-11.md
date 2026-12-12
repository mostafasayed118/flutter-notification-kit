# D4-DETECT decision brief - the permanently-denied detection gap

Date: 2026-12-11. Status: **open, blocked on decision owner.**
Scope: decision document for the senior/kit owner. This brief contains
no implementation patches and no code diffs; it analyzes the options
and ends with the exact question to forward. No code was changed for
this investigation, and no device behavior is claimed below beyond
what the cited sources state.

Defect background: D4 was the inconsistent permanently-denied banner
copy between the home card and the inbox. The copy was unified in
commit `1ac85492` (shared constants in two example files,
`example/lib/permission_copy.dart`). D4-DETECT is the remaining gap:
unifying the copy cannot make the Android *status* path detect a
permanent denial. The full D4/D4-DETECT record is in
`docs/internal/oem-notification-coverage-report-2026-12-10.md`
(D1/D4/D5 section, follow-up defect D4-DETECT entry).

## 1. The gap - established from locked source and upstream docs; not device-verified

> Limitation (stated plainly): the gap below is established from
> locked plugin source and upstream documentation only. It is **not
> device-verified** in this brief, and no device behavior is claimed
> beyond what the cited sources state.

Locked versions (verified in `pubspec.lock`): `permission_handler`
13.1.1 (direct main), `permission_handler_android` 14.2.1
(transitive), `permission_handler_platform_interface` 4.5.0.

The load-bearing source is the plugin's own documentation of its
status check, `PermissionManager.checkPermissionStatus` in
`permission_handler_android` 14.2.1
(`android/src/main/java/com/baseflow/permissionhandler/PermissionManager.java`,
lines 310–330). Verbatim key lines:

> "On Android a status check can never resolve to 'permanently denied':
> the OS reports a permanently denied runtime permission exactly like
> one that was never requested, or one that the user reset to 'Ask
> every time' in the app settings (Android 11+). A denied runtime
> permission is therefore always reported as 'denied'. Only
> `requestPermissions(...)` can resolve to 'permanently denied', see
> `PermissionUtils.toPermissionStatus(...)`."

For `POST_NOTIFICATIONS` specifically, the same file's
`checkNotificationPermissionStatus()` (lines 700–718) does: below
Android 13, `areNotificationsEnabled()` → granted/denied; on Android
13+, `checkSelfPermission(POST_NOTIFICATIONS)` → granted (and clears
the plugin's denied-before flag, line 713), otherwise **denied** -
with the inline comment at line 716: "See checkPermissionStatus: a
status check cannot detect 'permanently denied'."

The Dart-side contract says the same thing.
`permission_handler_platform_interface` 4.5.0,
`lib/src/permission_status.dart`, `permanentlyDenied` doc comment
(lines 29–35): "Only returned as the result of a request, never by a
status check. Android offers no API to tell a permanently denied
permission apart from one that was never requested or that the user
reset to 'Ask every time' in the app settings, so `status` reports
`denied` for all of them."

Why the request path *can* resolve it: `PermissionUtils.toPermissionStatus`
(`PermissionUtils.java`, lines 766–807) resolves a denied request
result from three signals captured around the request - the
`shouldShowRequestPermissionRationale` value before and after the
request, plus a denied-before flag the plugin itself persists in
SharedPreferences (`wasPermissionDeniedBefore`/`setPermissionDenied`/
`clearPermissionDenied`, lines 885–963; cleared whenever the
permission is observed granted). A status check has none of these
signals, which is exactly why it cannot.

Upstream history confirms this is deliberate, not an oversight:
`permission_handler_android` CHANGELOG 14.1.0 (lines 20–23) is a
documented **behavior change** - "`Permission.status` no longer
resolves to `permanentlyDenied` … Only the result of
`Permission.request()` can be `permanentlyDenied`" - fixing the false
positive after an "Ask every time" reset (upstream issue #1206).
The upstream fix guide the locked `permission_handler` 13.1.1
changelog points to (`ANDROID_PERMANENTLY_DENIED_FIX_GUIDE.md`,
fetched and read this session) states the same behavior table and
gives app rules; two of its rules decide this brief:

- Rule 4: "**Never persist a `permanentlyDenied` verdict.** Not to
  disk, and not as a long-lived flag …"
- Rule 5: "**Do not use `shouldShowRequestRationale` to detect
  permanent denial.** It is `false` for 'never asked', 'Ask every
  time' and 'permanently denied' alike."

Android platform documentation read this session
(`developer.android.com/training/permissions/requesting` and the
`ActivityCompat` reference) confirms the rationale API exists and
what it is for; the precise per-scenario `false`/`true` table is
documented in the plugin source above (`PermissionUtils.java` lines
713–731: scenarios 1, 4, 5, 7 and 8 all produce `false` - "no public
API exposes the difference between them"). No device check was run
for this brief; device behavior claims are limited to what these
sources state.

## 2. The two paths in this codebase

Kit service (`lib/src/core/local_notification_service.dart`):

| Path | Kit API | Plugin call | Lines |
|---|---|---|---|
| Status (read-only check) | `permissionStatus()` | `Permission.notification.status` | 300–303 |
| Request (may show dialog) | `requestPermission()` | `Permission.notification.request()` | 305–308 |

Both results pass through `_mapPermissionStatus` (lines 513–522):
`granted`/`limited`/`provisional` → `NotificationPermissionStatus.granted`;
`denied` → `denied`; `permanentlyDenied`/`restricted` →
`permanentlyDenied`. (Kit enum:
`lib/src/models/notification_permission_status.dart` line 10.)
Plugin enum values (`permission_status.dart` lines 4–49): `denied`,
`granted`, `restricted`, `limited`, `permanentlyDenied`, `provisional`.
On Android the status path can only ever produce `granted` or
`denied` for notifications (Section 1); `permanentlyDenied` is
reachable only from `request()`.

Example consumers:

- **Home card (request path):**
  `example/lib/pages/notification_demo_page.dart` - `_requestPermission()`
  (lines 111–118) calls `service.requestPermission()` (explicit user
  action, button at line 401); the headline selects
  `kDeniedPermissionCopy` vs `kPermanentlyDeniedPermissionCopy` by
  state (lines 364–366). Its `_refreshPermission()` (lines 99–105)
  uses the status path, so even the home card falls back to plain
  `denied` on a passive refresh - the accurate blocked copy appears
  after a request.
- **Inbox banner (status path):**
  `example/lib/pages/inbox_page.dart` - `_refreshPermissionStatus()`
  (lines 48–58) calls only `service.permissionStatus()`; the banner
  renders when status ≠ granted (lines 104–106) and selects the same
  shared copy constants (lines 180–181). The inbox never calls
  `request()`, by design: it is a passive surface.

Net effect on a real Android device: a permanently denied user sees
the blocked copy on the home card (right after requesting) and the
plain denied copy in the inbox (always). Copy is unified; detection
is not.

## 3. Options evaluated

Sizes below are estimates for the decision, not measurements.

### (a) Persist the request-path verdict; status path reads it

How it works: when `requestPermission()` resolves
`permanentlyDenied`, the kit records that verdict (one boolean) in
its existing Hive layer - the same optional-box pattern D5 already
uses for the exact-alarm fallback record
(`lib/src/core/device_capability.dart` `capabilityBox`; example opens
the box and passes it in `example/lib/main.dart`). The status path
consults the record **only when the live status is `denied`** (it
never overrides a live `granted`), and clears the record whenever the
live status is granted - mirroring the plugin's own
cleared-on-grant handling (`PermissionManager.java` line 713).
Staleness: if the user re-enables notifications in Settings, live
status becomes `granted` and the record clears - correct. If the
user resets the permission to "Ask every time" in Settings, live
status stays `denied`, the stale record still claims
`permanentlyDenied`, and the banner would wrongly say "blocked"
until the next `request()` overwrites it. That stale window is
precisely why upstream Rule 4 says never persist the verdict -
although that rule targets gating future requests; a display-only
use cannot trap a user in Settings, it can only show the wrong copy
during the window. Even display-only, it still cannot distinguish
never-asked from permanently-denied for any user who never triggered
a request - it only changes what is shown for users whose last
request resolved `permanentlyDenied`; the fallback therefore does
not close the gap either.

- Code change: small - record/consult/clear logic in
  `local_notification_service.dart` plus an optional box parameter
  mirroring D5 (~tens of lines), example wiring reuses the existing
  box. Shared kit code ⇒ both suites run.
- Tests: unit tests for record-on-request, consulted-on-denied,
  cleared-on-grant, stale-window behavior; example widget tests
  unchanged in shape (fakes bypass the record).
- Device verification needed: deny twice on an Android 13+ device
  (inbox shows blocked copy), re-enable in Settings (granted, record
  cleared), reset to "Ask every time" (documented stale window).
  The upstream guide §6 dumpsys-flag procedure is the template.
- Better when: the owner prioritizes copy consistency on the passive
  surface and accepts the stale window and the deviation from
  upstream guidance.

### (b) Infer from `shouldShowRequestPermissionRationale`

The API exists end-to-end (Dart platform interface line 86, method
channel lines 98–106, Android impl `PermissionManager.java` lines
669–698 via `ActivityCompat`), and it applies to
`POST_NOTIFICATIONS`. But its values are: never asked → `false`;
denied once → `true`; permanently denied → `false`
(`PermissionUtils.java` scenario table lines 713–731; guide Rule 5).
`false` therefore cannot distinguish "never asked" from
"permanently denied" - the exact distinction the status path would
need. **Not viable standalone.** Combining it with a self-kept
asked-before flag degenerates into option (a) with an extra moving
part and no benefit.

### (c) Change the kit's permission-status semantics

Examples: `permissionStatus()` internally calls `request()` (turns a
read into a possible dialog - unacceptable side effect for a status
check), or the kit enum/inbox logic reinterprets `denied`
(e.g. treated as permanently denied after any recorded denial -
which is option (a) wearing a breaking-change costume). Any variant
changes the public meaning of `permissionStatus()` for every
consumer, contradicts the documented plugin contract, and would
mislabel never-asked users or iOS states. **Rejected:** maximum
blast radius for a display problem; (a) achieves the display goal
without redefining the API.

### (d) Upgrade `permission_handler` / different API

Checked against pub.dev on 2026-12-11 (this session, via the pub.dev
API): the latest published `permission_handler_android` is **14.2.1**
and the latest `permission_handler` is **13.1.1** - exactly the locked
versions.
There is no newer version to upgrade to, and 14.1.0 deliberately
removed status-side `permanentlyDenied` (changelog above). No
alternative plugin API in the locked stack resolves it either: the
only resolver is the request result itself (`toPermissionStatus`).
**No upgrade path exists today**; revisit if upstream ever revisits
14.1.0.

### (e) Accept the limitation and document it

Zero code change. The inbox shows the plain denied copy while the
home card (after an explicit request) shows the blocked copy, and
the inbox cannot know which is right - stated plainly in the OEM
report's D4-DETECT entry. User-visible consequence: a permanently
denied user opening the inbox reads "Notifications are off.
Reminders will not arrive until they are turned on." (plain denied
copy) instead of the blocked copy that explains the app cannot ask
again; the guidance is less precise but never wrong about what to
do next (both copies point at turning notifications on), and it
never falsely claims "blocked" for a user who can still be asked.

Variant folded into (e): a documentation-plus-neutral-wording
variant - the inbox banner saying e.g. "Notifications may be off or
restricted - check Settings" without claiming an exact status -
needs no detection and changes only copy, so it is treated as part
of (e) rather than a separate option.

### (f) Request-driven refresh (upstream guide's pattern, applied to the inbox)

The guide's standard pattern is: check `status` only to skip when
granted, otherwise call `request()` at the moment the feature needs
the permission, and branch on that result. The home card already
works this way. Applying it to the inbox banner's refresh would mean
opening the inbox can pop the system permission dialog for
never-asked or denied-once users - the dialog firing from a passive
surface the user opened just to read pulled notifications. For a
permanently denied user the request resolves immediately with no
dialog (guide §1), so detection would be exact - at the cost of
surprise dialogs for everyone else. **Rejected for the inbox;
already the correct pattern for explicit actions** (and the pattern
any future feature-gated ask should follow).

## 4. Recommendation

**Adopt (e): accept the limitation, keep the two paths as they are,
and keep the honest documentation.** Rationale, grounded in the
options above:

- (b) and (d) are impossible, not merely inconvenient: the rationale
  API cannot express the distinction (verified scenario table), and
  no newer plugin version exists (verified on pub.dev today).
- (c) breaks the kit's public contract to solve a copy-precision
  problem - disproportionate.
- (f) is the vendor's pattern for feature asks but is wrong for a
  passive banner: it trades a copy imprecision for surprise system
  dialogs.
- (a) is the only option that makes the inbox copy exact, and it is
  genuinely viable **display-only** - but it directly contradicts
  upstream Rule 4 ("never persist a `permanentlyDenied` verdict"),
  and its stale window inverts the harm: after an "Ask every time"
  reset the banner would claim "blocked" precisely when the OS is
  ready to ask again. Accepting (e) keeps every surface honest:
  passive surfaces say "denied" (true, if underspecified), and the
  exact blocked verdict appears where the user acted (home card
  request) - which is the upstream guide's model.

Tradeoffs accepted with (e): the D4 symptom (plain denied copy in
the inbox for a permanently denied user) remains visible; D4 stays
"copy unified, detection gap open" and D4 device verification stays
blocked on D4-DETECT. System impact: none - no code, no storage, no
behavior change; the decision closes the *decision* (accept and
document), not the detection gap. If the owner nevertheless
prioritizes inbox copy exactness over upstream guidance, option (a)
display-only is the named fallback: it is the only other viable
option, its stale window is bounded and documented above, and it
must never be used to gate `request()` calls.

## 5. Exact question for the decision owner (forward as-is)

```text
يا بشمهندس، عندنا قرار صغير بخصوص إذن الإشعارات على أندرويد: النظام مقفرش يقولنا هل المستخدم رفض الإشعارات نهائيًا أم لسه ما طلبناش منه أصلًا، الفرق بيبان بس لحظة ما نطلب الإذن فعليًا. نتيجة ده إن صفحة الإنبوكس بتقول «الإشعارات مقفولة» العادية حتى لو المستخدم رفض نهائي، بينما الصفحة الرئيسية بتقول «محظورة نهائيًا» صح بعد ما نطلب. توصية الأداة نفسها إننا منخزّنش نتيجة الرفض النهائي ومنطلبش الإذن من صفحة سلبية زي الإنبوكس عشان ميتفاجئش بحوار النظام. فهل نمشي على التوصية ونسيب الإنبوكس يقول «مقفولة» ونوثّق ده كسلوك مقصود، ولا تحب نعمل استثناء ونفتكر نتيجة آخر طلب عشان الإنبوكس يقول «محظورة نهائيًا» بالظبط مع قبول إنها ممكن تبقى قديمة شوية لو المستخدم غيّر الإعداد من «اسأل كل مرة»؟
```

## Sources (all read this session unless noted)

- `pubspec.lock` lines 451–466 - locked `permission_handler` 13.1.1,
  `permission_handler_android` 14.2.1 (platform interface 4.5.0 at
  lines 483–490).
- `permission_handler_android` 14.2.1, `PermissionManager.java`:
  status-check doc lines 310–330; `determinePermissionStatus`
  notification routing lines 505–507;
  `checkNotificationPermissionStatus` lines 700–718; rationale impl
  lines 669–698.
- `permission_handler_android` 14.2.1, `PermissionUtils.java`:
  scenario table lines 700–750; `toPermissionStatus` lines 766–807;
  SharedPreferences denied-before helpers lines 885–963.
- `permission_handler_android` 14.2.1 `CHANGELOG.md`: 14.1.0
  behavior-change entry lines 18–23 (top of file = 14.2.1).
- `permission_handler_platform_interface` 4.5.0,
  `lib/src/permission_status.dart` lines 4–49 (enum + docs);
  rationale API lines 86–88 and method channel lines 98–106.
- Upstream guide `ANDROID_PERMANENTLY_DENIED_FIX_GUIDE.md`
  (Baseflow/flutter-permission-handler `main`, fetched this session,
  217 lines): §1–§2 behavior, §4 rules 1–6, §6 device verification
  procedure, §8 background.
- pub.dev API queried 2026-12-11 (this session): latest
  `permission_handler_android` = 14.2.1, latest `permission_handler`
  = 13.1.1.
- Android developer docs fetched this session:
  `developer.android.com/training/permissions/requesting` (rationale
  flow), `developer.android.com/develop/ui/views/notifications/notification-permission`,
  and the `ActivityCompat` API reference (rationale method). The
  precise per-scenario values are taken from the plugin's documented
  table above, which records `ActivityCompat` behavior per scenario.
- This repo: `lib/src/core/local_notification_service.dart` lines
  300–308, 513–522; `lib/src/models/notification_permission_status.dart`
  line 10; `example/lib/pages/notification_demo_page.dart` lines
  99–126, 364–366, 401; `example/lib/pages/inbox_page.dart` lines
  48–58, 104–106, 162–181; `example/lib/permission_copy.dart`
  (shared copy constants, commit `1ac8549`); OEM coverage report
  D4-DETECT entry.
