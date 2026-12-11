import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const orders = NotificationChannelConfig(id: 'orders', name: 'Orders');
  const promos = NotificationChannelConfig(id: 'promos', name: 'Promotions');

  NotificationKitConfig buildConfig({
    String androidIcon = 'ic_notification',
    List<NotificationChannelConfig> channels =
        const <NotificationChannelConfig>[orders, promos],
    String defaultChannelId = 'orders',
    String? timeZoneName = 'Africa/Cairo',
    bool schedulingEnabled = true,
    Map<String, String> channelByType = const <String, String>{
      'promotion': 'promos',
    },
    Set<String> knownTypes = const <String>{'promotion', 'order_confirmed'},
    Duration cacheMaxAge = const Duration(days: 30),
    int cacheMaxItems = 100,
  }) {
    return NotificationKitConfig(
      androidIcon: androidIcon,
      channels: channels,
      defaultChannelId: defaultChannelId,
      timeZoneName: timeZoneName,
      schedulingEnabled: schedulingEnabled,
      channelByType: channelByType,
      knownTypes: knownTypes,
      cacheMaxAge: cacheMaxAge,
      cacheMaxItems: cacheMaxItems,
    );
  }

  test('finds the default channel', () {
    expect(buildConfig().defaultChannel, orders);
  });

  test('cache retention defaults to 30 days and 100 items', () {
    const config = NotificationKitConfig(
      androidIcon: 'ic_notification',
      channels: <NotificationChannelConfig>[orders, promos],
      defaultChannelId: 'orders',
      timeZoneName: 'Africa/Cairo',
    );

    expect(config.cacheMaxAge, const Duration(days: 30));
    expect(config.cacheMaxItems, 100);
  });

  test('rejects a time zone with an unknown IANA region', () {
    final config = buildConfig(timeZoneName: 'Mars/Olympus');

    expect(
      config.validate,
      throwsA(
        isA<StateError>().having(
          (StateError error) => error.message,
          'message',
          allOf(contains('Mars/Olympus'), contains('IANA')),
        ),
      ),
    );
  });

  test('accepts a valid IANA time zone', () {
    expect(buildConfig(timeZoneName: 'Etc/UTC').validate, returnsNormally);
  });

  test('defaults schedulingEnabled to true', () {
    expect(buildConfig().schedulingEnabled, isTrue);
  });

  test('accepts a missing time zone when scheduling is disabled', () {
    expect(
      buildConfig(schedulingEnabled: false, timeZoneName: null).validate,
      returnsNormally,
    );
  });

  test('skips time zone validation when scheduling is disabled', () {
    expect(
      buildConfig(
        schedulingEnabled: false,
        timeZoneName: 'Mars/Olympus',
      ).validate,
      returnsNormally,
    );
  });

  test('rejects a missing time zone when scheduling is enabled', () {
    expect(
      buildConfig(timeZoneName: null).validate,
      throwsA(
        isA<StateError>().having(
          (StateError error) => error.message,
          'message',
          contains('timeZoneName is required'),
        ),
      ),
    );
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

    test('rejects a non-positive cache item limit', () {
      expect(buildConfig(cacheMaxItems: 0).validate, throwsStateError);
    });

    test('rejects a negative cache age limit', () {
      expect(
        buildConfig(cacheMaxAge: const Duration(days: -1)).validate,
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

    test('rejects an empty androidIcon', () {
      expect(
        buildConfig(androidIcon: '  ').validate,
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            contains('androidIcon is required'),
          ),
        ),
      );
    });

    test('rejects an empty timeZoneName', () {
      expect(
        buildConfig(timeZoneName: '').validate,
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            contains('timeZoneName is required'),
          ),
        ),
      );
    });

    test('rejects a channel with an empty name', () {
      expect(
        buildConfig(
          channels: const <NotificationChannelConfig>[
            NotificationChannelConfig(id: 'orders', name: '  '),
          ],
          channelByType: const <String, String>{},
        ).validate,
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            contains('Channel name is required for orders'),
          ),
        ),
      );
    });

    test('defaultChannel throws when the default channel is missing', () {
      expect(
        () => buildConfig(defaultChannelId: 'missing').defaultChannel,
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            contains('Default channel not found: missing'),
          ),
        ),
      );
    });
  });

  test('supports value equality through props', () {
    final first = buildConfig();
    final same = buildConfig();
    final otherKnownTypes = buildConfig(
      knownTypes: const <String>{'promotion'},
    );
    final otherIcon = buildConfig(androidIcon: 'ic_other');
    final otherScheduling = buildConfig(
      schedulingEnabled: false,
      timeZoneName: null,
    );

    expect(first, same);
    expect(first.hashCode, same.hashCode);
    expect(first, isNot(otherKnownTypes));
    expect(first, isNot(otherIcon));
    expect(first, isNot(otherScheduling));
  });
}
