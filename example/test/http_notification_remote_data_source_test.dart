import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notification_kit_example/http_notification_remote_data_source.dart';

void main() {
  test('defaults to a 10 second timeout', () {
    final source = HttpNotificationRemoteDataSource(
      baseUri: Uri.parse('https://example.test/'),
      client: MockClient(
        (http.Request request) async => http.Response('', 200),
      ),
    );

    expect(source.timeout, const Duration(seconds: 10));
  });

  test('times out when a request exceeds the configured timeout', () async {
    final pending = Completer<http.Response>();
    final source = HttpNotificationRemoteDataSource(
      baseUri: Uri.parse('https://example.test/'),
      client: MockClient((http.Request request) => pending.future),
      timeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      source.fetchNotifications(),
      throwsA(isA<TimeoutException>()),
    );
  });
}
