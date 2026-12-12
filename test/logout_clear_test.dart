import 'dart:async';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/notification_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/notification_fixtures.dart';

class _FakeRemote implements NotificationRemoteDataSource {
  List<AppNotification> items = <AppNotification>[];
  Object? error;
  Completer<List<AppNotification>>? pending;

  @override
  Future<List<AppNotification>> fetchNotifications() async {
    final pendingFetch = pending;
    if (pendingFetch != null) {
      return pendingFetch.future;
    }
    final currentError = error;
    if (currentError != null) {
      throw currentError;
    }
    return items;
  }
}

class _FakeLocal implements NotificationLocalDataSource {
  List<AppNotification> stored = <AppNotification>[];

  @override
  Future<List<AppNotification>> readAll() async =>
      List<AppNotification>.of(stored);

  @override
  Future<void> writeAll(List<AppNotification> notifications) async {
    stored = List<AppNotification>.of(notifications);
  }

  @override
  Future<void> markAsRead(String id) async {
    stored = <AppNotification>[
      for (final item in stored)
        item.id == id ? item.copyWith(isRead: true) : item,
    ];
  }

  @override
  Future<void> clear() async {
    stored = <AppNotification>[];
  }
}

void main() {
  group('logout clear and account switch', () {
    late _FakeRemote remote;
    late _FakeLocal local;
    late NotificationRepositoryImpl repository;
    late NotificationsCubit cubit;

    setUp(() {
      remote = _FakeRemote();
      local = _FakeLocal();
      repository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        retryDelay: (_) async {},
      );
      cubit = NotificationsCubit(
        getNotifications: GetNotifications(repository),
        markAsRead: MarkAsRead(repository),
        clearNotifications: ClearNotifications(repository),
      );
    });

    tearDown(() => cubit.close());

    List<String> storedIds() =>
        local.stored.map((AppNotification item) => item.id).toList();

    test('account A data is gone after clear and a failing B pull', () async {
      remote.items = <AppNotification>[
        buildNotification(id: 'a1'),
        buildNotification(id: 'a2'),
      ];
      await cubit.load();
      expect(cubit.state, isA<NotificationsLoaded>());
      expect((cubit.state as NotificationsLoaded).unreadCount, 2);
      expect(storedIds(), containsAll(<String>['a1', 'a2']));

      await cubit.clearForLogout();

      expect(cubit.state, const NotificationsInitial());
      expect(local.stored, isEmpty);
      expect(await repository.getUnreadCount(), 0);

      // Account B signs in but its pull fails: nothing of A may resurface.
      remote.error = const NotificationFetchException('offline');
      await cubit.load();

      expect(cubit.state, isA<NotificationsError>());
      expect(local.stored, isEmpty);

      // When B's pull later succeeds, only B's notifications appear.
      remote.error = null;
      remote.items = <AppNotification>[buildNotification(id: 'b1')];
      await cubit.load();

      final loaded = cubit.state as NotificationsLoaded;
      expect(
        loaded.notifications.map((AppNotification item) => item.id),
        <String>['b1'],
      );
      expect(storedIds(), <String>['b1']);
    });

    test('a delayed pull finishing after clear is discarded', () async {
      remote.items = <AppNotification>[buildNotification(id: 'a1')];
      await cubit.load();
      expect(cubit.state, isA<NotificationsLoaded>());

      final pending = Completer<List<AppNotification>>();
      remote.pending = pending;
      final loading = cubit.load();
      await cubit.clearForLogout();
      pending.complete(<AppNotification>[buildNotification(id: 'b1')]);
      remote.pending = null;
      await loading;

      expect(cubit.state, const NotificationsInitial());
      expect(local.stored, isEmpty);

      remote.items = <AppNotification>[buildNotification(id: 'b1')];
      await cubit.load();

      final loaded = cubit.state as NotificationsLoaded;
      expect(
        loaded.notifications.map((AppNotification item) => item.id),
        <String>['b1'],
      );
      expect(storedIds(), <String>['b1']);
    });

    test('clear is safe when the cache is already empty', () async {
      await cubit.clearForLogout();
      await cubit.clearForLogout();

      expect(cubit.state, const NotificationsInitial());
      expect(local.stored, isEmpty);
      expect(await repository.getUnreadCount(), 0);
    });
  });
}
