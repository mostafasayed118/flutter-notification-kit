import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/notification_fixtures.dart';

class MockNotificationRepository extends Mock
    implements NotificationRepository {}

void main() {
  late MockNotificationRepository repository;

  setUp(() {
    repository = MockNotificationRepository();
  });

  test('GetNotifications delegates to the repository', () async {
    final items = <AppNotification>[buildNotification(id: '1')];
    final fetchResult = NotificationFetchResult(notifications: items);
    when(
      () => repository.getNotifications(),
    ).thenAnswer((_) async => fetchResult);

    final result = await GetNotifications(repository)();

    expect(result, fetchResult);
    verify(() => repository.getNotifications()).called(1);
  });

  test('MarkAsRead delegates to the repository', () async {
    when(() => repository.markAsRead('1')).thenAnswer((_) async {});

    await MarkAsRead(repository)('1');

    verify(() => repository.markAsRead('1')).called(1);
  });

  test('GetUnreadCount delegates to the repository', () async {
    when(() => repository.getUnreadCount()).thenAnswer((_) async => 4);

    final result = await GetUnreadCount(repository)();

    expect(result, 4);
  });
}
