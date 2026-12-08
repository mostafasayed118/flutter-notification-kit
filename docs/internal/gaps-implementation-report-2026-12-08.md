# Notification kit gaps implementation report

Date: 2026-12-08

Branch: `feat/gaps-implementation-2026-12-08`

Base: `489fdc883b3ba5233db41bf80f4f22e1f8fc1fbd`

Implementation commit: `ee1923d4a3c005578209971f1cc063feb323c133`

Status: ready for owner review. No merge, no reviewers, no labels.

## Result

Full suite run after the last code change: yes, at `ee1923d4a3c005578209971f1cc063feb323c133`.

- Package suite: 135 tests passed.
- Package coverage: 481 of 527 lines, 91.27 percent.
- Example suite: 37 tests passed.
- `flutter analyze`: no issues.
- `dart format --output=none --set-exit-if-changed`: clean.

The docs commit after `ee1923d` adds only this report. No production or test code changed after the full suite run.

Baseline before this branch was 121 package tests at 90.89 percent (429 of 472 lines) and 33 example tests. This branch adds 14 package tests and 4 example tests.

## Gaps implemented

### Gap 1: request timeout

- Every remote attempt is wrapped with `Future.timeout`, default 10 seconds, configurable through `remoteTimeout`.
- A timed out remote call flows through the existing stale cache fallback. With data cached the result is stale. With an empty cache the `TimeoutException` is rethrown.
- The repository added `example/lib/http_notification_remote_data_source.dart` using `package:http` with a 10 second per attempt timeout.
- Red first: repository tests failed on the missing `remoteTimeout` parameter, and the HTTP source did not exist.
- Green: repository timeout tests pass, HTTP source tests pass.

### Gap 2: bounded retry

- At most 3 attempts total.
- Full jitter exponential delay from 500 ms: base 500 ms for the first retry, base 1 second for the second retry.
- Retries only transient failures: timeouts, transport errors, and `NotificationFetchException` with no status or status 500 and above.
- No retry for 4xx, auth, or parse failures.
- Cached data short-circuits retry. A failed cache read is treated as empty and the retry continues.
- The timeout is per attempt; the retry loop sits outside it.
- Red first: missing `retryDelay` parameter and missing `statusCode` on `NotificationFetchException`.
- Green: retry tests pass, including 3 attempt recovery, 4xx single attempt, cache short circuit, and cache read failure.

### Gap 3: pessimistic mark as read and retry UI

- No optimistic read update. The cubit awaits persistence first.
- A failed persistence emits `NotificationsMarkAsReadFailed` with the unchanged list, the original unread count, and the failure message.
- No automatic retry.
- The example inbox listens for the failure state and shows a SnackBar with an explicit 10 second duration and a Retry action.
- The listener checks `mounted`, uses `ScaffoldMessenger.maybeOf`, and Retry calls `markAsRead` again.
- Red first: `NotificationsMarkAsReadFailed` did not exist.
- Green: cubit failure and retry tests pass, inbox SnackBar test passes.

### Gap 4: single key cache and serialized writes

- The whole notification list is stored under one key, `notifications`, with one `put`.
- `writeAll`, `markAsRead`, and `clear` are serialized through a repository write queue.
- A concurrency test failed before the queue with a real lost update (only one of two items marked read) and passes after it.
- This is a process local queue. It prevents overlapping read-modify-write operations in one repository instance. It is not a cross-process or ACID guarantee.
- Red first: missing `cacheKey` and the concurrent mark observed the lost update.
- Green: single key test and concurrent mark test pass.

### Gap 5: nullable title and type fallback

- `AppNotification` accepts a nullable title and stores an empty string as null.
- `title` is a getter over a private field so the class stays const constructible.
- JSON input with a missing, null, or empty title produces null.
- The local notification service already forwarded `notification.title`; now it forwards null to the plugin `show` call without extra branching. The added service test captures the plugin argument.
- The example inbox renders one fallback label per known type, all 13 demo types, plus a generic fallback for unknown types.
- Red first: model tests failed with actual empty string instead of null, the service test had no null title case, and the inbox had no fallback.
- Green: model tests (14), service tests (36), and inbox fallback test pass.

### Gap 6: cache retention

- Before `writeAll`, the repository trims the list to items whose `createdAt` is no older than 30 days and keeps at most the 100 most recent items.
- The local data source receives the trimmed list.
- The returned `NotificationFetchResult` keeps the full merged remote list. This matches the agreed wording that trimming happens before `writeAll`; the retention policy is a cache policy, not a display cap.
- Red first: the constructor had no `now` clock parameter.
- Green: 30 day trim (including the exact boundary) and 100 item cap tests pass.

## Verification detail

Focused runs during the work:

- `test/data`: local data source and repository.
- `test/models`: nullable title and JSON coercion.
- `test/presentation`: cubit failure and retry.
- `test/core`: local notification service null title plus the existing DST suite.
- `example/test`: inbox SnackBar, fallback title, and HTTP source.

There is no `test/app` directory in this package. The package test tree contains `core`, `data`, `domain`, `helpers`, `models`, and `presentation`.

Final commands:

```
flutter analyze
dart format --output=none --set-exit-if-changed lib test example/lib example/test
flutter test --coverage
cd example && flutter test
```

Full package log: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\package-full.log`

Full example log: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\example-full.log`

## Device verification

Device: Infinix X6882, Android 14 (API 34), serial `13372704AR007777`.

The real example app seeds 13 notifications with non-empty titles and uses the mock remote, so it cannot force a mark as read failure. I built a temporary probe target, `example/tool/gaps_probe.dart`, that renders the real `example/lib/pages/inbox_page.dart` with two items and a repository that throws on the first `markAsRead` and succeeds on the second. The probe was removed before the final full suites; it is not part of the commit.

Gap 5, empty title fallback:

- Item one: id `probe-empty-title`, title empty string, type `order_confirmed`.
- Device UI dump showed `content-desc="Order confirmed&#10;Body without a title"`, so the empty title rendered as the order confirmed fallback.
- Item two kept its normal title, `Titled item`.
- Screenshot: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\gap5-fallback.png`
- UI dump: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\ui-gap5.xml`

Gap 3, failure SnackBar and retry:

- Tapped the empty title item. The repository threw.
- UI dump showed `content-desc="Could not mark the notification as read."`, `content-desc="Retry"`, and the count still `2 unread`. The item stayed unread.
- Screenshot: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\gap3b-snackbar.png`
- UI dump: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\ui-gap3b.xml`
- Tapped Retry. The second repository call succeeded and the count changed to `1 unread`.
- Screenshot: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\gap3c-retry-success.png`
- UI dump: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\ui-gap3c.xml`

SnackBar duration note:

- The widget test pins `SnackBar.duration` to exactly 10 seconds.
- On this device the SnackBar was still visible at about 12 seconds. `settings get secure accessibility_enabled` returned `1`, and Flutter keeps SnackBars visible when accessible navigation is on. The auto dismiss timer was therefore not observable on this device. The SnackBar disappeared when Retry was pressed.
- Evidence: `ui-duration-5s.xml`, `ui-duration-12s.xml`, `gap3-duration-5s.png`.

After the probe run I rebuilt and installed the normal example app with `flutter build apk --debug`. It launched into the demo page with 13 types and 13 unread. Screenshot: `C:\Users\ASUS\AppData\Local\Temp\opencode\gaps-device\normal-app-2.png`.

## Deviations and notes

1. The repository had no HTTP client at all: no `package:http`, no Dio, and no `HttpClient`. The Gap 1 client timeout is implemented in a new example data source, and `http` was added as a direct dependency of the example only. The package itself gains no dependency. The example `main.dart` still wires the mock remote; the HTTP source is available and tested but not used by the demo flow.
2. Cache retention trims only the list written to storage. The returned list stays the full merged remote list, so a remote page larger than 100 items is displayed in full and cached as the 100 most recent items.
3. The 10 second SnackBar duration is proven by the widget test, not by the on-device auto dismiss, because accessibility is enabled on the test device and Flutter suppresses the timer under accessible navigation.
4. The write queue is in-memory and process local. It fixes the demonstrated lost update between overlapping calls on one repository. It does not make the cache ACID and does not coordinate two processes.
5. `NotificationsMarkAsReadFailed` extends `NotificationsLoaded` so the existing loaded list rendering and the retry guard work without duplicating fields. `NotificationsLoaded` changed from `final class` to `class` to allow that in-library subclass.
6. The example `FakeNotificationRepository` test helper gained a `markAsReadError` field for the SnackBar test. It is test code only.
7. The first CI run flagged `prefer_initializing_formals` on the new HTTP example source, a lint the local analyzer version did not report. The private `_baseUri` field became a public final `baseUri` assigned with `this.baseUri`. The final analyzer run, full package suite, and full example suite were re-run after that fix at `ee1923d`.

## Files changed

Package:

- `lib/src/core/notification_kit_exception.dart`
- `lib/src/data/datasources/notification_local_data_source.dart`
- `lib/src/data/notification_repository_impl.dart`
- `lib/src/models/app_notification.dart`
- `lib/src/presentation/cubit/notifications_cubit.dart`
- `lib/src/presentation/cubit/notifications_state.dart`

Package tests:

- `test/core/local_notification_service_test.dart`
- `test/data/hive_notification_local_data_source_test.dart`
- `test/data/notification_repository_impl_test.dart`
- `test/models/app_notification_test.dart`
- `test/presentation/notifications_cubit_test.dart`

Example:

- `example/lib/http_notification_remote_data_source.dart` (new)
- `example/lib/pages/inbox_page.dart`
- `example/pubspec.yaml`
- `example/pubspec.lock`
- `example/test/http_notification_remote_data_source_test.dart` (new)
- `example/test/helpers/fake_notification_repository.dart`
- `example/test/inbox_page_test.dart`

Out of scope and untouched: merge, reviewers, labels, push to master.
