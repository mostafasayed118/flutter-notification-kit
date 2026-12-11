import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/inbox_pull_trigger.dart';

void main() {
  test('proposed defaults are the J-P1-20 values', () {
    expect(kInboxPollInterval, const Duration(seconds: 60));
    expect(kInboxBackoffInterval, const Duration(minutes: 5));
    expect(kInboxBackoffFailureThreshold, 3);
    expect(kInboxMaxPollInterval, const Duration(minutes: 5));
  });

  test('trigger logic reads the default constants', () {
    fakeAsync((async) {
      var pulls = 0;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          return true;
        },
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);
      expect(trigger.currentInterval, kInboxPollInterval);

      async.elapse(kInboxPollInterval);
      async.flushMicrotasks();
      expect(pulls, 2);

      async.elapse(kInboxPollInterval - const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(pulls, 2);

      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(pulls, 3);

      trigger.dispose();
    });
  });

  test('custom constants drive interval, threshold, ceiling, and reset', () {
    fakeAsync((async) {
      var pulls = 0;
      var succeed = false;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          return succeed;
        },
        pollInterval: const Duration(seconds: 10),
        backoffInterval: const Duration(seconds: 25),
        backoffFailureThreshold: 2,
        maxPollInterval: const Duration(seconds: 20),
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);
      expect(trigger.consecutiveFailures, 1);
      expect(trigger.currentInterval, const Duration(seconds: 10));

      async.elapse(const Duration(seconds: 10));
      async.flushMicrotasks();
      expect(pulls, 2);
      expect(trigger.consecutiveFailures, 2);
      // Backoff (25s) is capped at the 5-minute-style ceiling (here 20s).
      expect(trigger.currentInterval, const Duration(seconds: 20));

      async.elapse(const Duration(seconds: 19));
      async.flushMicrotasks();
      expect(pulls, 2);

      succeed = true;
      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(pulls, 3);
      expect(trigger.consecutiveFailures, 0);
      expect(trigger.currentInterval, const Duration(seconds: 10));

      trigger.dispose();
    });
  });

  test('timer is cancelled when the app goes to background', () {
    fakeAsync((async) {
      var pulls = 0;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          return true;
        },
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);
      expect(trigger.hasPendingTimer, isTrue);

      trigger.handleBackground();
      expect(trigger.isActive, isFalse);
      expect(trigger.hasPendingTimer, isFalse);

      async.elapse(const Duration(minutes: 10));
      async.flushMicrotasks();
      expect(pulls, 1);

      trigger.dispose();
    });
  });

  test('repeated foreground resumes do not duplicate the timer', () {
    fakeAsync((async) {
      var pulls = 0;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          return true;
        },
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      trigger.handleForeground();
      async.flushMicrotasks();
      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 3);

      async.elapse(kInboxPollInterval);
      async.flushMicrotasks();
      expect(pulls, 4);

      async.elapse(kInboxPollInterval);
      async.flushMicrotasks();
      expect(pulls, 5);

      trigger.dispose();
    });
  });

  test('a throwing pull counts as a failure and success resets', () {
    fakeAsync((async) {
      var pulls = 0;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          if (pulls == 1) {
            throw StateError('sync failed');
          }
          return true;
        },
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);
      expect(trigger.consecutiveFailures, 1);

      async.elapse(kInboxPollInterval);
      async.flushMicrotasks();
      expect(pulls, 2);
      expect(trigger.consecutiveFailures, 0);

      trigger.dispose();
    });
  });

  test('dispose cancels the timer and blocks further pulls', () {
    fakeAsync((async) {
      var pulls = 0;
      final trigger = InboxPullTrigger(
        pull: () async {
          pulls++;
          return true;
        },
      );

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);

      trigger.dispose();
      async.elapse(const Duration(minutes: 10));
      async.flushMicrotasks();
      expect(pulls, 1);

      trigger.handleForeground();
      async.flushMicrotasks();
      expect(pulls, 1);
    });
  });
}
