import 'package:flutter/foundation.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugNotificationLogger', () {
    late List<String?> messages;
    late DebugPrintCallback originalDebugPrint;

    setUp(() {
      messages = <String?>[];
      originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        messages.add(message);
      };
    });

    tearDown(() {
      debugPrint = originalDebugPrint;
    });

    test('warning without an error omits the suffix', () {
      const DebugNotificationLogger().warning('careful');

      expect(messages, <String?>[
        '[flutter_notification_kit] WARNING: careful',
      ]);
    });

    test('a non-const instance logs through debugPrint', () {
      final logger = DebugNotificationLogger();

      logger.warning('careful', 'detail');

      expect(messages, <String?>[
        '[flutter_notification_kit] WARNING: careful (detail)',
      ]);
    });

    test('warning with an error appends it in parentheses', () {
      const DebugNotificationLogger().warning('careful', StateError('boom'));

      expect(messages, <String?>[
        '[flutter_notification_kit] WARNING: careful (Bad state: boom)',
      ]);
    });
  });

  group('NoopNotificationLogger', () {
    test('discards warning messages', () {
      const logger = NoopNotificationLogger();

      expect(() {
        logger.warning('careful', StateError('boom'));
      }, returnsNormally);
    });
  });

  group('NotificationKitException', () {
    test('toString prefixes the message', () {
      expect(
        const NotificationKitException('storage unavailable').toString(),
        'NotificationKitException: storage unavailable',
      );
    });

    test('fetch exception carries an optional status code', () {
      final error = NotificationFetchException('offline', statusCode: 503);
      final transportError = NotificationFetchException('offline');

      expect(error.statusCode, 503);
      expect(error.message, 'offline');
      expect(transportError.statusCode, isNull);
    });

    test('subclasses inherit the prefixed toString', () {
      expect(
        const NotificationFetchException('offline').toString(),
        'NotificationKitException: offline',
      );
      expect(
        const NotificationScheduleLimitException('full').toString(),
        'NotificationKitException: full',
      );
    });
  });
}
