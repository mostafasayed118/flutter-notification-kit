import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppNotification.fromJson', () {
    test('parses a full payload', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': 'order-42',
        'title': 'Order confirmed',
        'body': 'Your order was confirmed.',
        'type': 'order_confirmed',
        'relatedId': 'order-42',
        'isRead': true,
        'createdAt': '2026-12-08T09:30:00.000Z',
        'payload': '{"route":"/orders/order-42"}',
      });

      expect(notification.id, 'order-42');
      expect(notification.title, 'Order confirmed');
      expect(notification.body, 'Your order was confirmed.');
      expect(notification.type, 'order_confirmed');
      expect(notification.relatedId, 'order-42');
      expect(notification.isRead, isTrue);
      expect(notification.createdAt, DateTime.utc(2026, 12, 8, 9, 30));
      expect(notification.payload, '{"route":"/orders/order-42"}');
    });

    test('applies defaults for optional fields', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': 7,
        'title': 'Hello',
        'body': 'World',
        'type': 'system',
        'createdAt': '2026-12-08T09:30:00Z',
      });

      expect(notification.id, '7');
      expect(notification.relatedId, isNull);
      expect(notification.isRead, isFalse);
      expect(notification.payload, isNull);
    });

    test('parses the snake_case created_at key', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': 'order-9',
        'title': 'Order',
        'body': 'Body',
        'type': 'order_confirmed',
        'created_at': '2026-12-08T09:30:00.000Z',
      });

      expect(notification.createdAt, DateTime.utc(2026, 12, 8, 9, 30));
    });

    test('prefers createdAt when both date keys are present', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': 'order-10',
        'title': 'Order',
        'body': 'Body',
        'type': 'order_confirmed',
        'createdAt': '2026-12-01T09:30:00.000Z',
        'created_at': '2026-12-08T09:30:00.000Z',
      });

      expect(notification.createdAt, DateTime.utc(2026, 12, 1, 9, 30));
    });

    test('coerces an empty title to null', () {
      final notification = AppNotification(
        id: '1',
        title: '',
        body: 'Body',
        type: 'system',
        createdAt: DateTime.utc(2026, 12, 8),
      );

      expect(notification.title, isNull);
    });

    test('coerces an empty title from JSON to null', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': '1',
        'title': '',
        'body': 'Body',
        'type': 'system',
        'createdAt': '2026-12-08T09:30:00Z',
      });

      expect(notification.title, isNull);
    });

    test('encodes map payloads as JSON strings', () {
      final notification = AppNotification.fromJson(<String, Object?>{
        'id': '1',
        'title': 'Hello',
        'body': 'World',
        'type': 'system',
        'createdAt': '2026-12-08T09:30:00Z',
        'payload': <String, Object?>{'route': '/home'},
      });

      expect(notification.payload, '{"route":"/home"}');
    });

    test('falls back to toString for non-string non-map payloads', () {
      final numeric = AppNotification.fromJson(<String, Object?>{
        'id': '1',
        'title': 'Hello',
        'body': 'World',
        'type': 'system',
        'createdAt': '2026-12-08T09:30:00Z',
        'payload': 42,
      });
      final boolean = AppNotification.fromJson(<String, Object?>{
        'id': '1',
        'title': 'Hello',
        'body': 'World',
        'type': 'system',
        'createdAt': '2026-12-08T09:30:00Z',
        'payload': true,
      });

      expect(numeric.payload, '42');
      expect(boolean.payload, 'true');
    });

    test('throws FormatException when title is not a string', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'id': '1',
          'title': 42,
          'body': 'World',
          'type': 'system',
          'createdAt': '2026-12-08T09:30:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (FormatException error) => error.message,
            'message',
            allOf(contains('title'), contains('String')),
          ),
        ),
      );
    });

    test('throws FormatException when body is not a string', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'id': '1',
          'title': 'Hello',
          'body': 42,
          'type': 'system',
          'createdAt': '2026-12-08T09:30:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (FormatException error) => error.message,
            'message',
            allOf(contains('body'), contains('String')),
          ),
        ),
      );
    });

    test('throws FormatException when relatedId is not a string', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'id': '1',
          'title': 'Hello',
          'body': 'World',
          'type': 'system',
          'relatedId': true,
          'createdAt': '2026-12-08T09:30:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (FormatException error) => error.message,
            'message',
            allOf(contains('relatedId'), contains('String')),
          ),
        ),
      );
    });

    test('throws FormatException when id is missing', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'title': 'Hello',
          'body': 'World',
          'type': 'system',
          'createdAt': '2026-12-08T09:30:00Z',
        }),
        throwsFormatException,
      );
    });

    test('throws FormatException when type is missing', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'id': '1',
          'title': 'Hello',
          'body': 'World',
          'createdAt': '2026-12-08T09:30:00Z',
        }),
        throwsFormatException,
      );
    });

    test('throws FormatException when createdAt is invalid', () {
      expect(
        () => AppNotification.fromJson(<String, Object?>{
          'id': '1',
          'title': 'Hello',
          'body': 'World',
          'type': 'system',
          'createdAt': 'not-a-date',
        }),
        throwsFormatException,
      );
    });
  });

  group('AppNotification serialization', () {
    final notification = AppNotification(
      id: 'order-42',
      title: 'Order confirmed',
      body: 'Your order was confirmed.',
      type: 'order_confirmed',
      relatedId: 'order-42',
      isRead: true,
      createdAt: DateTime.utc(2026, 12, 8, 9, 30),
      payload: '{"route":"/orders/order-42"}',
    );

    test('toJson produces a JSON compatible map', () {
      expect(notification.toJson(), <String, Object?>{
        'id': 'order-42',
        'title': 'Order confirmed',
        'body': 'Your order was confirmed.',
        'type': 'order_confirmed',
        'relatedId': 'order-42',
        'isRead': true,
        'createdAt': '2026-12-08T09:30:00.000Z',
        'payload': '{"route":"/orders/order-42"}',
      });
    });

    test('round trips through JSON', () {
      final restored = AppNotification.fromJson(notification.toJson());

      expect(restored, notification);
    });

    test('copyWith changes only the requested fields', () {
      final updated = notification.copyWith(isRead: false);

      expect(updated.isRead, isFalse);
      expect(updated.id, notification.id);
      expect(updated.title, notification.title);
      expect(updated.createdAt, notification.createdAt);
    });

    test('copyWith clears title, relatedId and payload when passed null', () {
      final cleared = notification.copyWith(
        title: null,
        relatedId: null,
        payload: null,
      );

      expect(cleared.title, isNull);
      expect(cleared.relatedId, isNull);
      expect(cleared.payload, isNull);
      expect(cleared.id, notification.id);
      expect(cleared.body, notification.body);
    });

    test('copyWith keeps nullable fields when they are omitted', () {
      final updated = notification.copyWith(isRead: false);

      expect(updated.title, notification.title);
      expect(updated.relatedId, notification.relatedId);
      expect(updated.payload, notification.payload);
    });
  });

  group('AppNotification.notificationId', () {
    test('is stable for the same id', () {
      final first = AppNotification(
        id: 'order-42',
        title: 'a',
        body: 'b',
        type: 'system',
        createdAt: DateTime.utc(2026),
      );
      final second = first.copyWith(title: 'changed');

      expect(first.notificationId, second.notificationId);
    });

    test('is positive and fits a signed 32 bit integer', () {
      final id = AppNotification(
        id: 'order-42',
        title: 'a',
        body: 'b',
        type: 'system',
        createdAt: DateTime.utc(2026),
      ).notificationId;

      expect(id, greaterThanOrEqualTo(0));
      expect(id, lessThanOrEqualTo(0x7fffffff));
    });

    test('differs for different notification ids', () {
      final first = AppNotification(
        id: 'order-42',
        title: 'a',
        body: 'b',
        type: 'system',
        createdAt: DateTime.utc(2026),
      );
      final second = first.copyWith(id: 'order-43');

      expect(first.notificationId, isNot(second.notificationId));
    });
  });
}
