import 'dart:convert';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notification_kit_example/demo_notification_catalog.dart';

void main() {
  group('DemoNotificationCatalog', () {
    test('contains exactly the 13 documented pharmacy types', () {
      final specs = DemoNotificationCatalog.specs;

      expect(specs, hasLength(13));
      expect(
        specs.where((spec) => spec.audience == DemoAudience.pharmacist),
        hasLength(10),
      );
      expect(
        specs.where((spec) => spec.audience == DemoAudience.patient),
        hasLength(3),
      );
      expect(specs.map((spec) => spec.type).toSet(), hasLength(13));
      expect(specs.map((spec) => spec.route).toSet(), hasLength(13));
      expect(
        DemoNotificationCatalog.config.knownTypes,
        specs.map((spec) => spec.type).toSet(),
      );
    });

    test('config is valid and every type maps to a channel with a sound', () {
      final config = DemoNotificationCatalog.config;

      expect(config.validate, returnsNormally);
      for (final spec in DemoNotificationCatalog.specs) {
        final channel = config.channelForType(spec.type);
        expect(config.channelById(channel.id), isNotNull, reason: spec.type);
        expect(
          <String?>{'chime', 'success', 'alert', 'error'},
          contains(channel.soundName),
          reason: spec.type,
        );
      }
    });

    test('every payload parses to its documented absolute route', () {
      for (final spec in DemoNotificationCatalog.specs) {
        final link = NotificationLink.tryParse(spec.payload);

        expect(link, isNotNull, reason: spec.type);
        expect(link!.route, spec.route, reason: spec.type);
        expect(link.arguments, spec.arguments, reason: spec.type);
      }
    });

    test('builds an AppNotification with a stable id and payload', () {
      final spec = DemoNotificationCatalog.specs.first;
      final createdAt = DateTime.utc(2026, 12, 8);
      final notification = spec.toAppNotification(createdAt: createdAt);

      expect(notification.id, 'demo-${spec.type}');
      expect(notification.type, spec.type);
      expect(notification.payload, spec.payload);
      expect(notification.relatedId, spec.arguments['orderId']);
      expect(notification.createdAt, createdAt);
      expect(notification.isRead, isFalse);
    });

    test('uses the route payload shape understood by the kit', () {
      final decoded =
          jsonDecode(DemoNotificationCatalog.specs.first.payload)
              as Map<String, Object?>;

      expect(decoded['route'], isA<String>());
      expect(decoded['route'], startsWith('/'));
      expect(decoded['arguments'], isA<Map<String, Object?>>());
    });
  });
}
