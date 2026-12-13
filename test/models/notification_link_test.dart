import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_notification_logger.dart';

class _CapturingLogger implements NotificationLogger {
  final List<String> output = <String>[];

  @override
  void warning(String message, [Object? error]) {
    output.add(error == null ? message : '$message ($error)');
  }
}

void main() {
  group('NotificationLink.tryParse', () {
    test('returns null for null, empty and whitespace payloads', () {
      final logger = TestNotificationLogger();

      expect(NotificationLink.tryParse(null, logger: logger), isNull);
      expect(NotificationLink.tryParse('', logger: logger), isNull);
      expect(NotificationLink.tryParse('   ', logger: logger), isNull);
      expect(logger.warnings, isEmpty);
    });

    test('parses a route and arguments', () {
      final link = NotificationLink.tryParse(
        '{"route":"/orders/42","arguments":{"tab":"history"}}',
      );

      expect(link, isNotNull);
      expect(link!.route, '/orders/42');
      expect(link.arguments, <String, Object?>{'tab': 'history'});
    });

    test('defaults arguments to an empty map', () {
      final link = NotificationLink.tryParse('{"route":"/home"}');

      expect(link, isNotNull);
      expect(link!.arguments, isEmpty);
    });

    test('returns null when the route is missing or empty', () {
      final logger = TestNotificationLogger();

      expect(
        NotificationLink.tryParse('{"arguments":{}}', logger: logger),
        isNull,
      );
      expect(NotificationLink.tryParse('{"route":""}', logger: logger), isNull);
      expect(logger.warnings, hasLength(2));
    });

    test('returns null when the route is not a string', () {
      final logger = TestNotificationLogger();

      expect(NotificationLink.tryParse('{"route":42}', logger: logger), isNull);
      expect(logger.warnings, hasLength(1));
    });

    test('returns null for routes that are not absolute app paths', () {
      final logger = TestNotificationLogger();

      expect(
        NotificationLink.tryParse('{"route":"orders/42"}', logger: logger),
        isNull,
      );
      expect(logger.warnings, hasLength(1));
    });

    test('does not log the route when it is not absolute', () {
      final logger = _CapturingLogger();

      expect(
        NotificationLink.tryParse(
          '{"route":"orders/secret-route-token",'
          '"type":"secret-type-token"}',
          logger: logger,
        ),
        isNull,
      );

      expect(logger.output.join('\n'), isNot(contains('secret-route-token')));
      expect(logger.output.join('\n'), isNot(contains('secret-type-token')));
    });

    test('does not log payload contents when JSON is invalid', () {
      final logger = _CapturingLogger();

      expect(
        NotificationLink.tryParse(
          '{"route":"/secret-route-token","type":"secret-type-token",',
          logger: logger,
        ),
        isNull,
      );

      expect(logger.output.join('\n'), isNot(contains('secret-route-token')));
      expect(logger.output.join('\n'), isNot(contains('secret-type-token')));
    });

    test('returns null and warns for invalid JSON', () {
      final logger = TestNotificationLogger();

      expect(NotificationLink.tryParse('not-json', logger: logger), isNull);
      expect(logger.warnings, hasLength(1));
    });

    test('returns null and warns when JSON is not an object', () {
      final logger = TestNotificationLogger();

      expect(NotificationLink.tryParse('[1,2]', logger: logger), isNull);
      expect(logger.warnings, hasLength(1));
    });

    test('rejects routes with empty, parent, or query segments', () {
      for (final route in <String>[
        '//orders/42',
        '/orders//42',
        '/orders/../inbox',
        '/orders/42?tab=history',
        '/orders/42#frag',
      ]) {
        final logger = TestNotificationLogger();
        expect(
          NotificationLink.tryParse('{"route":"$route"}', logger: logger),
          isNull,
          reason: route,
        );
        expect(logger.warnings, hasLength(1), reason: route);
      }
    });

    test('keeps the link but warns when arguments are not a map', () {
      final logger = TestNotificationLogger();
      final link = NotificationLink.tryParse(
        '{"route":"/home","arguments":"nope"}',
        logger: logger,
      );

      expect(link, isNotNull);
      expect(link!.route, '/home');
      expect(link.arguments, isEmpty);
      expect(logger.warnings, hasLength(1));
    });
  });

  test('supports value equality', () {
    final first = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'tab': 'history'},
    );
    final second = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'tab': 'history'},
    );

    expect(first, second);
  });

  test('link equality uses the sorted arguments signature', () {
    final first = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'tab': 'history', 'source': 'push'},
    );
    final sameArgumentsDifferentOrder = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'source': 'push', 'tab': 'history'},
    );
    final differentArguments = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'source': 'push', 'tab': 'items'},
    );

    expect(first, sameArgumentsDifferentOrder);
    expect(first.hashCode, sameArgumentsDifferentOrder.hashCode);
    expect(first, isNot(differentArguments));
  });

  test('equality does not throw for non-encodable argument values', () {
    final opaque = Object();
    final first = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'opaque': opaque},
    );
    final second = NotificationLink(
      route: '/orders/42',
      arguments: <String, Object?>{'opaque': opaque},
    );

    expect(() => first == second, returnsNormally);
    expect(first, second);
    expect(first.hashCode, second.hashCode);
  });
}
