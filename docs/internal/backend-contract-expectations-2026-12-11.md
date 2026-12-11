# Backend contract expectations and provisional decisions — 2026-12-11

Status: **provisional record, pending Backend input.** No Backend API
contract exists yet; this document states the exact shape the kit expects
so integration is plugging in an implementation when the API parts
arrive. Evidence is from branch
`feat/notification-kit-oem-coverage-2026-12-10` at `85107ac…` read this
session, plus the retention-configurability change in this commit.
Push notifications are cancelled by team decision: notifications are
in-app, pulled into an inbox, with local shade notifications, sound,
vibration, and badge.

## 1. Contract the kit expects

The kit's remote seam today is a single fetch
(`NotificationRemoteDataSource.fetchNotifications()`,
`lib/src/data/datasources/notification_remote_data_source.dart:6`).
Expected endpoint behavior, when the Backend API exists:

| Item | Required / optional | Expectation |
| --- | --- | --- |
| List endpoint (pull) | required | Returns the signed-in account's notifications as one list the kit can cache whole. Account scoping comes from the app's auth; the kit has no auth concept. |
| `id` per notification | **required** | Stable and unique **forever**: the same notification always carries the same id on every pull, and no two notifications ever share one. Owner: Backend (see open question Q2). The kit derives the local shade/plugin id from this string (`stableNotificationId`, FNV-1a 31-bit), so id instability breaks cancellation of already-shown/scheduled items. |
| `type` | required | One of the canonical notification types. The demo catalog knows 13 (10 pharmacist, 3 patient); Backend to confirm the canonical set and spelling (Q3). Unknown types must not crash the kit, but routing/rendering needs the agreed set. |
| `title`, `body` | required fields | Strings (may be empty only if Backend guarantees the kit's empty-title handling is acceptable). |
| `route` / deep link | optional | If Backend sends a route, the app opens it after the tap; otherwise the app resolves the route from `type` (+ `relatedId`). The kit carries `NotificationLink` (route + arguments) from the tap payload. |
| `relatedId` | optional | The related entity id (e.g. order id) the tap navigates to. Convention (which types carry it, what it holds) is Q6. |
| `created_at` | required | ISO-8601 timestamp. The kit sorts newest-first and applies 30-day cache retention to it, so offset/timezone must be unambiguous (UTC expected). |
| Read state | **open question Q1** | Today read state is local-only: the repository overlays cached read markings onto fresh remote items, and `markAsRead` writes only the local cache (the remote seam has no mark-as-read call). Whether the server owns read state decides what clear-on-logout can lose (see §5). |
| `unread_count` | optional until delivered | When the Backend delivers it, the badge source switches from the local count to this server count (§4). Until then the kit computes the count locally from the pulled list. |
| Mark-as-read | required for parity | An endpoint (or batch variant) that marks one notification read for the account. Must be **idempotent**: marking an already-read (or already-deleted) id succeeds silently. Expected to return the updated `unread_count` if that field exists. |
| Pagination / limit | open question Q4 | The kit currently expects the full list in one response and returns it untrimmed (P5 decision pending senior). If Backend paginates, the contract must say page size, ordering (must be newest-first or carry `created_at` for kit-side sort), and how the kit knows it has everything. |
| Idempotency | required | Pull (GET) is naturally safe. Mark-as-read must be idempotent per above. Re-delivery of the same notification under the same `id` on later pulls is the normal case and must be safe (the kit replaces its cache per pull). |
| Deletion | required clarity | A notification deleted server-side should simply be absent from the next pull; the kit's whole-list cache replacement then drops it locally too. Tombstones are not expected (Q7). |
| Error shape | required | Non-2xx responses need at least an HTTP status (and a JSON `code`/`message` if available). The kit maps failures to `NotificationFetchException` with the status code: timeouts, network errors, 5xx and status-less fetch failures are treated as transient and retried (3 attempts, jittered); `FormatException` and 4xx are treated as permanent and not retried (`_isTransient`, `notification_repository_impl.dart`). Error taxonomy beyond status is Q5. |

## 2. Open questions for the Backend

- **Q1 (read state ownership):** Is read state server-side per account?
  If yes, clear-on-logout can never lose read markings (next pull
  re-delivers them). If no, clearing the local cache also clears read
  markings, and the senior's clear-on-logout position trades that away.
- **Q2 (P6 id contract):** Who owns the stable unique notification id,
  what format/length is guaranteed, and what happens on collision?
  The kit hashes the id to a 31-bit local id; two different backend ids
  mapping to the same local id overwrite each other in the shade. The
  load-bearing guarantee needed is Backend-side: uniqueness + stability
  of the string id (see P6 brief,
  `docs/internal/p4-p5-p6-decision-briefs-2026-12-11.md` on the OEM
  branch at `85107ac…`).
- **Q3 (types and routes):** The canonical type set (is the demo's 13
  the real set?), the route each type deep-links to, and where route
  knowledge lives (Backend-sent `route` vs app-side mapping by type).
- **Q4 (pagination):** Full list per pull, or paginated? If paginated:
  page size, ordering guarantee, and the "you have everything" signal
  the kit can rely on (interacts with the pending P5 display-cap
  decision).
- **Q5 (errors):** Error body shape and code taxonomy; which 4xx are
  retryable; rate-limit (429) semantics and any `Retry-After` the
  provisional sync (§3) should honor.
- **Q6 (`relatedId` / payload conventions):** Which types carry a
  related id, and does the Backend send structured payload fields the
  app needs (ids for arguments) beyond `relatedId`?
- **Q7 (deletion):** Absence-on-next-pull is enough for the kit; confirm
  there is no need for explicit tombstones or a changes-since feed.

## 3. Provisional sync decision (as implemented today)

The kit itself has **no sync trigger**: pulling happens when application
code calls the existing load path (`NotificationsCubit.load()` ->
`GetNotifications`). The example app wires the triggers this record
proposes as the provisional default; the pharmacy apps should wire the
same until Backend input (rate limits, Q5) replaces the numbers.

Actual triggers and values in code (example app, this branch):

- **App open:** on init with triggers enabled, an immediate pull runs
  (`example/lib/demo_app.dart:78-82`, `handleForeground()` at `:81`).
- **Foreground resume:** `didChangeAppLifecycleState` → resumed calls
  `handleForeground()` again (`example/lib/demo_app.dart:100-111`,
  resumed case `:102-103`).
- **Periodic foreground sync:** after each pull the trigger schedules
  the next one with `Timer(currentInterval, …)`
  (`example/lib/inbox_pull_trigger.dart:111-115`). Poll interval:
  **60 seconds** (`kInboxPollInterval`, `:8`). After **3 consecutive
  failures** (`kInboxBackoffFailureThreshold`, `:14`) the interval
  backs off to **5 minutes** (`kInboxBackoffInterval`, `:11`), never
  beyond the **5-minute** ceiling (`kInboxMaxPollInterval`, `:17`;
  cap logic `:68-73`). Any success resets the failure count and the
  60-second interval (`:110`). The constants are documented in code as
  proposed defaults pending senior approval of the exact interval
  (`:3-7`, J-P1-20), and the demo app constructs the trigger with these
  defaults (`example/lib/demo_app.dart:79`).
- **Background:** `handleBackground()` cancels the timer entirely —
  no background polling (`example/lib/inbox_pull_trigger.dart:87-92`;
  paused/hidden/detached wired at `example/lib/demo_app.dart:104-107`).
- **What counts as success:** the pull is `cubit.load()`; success means
  a fresh (non-stale) loaded state or a genuinely empty result.
  Cache-served (stale) and error states count as failures for backoff
  (`example/lib/demo_app.dart:86-97`).
- **Fetch-level retry (inside one pull):** the repository already
  retries transient remote failures — at most 3 attempts, each bounded
  by a 10-second timeout, with full-jitter backoff from a 500 ms base
  (`NotificationRepositoryImpl` constructor dartdoc,
  `lib/src/data/notification_repository_impl.dart:21-23`); a non-empty
  cache short-circuits to stale data on the first failure (pending P4
  decision — recorded in the P4 brief, not changed here).

Recorded as the **provisional default pending Backend input**: if the
Backend imposes rate limits or a maximum poll frequency (Q5), these
numbers are the ones that change — in the example-side constants, not
in kit logic.

## 4. Retention record

At `85107ac…` retention was **hardcoded** in the repository:
`static const int _maxCachedItems = 100` and
`static const Duration _maxCacheAge = Duration(days: 30)`
(`notification_repository_impl.dart:41-42` at the pre-change HEAD),
applied only to the cache write (`_trimForCache`, used at the write;
30-day cutoff and 100-item cap). The returned fresh list was never
trimmed (P5, unchanged here).

This commit makes retention configurable **through the existing kit
config**, keeping the defaults:

- `NotificationKitConfig` gains `cacheMaxAge` (default 30 days) and
  `cacheMaxItems` (default 100), included in equality props and
  validated (`cacheMaxItems >= 1`, non-negative age) in
  `lib/src/models/notification_kit_config.dart`.
- `NotificationRepositoryImpl` gains matching constructor parameters
  (`maxCacheAge`, `maxCachedItems`) with the same 30-day / 100-item
  defaults; `_trimForCache` reads the instance values.
- The example `main` passes `DemoNotificationCatalog.config` values
  into the repository (`example/lib/main.dart:35-40`).

Default behavior is unchanged: existing trim tests (30-day boundary,
100 most recent — both constructed with defaults) still pin it, plus a
new defaults test (101 fresh + 31-day-old → 100 kept, stale dropped)
and a configured-limits test (1-day / 2-item → only the 2 newest kept).

## 5. Badge record

Today the badge source is the **local unread count**: the cubit derives
`unreadCount` from the loaded list
(`lib/src/presentation/cubit/notifications_cubit.dart:44`), and
`getUnreadCount()` counts unread items in the cache
(`lib/src/data/notification_repository_impl.dart:120`). They are
consistent with the inbox by construction (same list). The example
passes that count as `badgeNumber` to `show` (updates the iOS app-icon
badge; `local_notification_service.dart:49` documents the parameter),
and states plainly that Android launcher badges depend on the device
launcher and are best-effort, with only the iOS badge number sent
(`example/lib/pages/notification_demo_page.dart:348-349`).

Consequences, recorded as agreed behavior:

- The badge updates **only on pull/load**, so it can understate the
  true unread count while the app is closed or the pull is stale.
- Android: best-effort, launcher-dependent (some launchers ignore or
  freeze the number). iOS: native via the badge number.
- **Switch condition:** when the Backend delivers `unread_count`
  (§1), the badge source switches from the local count to the server
  count, since the server count stays correct while the app is closed.

Relation to logout clear (implemented on the stacked
`fix/logout-clear-2026-12-11` branch, not this branch): clearing the
cache on logout zeroes the local badge source with the account's data,
which is the desired behavior under the local-count regime. Under a
future server-count regime the badge reset on logout must instead come
from the server's per-account count after re-login — see Q1.

## Sources (read this session)

- `example/lib/demo_app.dart` — trigger wiring `:51-54`, `:78-97`,
  `:99-111`; repository construction context `:35-38`.
- `example/lib/inbox_pull_trigger.dart` — interval constants `:8-17`,
  defaults `:40-43`, cap `:68-73`, scheduling `:100-116`.
- `lib/src/data/notification_repository_impl.dart` — retry dartdoc
  `:21-23`; pre-change retention consts `:41-42` and trim uses
  recorded in §4.
- `lib/src/models/notification_kit_config.dart` — config fields as of
  this commit (§4).
- `lib/src/data/datasources/notification_remote_data_source.dart:6` —
  the single fetch seam.
- `lib/src/data/notification_repository_impl.dart:120` and
  `lib/src/presentation/cubit/notifications_cubit.dart:44` — local
  unread-count sources (§5).
- `example/lib/pages/notification_demo_page.dart:348-349` — Android
  launcher badge caveat as worded in the example.
- `docs/internal/p4-p5-p6-decision-briefs-2026-12-11.md` (this branch,
  `85107ac…`) — P4/P5/P6 decisions still pending; nothing there is
  changed by this record.

