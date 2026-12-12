import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses sensible defaults', () {
    const channel = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
    );

    expect(channel.description, isEmpty);
    expect(channel.soundName, isNull);
    expect(channel.importance, NotificationImportance.defaultImportance);
    expect(channel.playSound, isTrue);
    expect(channel.enableVibration, isTrue);
    expect(channel.showBadge, isTrue);
    expect(channel.visibility, NotificationLockScreenVisibility.private);
  });

  test('supports value equality', () {
    const first = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
      soundName: 'notification_chime',
      importance: NotificationImportance.high,
    );
    const second = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
      soundName: 'notification_chime',
      importance: NotificationImportance.high,
    );

    expect(first, second);
  });

  test('supports value equality for distinct instances', () {
    final first = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
      description: 'Updates',
      soundName: 'notification_chime',
      importance: NotificationImportance.high,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    );
    final same = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
      description: 'Updates',
      soundName: 'notification_chime',
      importance: NotificationImportance.high,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    );
    final different = NotificationChannelConfig(
      id: 'orders',
      name: 'Order updates',
      description: 'Updates',
      soundName: 'other_sound',
      importance: NotificationImportance.high,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    );

    expect(first, same);
    expect(first.hashCode, same.hashCode);
    expect(first, isNot(different));
  });
}
