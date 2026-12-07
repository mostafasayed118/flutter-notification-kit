import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final policy = NotificationSchedulePolicy();

  test('allows iOS scheduling below the 64 notification limit', () {
    expect(policy.canSchedule(isIOS: true, pendingCount: 63), isTrue);
  });

  test('blocks iOS scheduling at the 64 notification limit', () {
    expect(policy.canSchedule(isIOS: true, pendingCount: 64), isFalse);
  });

  test('does not apply the iOS limit on Android', () {
    expect(policy.canSchedule(isIOS: false, pendingCount: 500), isTrue);
  });

  test('supports a custom limit', () {
    final custom = NotificationSchedulePolicy(maxPendingIOS: 2);

    expect(custom.canSchedule(isIOS: true, pendingCount: 1), isTrue);
    expect(custom.canSchedule(isIOS: true, pendingCount: 2), isFalse);
  });

  test('rejects an invalid limit', () {
    expect(
      () => NotificationSchedulePolicy(maxPendingIOS: 0),
      throwsArgumentError,
    );
  });
}
