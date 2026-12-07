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
}
