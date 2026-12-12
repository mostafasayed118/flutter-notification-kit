# P4 / P5 / P6 decision briefs - stale-first ordering, unbounded return, notification-id collisions

Date: 2026-12-11. Status: **open, blocked on decisions** (senior for P4/P5; senior + Backend for P6).
Scope: decision document modeled on `docs/internal/d4-detect-decision-brief-2026-12-11.md`. Report-only: no code or test change, no fix applied. **None of P4, P5, or P6 has a local fix.** (Commit `f30e1b0` on `fix/notification-kit-r2p3-2026-12-09` fixes only the previous audit's R2-P3 show/cancel `PlatformException` translation; it does not touch P4/P5/P6 and is unmerged.)

Evidence base (all on branch `feat/notification-kit-oem-coverage-2026-12-10` at `051c8f7…`, read this session): repository implementation, model, service call sites, and the pinning tests cited per brief. Round-2 rerun classification source: `docs/internal/notification-kit-full-recheck-report-2026-12-11-round2-rerun.md` on `audit/notification-kit-full-recheck-2026-12-11-round2-rerun` (`a67acc8…`): P4/P5/P6 NOT FIXED on master, no decision recorded.

---

## Brief P4 - stale-cache-first ordering in `getNotifications`

### Problem (file:line evidence)

`lib/src/data/notification_repository_impl.dart`, `getNotifications()` (`:55-85`): on the **first** remote failure, if the cache read returns anything, the method returns it immediately as stale (`:64-72`):

```dart
final cached = await _readCacheOrEmpty();
if (cached.isNotEmpty) {
  ...
  return NotificationFetchResult(notifications: cached, isStale: true);
}
```

The retry machinery below it - transient classification (`:73`), max 3 attempts (`_maxAttempts`, `:40`), 10s per-attempt timeout (`:28`, applied `:60-62`), full-jitter backoff (`:80-82`) - is **unreachable whenever the cache is non-empty**. It runs only when the cache is empty or unreadable.

The behavior is intentional in code and **test-pinned**: `test/data/notification_repository_impl_test.dart:203` `returns cached data immediately without retrying` asserts `delayCalls == 0`, exactly 1 remote call, `isStale == true`. The contrast case at `:225` (`still retries when the cache read itself fails`, 3 attempts) proves the retry path works when the cache yields nothing.

User-visible consequence: a transient failure (one dropped packet, one 500) with a warm cache serves the stale list for that whole load - newer notifications wait until the next load/refresh - even though the repository already knows how to retry.

### Options evaluated

Sizes below are estimates for the decision, not measurements.

**(a) Accept stale-first and document it.** Keep `:64-72` as the designed behavior; document in dartdoc/README that a non-empty cache short-circuits retries and freshness returns on the next load. Zero code change; pinned test stays.

**(b) Retry-then-cache.** Always run the existing attempt loop (transient failures only, jittered); fall back to cache only after attempts are exhausted (or immediately on permanent failure). The machinery exists and is tested (`:225`); the change is reordering the fallback after the loop and updating the `:203` pin.

**(c) Bounded retry when a cache exists.** One additional attempt when cache is non-empty (full loop only when empty). Middle latency/freshness; adds a second policy constant to maintain.

### System impact per option

- (a) Failure path latency: instant (one failed call). Remote load on outage: 1× per load. Freshness: stale until next load. Tests: unchanged.
- (b) Failure path latency: bounded by existing policy - worst case 3 full 10s timeouts + ≤1.5s jitter if every attempt times out; fast-failing errors (the common transient case) cost far less. Success path unchanged (first-try success never retries). Remote load on outage: up to 3× per load, jitter-spread. Tests: `:203` pin must be rewritten; `:225` shape retained.
- (c) Latency/load between (a) and (b); freshness improved for single-blip failures (the most common transient case) but not for two-in-a-row. New policy surface (attempt count when cached) needs its own tests.

### Recommendation

**Adopt (b) retry-then-cache** when the senior next touches this code. Grounds: the retry subsystem (attempts, timeout, jitter, transient classification) already exists and is already exercised for the empty-cache case (`:225`), so (b) is a reordering, not new machinery; stale-first renders that subsystem dead code in the common (warm-cache) case, which is incoherent as a design. The cost of (b) is paid **only on failure paths** and is already bounded by the existing 10s timeout/jitter policy; the success path is untouched. The `isStale` flag remains honest for exhausted retries. If the senior instead values instant offline answers over within-load freshness, (a) is a legitimate explicit choice - the defect today is that the choice is implicit in a test pin, not recorded as a decision.

### Exact question for the decision owner (senior) - forward as-is

```text
يا بشمهندس، عندنا قرار بخصوص ترتيب جلب الإشعارات في P4: لو حصلت مشكلة لحظية في الاتصال بالسيرفر والنسخة المحلية عندنا فيها إشعارات قديمة، الكود بيرجع النسخة القديمة فورًا من غير ما يحاول تاني، رغم إن عندنا أصلًا نظام محاولات متكررة بثلاث مرات مع انتظار عشوائي بين المحاولات بيشتغل بس لو مفيش نسخة محلية. النتيجة إن تنبيه جديد ممكن يتأخر لحد ما المستخدم يحدث الصفحة بنفسه. فهل نكمّل على كده ونوثّقه إنه سلوك مقصود عشان الرد ييجي فورًا من غير انتظار، ولا نجرّب المحاولات الثلاثة الأول وبعدين نرجع للنسخة المحلية لو كل المحاولات فشلت، مع العلم إن ده ممكن يأخّر ظهور النسخة القديمة في حالة الانقطاع التام؟
```

---

## Brief P5 - unbounded fresh return vs trimmed cache

### Problem (file:line evidence)

Fresh path, `lib/src/data/notification_repository_impl.dart`: the cache write is trimmed (`:107`, `_serializeWrite(() => _local.writeAll(_trimForCache(merged)))`), then the **full untrimmed** merged list is returned (`:112`, `return NotificationFetchResult(notifications: merged);`).

The trim itself (`_trimForCache`, `:154-168`, dartdoc `:147-153`): newest first, at most 100 items (`_maxCachedItems`, `:41`), nothing older than 30 days (`_maxCacheAge`, `:42`). The dartdoc states the asymmetry is intentional today: "The returned `NotificationFetchResult` intentionally keeps the full merged remote list; a display cap is a separate product decision for the senior." (`:150-153`).

Test coverage pins the cache side only: `test/data/notification_repository_impl_test.dart:258` `trims notifications older than 30 days from the cache write`.

Consequences: (1) returned size is bounded only by the remote payload - no cap exists between backend response and every consumer (cubit list state, inbox UI); (2) the same account can show different lists depending on path - fresh load shows everything, offline-after-restart load shows at most 100 items / 30 days.

### Options evaluated

**(a) Accept return-all and document it (current intentional behavior).** Repository returns exactly what the backend sent (read-state overlay applied, `:99-104`); trim remains a storage-retention policy only. Document the contract: callers must not assume a bound; the Backend contract (when it exists) owns payload sizing.

**(b) Trim the return identically to the cache (30 days / 100).** One consistent list on every path, bounded memory/render cost. Cost: repository silently drops older/overflow backend items from **all** consumers - a display-invisible data loss at the data layer, with no signal in `NotificationFetchResult` that anything was dropped.

**(c) Display cap at cubit/UI layer.** Repository stays full and honest; the senior/product picks a presentation cap (count and/or age) applied where the list renders. Cost: every current/future consumer must implement it (or share a helper); data-layer inconsistency between fresh/cached paths remains for non-UI consumers.

### System impact per option

- (a) No code change. Payload/memory risk sits with backend response size (no Backend contract exists yet, so sizes are hypothetical). Fresh-vs-cached list inconsistency remains by design.
- (b) Small change (return `_trimForCache(merged)`), one test update (`:258` shape extends to return). Risk: teams later debugging "old notification missing" find a silent drop in the repository; pagination over full history becomes impossible without another change.
- (c) Largest surface: cubit or widget change plus tests per consumer; repository contract unchanged. Keeps full data available for a future paginated/search UI.

### Recommendation

**Adopt (a) now, with (c) as the named product follow-up if the inbox UX needs a cap.** Grounds: (b) trades a hypothetical render-cost concern for a real silent-data-loss behavior at the wrong layer, and it would make the repository - not the product - the owner of a display policy the code comment explicitly reserves for the senior (`:152-153`). While no Backend contract exists, payloads are demo-sized, so (a)'s cost is speculative; when the contract is written, its page-size/window terms are the right place to bound the payload (that is a Backend decision, recorded with P6). If the senior wants a hard repository-level guarantee instead, (b) is the honest variant - but it should be chosen knowing it drops data invisibly.

### Exact question for the decision owner (senior) - forward as-is

```text
يا بشمهندس، عندنا قرار بخصوص عدد الإشعارات الراجعة في P5: لما السيرفر يرد بقايمة إشعارات، إحنا بنرجع القايمة كلها زي ما هي لشاشة الإنبوكس، بينما النسخة المحلية بنقلّصها لأحدث مئة إشعار وبحد أقصى ثلاثين يوم. النتيجة إن القايمة اللي المستخدم شايفها لما النت شغال ممكن تبقى أكبر من اللي بيرجعله لما يفتح من غير نت. فهل نسيب الراجع زي ما هو من غير حد ونوثّق إن الحد ده مسؤولية السيرفر لما العقد يتكتب، ولا نقلّص الراجع كمان زي النسخة المحلية رغم إنه بيخبي إشعارات قديمة من غير ما حد ياخد باله، ولا نخلي التقليص في الشاشة نفسها؟
```

---

## Brief P6 - FNV-1a 31-bit notification-id collisions

### Problem (file:line evidence)

Every backend string id is mapped to the plugin's integer notification id by FNV-1a masked to 31 bits: `stableNotificationId` (`lib/src/models/app_notification.dart:182-188`, hash seed `:183`, mask `:188`; doc `:180-181` - stability across process restarts is required so a notification scheduled in an earlier run can still be cancelled). The getter is `notificationId` (`:97`).

That integer is the identity on every plugin surface: `show` passes `id: notification.notificationId` (`lib/src/core/local_notification_service.dart:190`), `zonedSchedule` passes it at `:233`, and `cancel` cancels by it (`:269-271`). Two distinct backend ids hashing to the same integer therefore **overwrite** each other when shown/scheduled, and cancelling one cancels the other.

Collision verified by direct computation this session (FNV-1a as in `:182-188`): `dk6k215llb5f` and `9safgbgb1jqb` both map to `1162385326`. The mapping uses a 31-bit space (2,147,483,648 values with the sign bit masked off). Birthday arithmetic on that space: collision probability ≈ 0.02% at 1,000 simultaneously-live ids, ≈ 2.3% at 10,000, ≈ 44% at 50,000. Per-device live notification counts are plausibly in the hundreds, so present-day risk is negligible - but the bound is set by **count of simultaneously live ids**, not by backend id format, and nothing in the kit warns when it happens.

### Options evaluated

**(a) Accept the mapping and document it.** Keep FNV-1a 31-bit as-is; document that distinct backend ids can collide in the plugin id space and that the later show/schedule wins. Zero code change; cross-restart cancel stability preserved.

**(b) Salt the hash (namespace by type and/or account).** Hash `type + account + id` instead of `id` alone. Reduces collisions **across** types/accounts (the same backend id reused in two contexts stops colliding), but same-type collisions still share the 31-bit bound. Cost: every existing pending notification's id changes on upgrade - pre-upgrade scheduled notifications become unaddressable by `cancel` until they fire (the stability promise in `:180-181` breaks for one upgrade cycle).

**(c) Backend-owned unique-id contract (no kit change now).** The Backend contract guarantees a stable, globally unique string id per notification (the long-random-id case), and the kit keeps its hash. Collision risk then rests on the contract, where id uniqueness logically belongs. Requires a Backend decision; kit code unchanged.

**(d) Local sequential/team-assigned integer ids.** Rejected on the existing evidence: ids must be stable across process restarts to cancel earlier schedules (`:180-181`); locally assigned sequences cannot be reconstructed after a restart without a persisted mapping table - a new storage system to solve a negligible-probability problem.

### System impact per option

- (a) No change. Residual risk documented; grows only with per-device live-id volume.
- (b) One-line hash input change + tests, but a one-time orphaning of pending notifications across the upgrade boundary; does not raise the 31-bit ceiling for same-type volume.
- (c) No kit change; contract term for Backend to confirm. If Backend ids turn out short/sequential, count-driven risk is unchanged (birthday bound depends on count, not format) - the contract term that matters is uniqueness + stability, plus lateness: whether the same notification can ever reappear under a second id.
- (d) New persisted mapping, migration and corruption surface; rejected.

### Recommendation

**Adopt (a) + (c) together: accept the current mapping now, and put stable-id ownership explicitly into the Backend contract questions.** Grounds: salting (b) pays a real one-time breakage (orphaned pending ids) to only partition the collision space - the 31-bit ceiling for the realistic same-type case is untouched, and at plausible per-device volumes (hundreds of live ids) the computed probability is already negligible. The load-bearing unknown is not the hash; it is whether the backend's ids are stable and unique per notification - exactly what (c) asks, at zero kit cost. Revisit (b) only if the contract reveals short/sequential ids **and** expected per-device live volume in the tens of thousands.

### Exact question for the decision owners (senior + Backend) - forward as-is

```text
يا بشمهندس، عندنا قرار بخصوص رقم الإشعار في P6: إحنا بنحوّل رقم الإشعار الجاي من الباك إند لأي رقم صحيح صغير عن طريق FNV-1a، ولأن المساحة محدودة ممكن رقمين مختلفين تمامًا يطلعوا نفس الرقم الصغير ده، زي ما حصل مع رقمين جرّبناهم وطلعوا نفس القيمة بالضبط، ووقتها الإشعار التاني بيغطي على الأول أو إلغاء واحد بيلغي التاني. حجم المساحة كبير كفاية لعدد الإشعارات المتوقع على جهاز واحد، بس السؤال الأساسي لمين ملك الرقم الثابت الفريد: هل الباك إند هيضمن إن كل إشعار ليه رقم ثابت ومميز مبيتكرارش وما بيتغيرش، ولو حصل تصادم في الرقم الصغير ده مين المسؤول وإيه السلوك المقبول، ولا تحبوا إننا نزوّد حماية عندنا في الأداة زي خلط نوع الإشعار والحساب في الرقم مع قبول إن الإشعارات المجدولة قبل التحديث مش هيعرف يلغيها بنفس الطريقة؟
```

---

## Sources (all read or computed this session)

- `lib/src/data/notification_repository_impl.dart` - `:21-22` (timeout/retry dartdoc), `:28` (10s default), `:40-42` (attempts/cache caps), `:55-85` (loop + stale-first), `:99-112` (overlay/trim/return), `:147-168` (trim dartdoc + implementation).
- `lib/src/models/app_notification.dart` - `:97` (`notificationId` getter), `:180-188` (FNV-1a doc + `stableNotificationId`).
- `lib/src/core/local_notification_service.dart` - `:190` (show id), `:233` (schedule id), `:269-271` (cancel by id).
- `test/data/notification_repository_impl_test.dart` - `:203-223` (stale-first pin), `:225-256` (retry when cache read fails), `:258+` (30-day cache trim).
- Collision check computed this session from the `:182-188` algorithm: `dk6k215llb5f` → `1162385326`, `9safgbgb1jqb` → `1162385326`.
- `docs/internal/d4-detect-decision-brief-2026-12-11.md` - format model (gap evidence → options → recommendation → exact owner question → sources).
- `docs/internal/notification-kit-full-recheck-report-2026-12-11-round2-rerun.md` on `audit/notification-kit-full-recheck-2026-12-11-round2-rerun` (`a67acc8…`) - round-2 classification: P4/P5/P6 NOT FIXED, no decision recorded, no local fix for any of the three.


