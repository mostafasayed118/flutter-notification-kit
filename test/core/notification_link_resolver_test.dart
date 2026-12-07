import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_notification_logger.dart';

void main() {
  final notification = AppNotification(
    id: '1',
    title: 'Order confirmed',
    body: 'Your order was confirmed.',
    type: 'order_confirmed',
    createdAt: DateTime.utc(2026, 12, 8),
    payload: '{"route":"/orders/1"}',
  );

  test('resolves a link for a known type with a valid payload', () {
    final logger = TestNotificationLogger();
    final resolver = NotificationLinkResolver(
      knownTypes: const <String>{'order_confirmed'},
      logger: logger,
    );

    final link = resolver.resolve(notification);

    expect(link, isNotNull);
    expect(link!.route, '/orders/1');
    expect(logger.warnings, isEmpty);
  });

  test('returns no link and warns for an unknown type', () {
    final logger = TestNotificationLogger();
    final resolver = NotificationLinkResolver(
      knownTypes: const <String>{'promotion'},
      logger: logger,
    );

    final link = resolver.resolve(notification);

    expect(link, isNull);
    expect(logger.warnings.single, contains('order_confirmed'));
  });

  test('treats an empty payload as no link without warning', () {
    final logger = TestNotificationLogger();
    final resolver = NotificationLinkResolver(
      knownTypes: const <String>{'order_confirmed'},
      logger: logger,
    );

    final link = resolver.resolve(notification.copyWith(payload: ''));

    expect(link, isNull);
    expect(logger.warnings, isEmpty);
  });

  test('warns when a known type carries an invalid payload', () {
    final logger = TestNotificationLogger();
    final resolver = NotificationLinkResolver(
      knownTypes: const <String>{'order_confirmed'},
      logger: logger,
    );

    final link = resolver.resolve(notification.copyWith(payload: 'broken'));

    expect(link, isNull);
    expect(logger.warnings, hasLength(1));
  });
}
