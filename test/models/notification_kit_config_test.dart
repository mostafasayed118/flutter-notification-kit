import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const orders = NotificationChannelConfig(id: 'orders', name: 'Orders');
  const promos = NotificationChannelConfig(id: 'promos', name: 'Promotions');

  NotificationKitConfig buildConfig({
    List<NotificationChannelConfig> channels =
        const <NotificationChannelConfig>[orders, promos],
    String defaultChannelId = 'orders',
    Map<String, String> channelByType = const <String, String>{
      'promotion': 'promos',
    },
  }) {
    return NotificationKitConfig(
      androidIcon: 'ic_notification',
      channels: channels,
      defaultChannelId: defaultChannelId,
      timeZoneName: 'Africa/Cairo',
      channelByType: channelByType,
      knownTypes: const <String>{'promotion', 'order_confirmed'},
    );
  }

  test('finds the default channel', () {
    expect(buildConfig().defaultChannel, orders);
  });

  test('maps a known type to its channel', () {
    expect(buildConfig().channelForType('promotion'), promos);
  });

  test('falls back to the default channel for unmapped types', () {
    expect(buildConfig().channelForType('order_confirmed'), orders);
  });

  group('validate', () {
    test('accepts a valid configuration', () {
      expect(buildConfig().validate, returnsNormally);
    });

    test('rejects an empty channel list', () {
      expect(
        buildConfig(channels: const <NotificationChannelConfig>[]).validate,
        throwsStateError,
      );
    });

    test('rejects duplicate channel ids', () {
      expect(
        buildConfig(
          channels: const <NotificationChannelConfig>[
            orders,
            NotificationChannelConfig(id: 'orders', name: 'Duplicate'),
          ],
        ).validate,
        throwsStateError,
      );
    });

    test('rejects a missing default channel', () {
      expect(
        buildConfig(defaultChannelId: 'missing').validate,
        throwsStateError,
      );
    });

    test('rejects a type mapped to an unknown channel', () {
      expect(
        buildConfig(
          channelByType: const <String, String>{'promotion': 'missing'},
        ).validate,
        throwsStateError,
      );
    });

    test('rejects empty required strings', () {
      expect(
        buildConfig(
          channels: const <NotificationChannelConfig>[
            NotificationChannelConfig(id: '', name: ''),
          ],
          defaultChannelId: '',
        ).validate,
        throwsStateError,
      );
    });
  });
}
