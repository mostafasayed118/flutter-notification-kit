import 'dart:async';

import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_notification_kit/src/data/notification_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/notification_fixtures.dart';
import '../helpers/test_notification_logger.dart';

class MockRemoteDataSource extends Mock
    implements NotificationRemoteDataSource {}

class MockLocalDataSource extends Mock implements NotificationLocalDataSource {}

void main() {
  late MockRemoteDataSource remote;
  late MockLocalDataSource local;
  late TestNotificationLogger logger;
  late NotificationRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(<AppNotification>[]);
  });

  setUp(() {
    remote = MockRemoteDataSource();
    local = MockLocalDataSource();
    logger = TestNotificationLogger();
    repository = NotificationRepositoryImpl(
      remote: remote,
      local: local,
      logger: logger,
    );
  });

  group('constructor retention validation', () {
    test('rejects a non-positive cache item limit', () {
      expect(
        () => NotificationRepositoryImpl(
          remote: remote,
          local: local,
          maxCachedItems: 0,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError error) => error.name,
            'name',
            'maxCachedItems',
          ),
        ),
      );
      expect(
        () => NotificationRepositoryImpl(
          remote: remote,
          local: local,
          maxCachedItems: -3,
        ),
        throwsArgumentError,
      );
    });

    test('rejects a negative cache max age', () {
      expect(
        () => NotificationRepositoryImpl(
          remote: remote,
          local: local,
          maxCacheAge: const Duration(days: -1),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError error) => error.name,
            'name',
            'maxCacheAge',
          ),
        ),
      );
    });
  });

  group('getNotifications', () {
    test('returns remote data and caches it when the cache is empty', () async {
      final remoteItems = <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ];
      when(() => remote.fetchNotifications())
          .thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenAnswer((_) async {});

      final result = await repository.getNotifications();

      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
      verify(() => local.writeAll(remoteItems)).called(1);
    });

    test('keeps cached read state on top of fresh remote data', () async {
      final remoteItems = <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2'),
      ];
      when(() => remote.fetchNotifications())
          .thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer(
        (_) async => <AppNotification>[
          buildNotification(id: '2', isRead: true),
        ],
      );
      when(() => local.writeAll(any())).thenAnswer((_) async {});

      final result = await repository.getNotifications();

      final items = result.notifications;
      expect(items.firstWhere((item) => item.id == '1').isRead, isFalse);
      expect(items.firstWhere((item) => item.id == '2').isRead, isTrue);
      expect(result.isStale, isFalse);
    });

    test('falls back to the cache when the remote source fails', () async {
      final cached = <AppNotification>[
        buildNotification(id: 'cached', isRead: true),
      ];
      when(() => remote.fetchNotifications())
          .thenThrow(const NotificationFetchException('offline'));
      when(() => local.readAll()).thenAnswer((_) async => cached);

      final result = await repository.getNotifications();

      expect(result.notifications, cached);
      expect(result.isStale, isTrue);
      expect(logger.warnings, hasLength(1));
    });

    test('rethrows when the remote fails and the cache is empty', () async {
      when(() => remote.fetchNotifications())
          .thenThrow(const NotificationFetchException('offline'));
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);

      await expectLater(
        repository.getNotifications(),
        throwsA(isA<NotificationFetchException>()),
      );
    });

    test(
      'returns stale cache when the remote call times out and cache has data',
      () async {
        final cached = <AppNotification>[
          buildNotification(id: 'cached', isRead: true),
        ];
        final pending = Completer<List<AppNotification>>();
        when(() => remote.fetchNotifications())
            .thenAnswer((_) => pending.future);
        when(() => local.readAll()).thenAnswer((_) async => cached);
        final timedRepository = NotificationRepositoryImpl(
          remote: remote,
          local: local,
          logger: logger,
          remoteTimeout: const Duration(milliseconds: 20),
        );

        final result = await timedRepository.getNotifications();

        expect(result.notifications, cached);
        expect(result.isStale, isTrue);
        expect(logger.warnings, hasLength(1));
      },
    );

    test('rethrows the timeout when the cache is empty', () async {
      final pending = Completer<List<AppNotification>>();
      when(() => remote.fetchNotifications()).thenAnswer((_) => pending.future);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      final timedRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        remoteTimeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        timedRepository.getNotifications(),
        throwsA(isA<TimeoutException>()),
      );
    });

    test(
      'retries a transient failure up to 3 attempts then succeeds',
      () async {
        final remoteItems = <AppNotification>[
          buildNotification(id: '1'),
          buildNotification(id: '2'),
        ];
        var attempts = 0;
        when(() => remote.fetchNotifications()).thenAnswer((_) async {
          attempts++;
          if (attempts < 3) {
            throw const NotificationFetchException('offline');
          }
          return remoteItems;
        });
        when(() => local.readAll())
            .thenAnswer((_) async => <AppNotification>[]);
        when(() => local.writeAll(any())).thenAnswer((_) async {});
        final retryRepository = NotificationRepositoryImpl(
          remote: remote,
          local: local,
          logger: logger,
          retryDelay: (_) async {},
        );

        final result = await retryRepository.getNotifications();

        expect(attempts, 3);
        expect(result.notifications, remoteItems);
        expect(result.isStale, isFalse);
      },
    );

    test('does not retry a permanent 4xx failure', () async {
      when(() => remote.fetchNotifications()).thenThrow(
        const NotificationFetchException('bad request', statusCode: 400),
      );
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      final retryRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        retryDelay: (_) async {},
      );

      await expectLater(
        retryRepository.getNotifications(),
        throwsA(isA<NotificationFetchException>()),
      );
      verify(() => remote.fetchNotifications()).called(1);
    });

    test('returns cached data immediately without retrying', () async {
      final cached = <AppNotification>[buildNotification(id: 'cached')];
      when(() => remote.fetchNotifications())
          .thenThrow(const NotificationFetchException('offline'));
      when(() => local.readAll()).thenAnswer((_) async => cached);
      var delayCalls = 0;
      final retryRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        retryDelay: (_) async => delayCalls++,
      );

      final result = await retryRepository.getNotifications();

      expect(result.notifications, cached);
      expect(result.isStale, isTrue);
      expect(delayCalls, 0);
      verify(() => remote.fetchNotifications()).called(1);
    });

    test('still retries when the cache read itself fails', () async {
      final remoteItems = <AppNotification>[buildNotification(id: '1')];
      var attempts = 0;
      when(() => remote.fetchNotifications()).thenAnswer((_) async {
        attempts++;
        if (attempts < 3) {
          throw const NotificationFetchException('offline');
        }
        return remoteItems;
      });
      var reads = 0;
      when(() => local.readAll()).thenAnswer((_) async {
        reads++;
        if (reads == 1) {
          throw Exception('cache read failed');
        }
        return <AppNotification>[];
      });
      when(() => local.writeAll(any())).thenAnswer((_) async {});
      final retryRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        retryDelay: (_) async {},
      );

      final result = await retryRepository.getNotifications();

      expect(attempts, 3);
      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
    });

    test(
      'trims notifications older than 30 days from the cache write',
      () async {
        final now = DateTime.utc(2026, 12, 8, 12);
        final fresh = buildNotification(
          id: 'fresh',
          createdAt: now.subtract(const Duration(days: 29)),
        );
        final boundary = buildNotification(
          id: 'boundary',
          createdAt: now.subtract(const Duration(days: 30)),
        );
        final stale = buildNotification(
          id: 'stale',
          createdAt: now.subtract(const Duration(days: 30, hours: 1)),
        );
        when(() => remote.fetchNotifications())
            .thenAnswer((_) async => <AppNotification>[stale, fresh, boundary]);
        when(() => local.readAll())
            .thenAnswer((_) async => <AppNotification>[]);
        when(() => local.writeAll(any())).thenAnswer((_) async {});
        final retentionRepository = NotificationRepositoryImpl(
          remote: remote,
          local: local,
          logger: logger,
          now: () => now,
        );

        await retentionRepository.getNotifications();

        final written =
            verify(() => local.writeAll(captureAny())).captured.single
                as List<AppNotification>;
        expect(
          written.map((AppNotification item) => item.id),
          unorderedEquals(<String>['fresh', 'boundary']),
        );
      },
    );

    test('keeps only the 100 most recent notifications in the cache', () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final items = <AppNotification>[
        for (var i = 0; i < 120; i++)
          buildNotification(
            id: 'n$i',
            createdAt: now.subtract(Duration(minutes: i)),
          ),
      ];
      when(() => remote.fetchNotifications())
          .thenAnswer((_) async => items.reversed.toList());
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenAnswer((_) async {});
      final retentionRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        now: () => now,
      );

      await retentionRepository.getNotifications();

      final written =
          verify(() => local.writeAll(captureAny())).captured.single
              as List<AppNotification>;
      expect(written, hasLength(100));
      expect(
        written.map((AppNotification item) => item.id),
        unorderedEquals(<String>[for (var i = 0; i < 100; i++) 'n$i']),
      );
    });

    test('retention defaults to 30 days and 100 items', () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final items = <AppNotification>[
        buildNotification(
          id: 'stale',
          createdAt: now.subtract(const Duration(days: 31)),
        ),
        for (var i = 0; i < 101; i++)
          buildNotification(
            id: 'n$i',
            createdAt: now.subtract(Duration(minutes: i)),
          ),
      ];
      when(() => remote.fetchNotifications()).thenAnswer((_) async => items);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenAnswer((_) async {});
      final retentionRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        now: () => now,
      );

      await retentionRepository.getNotifications();

      final written =
          verify(() => local.writeAll(captureAny())).captured.single
              as List<AppNotification>;
      expect(written, hasLength(100));
      expect(
        written.map((AppNotification item) => item.id),
        unorderedEquals(<String>[for (var i = 0; i < 100; i++) 'n$i']),
      );
    });

    test('retention honors configured age and item limits', () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final items = <AppNotification>[
        buildNotification(
          id: 'old',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
        buildNotification(
          id: 'newer',
          createdAt: now.subtract(const Duration(hours: 1)),
        ),
        buildNotification(id: 'newest', createdAt: now),
      ];
      when(() => remote.fetchNotifications()).thenAnswer((_) async => items);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenAnswer((_) async {});
      final retentionRepository = NotificationRepositoryImpl(
        remote: remote,
        local: local,
        logger: logger,
        now: () => now,
        maxCacheAge: const Duration(days: 1),
        maxCachedItems: 2,
      );

      await retentionRepository.getNotifications();

      final written =
          verify(() => local.writeAll(captureAny())).captured.single
              as List<AppNotification>;
      expect(
        written.map((AppNotification item) => item.id),
        unorderedEquals(<String>['newest', 'newer']),
      );
    });

    test('still returns remote data when the cache write fails', () async {
      final remoteItems = <AppNotification>[buildNotification(id: '1')];
      when(() => remote.fetchNotifications())
          .thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenAnswer((_) async => <AppNotification>[]);
      when(() => local.writeAll(any())).thenThrow(Exception('disk full'));

      final result = await repository.getNotifications();

      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
      expect(logger.warnings, hasLength(1));
    });

    test('returns remote data when reading cached read state fails', () async {
      final remoteItems = <AppNotification>[buildNotification(id: '1')];
      when(() => remote.fetchNotifications())
          .thenAnswer((_) async => remoteItems);
      when(() => local.readAll()).thenThrow(Exception('cache read failed'));
      when(() => local.writeAll(any())).thenAnswer((_) async {});

      final result = await repository.getNotifications();

      expect(result.notifications, remoteItems);
      expect(result.isStale, isFalse);
      expect(logger.warnings, hasLength(1));
    });
  });

  test('markAsRead delegates to the local cache', () async {
    when(() => local.markAsRead('1')).thenAnswer((_) async {});

    await repository.markAsRead('1');

    verify(() => local.markAsRead('1')).called(1);
  });

  test('serializes two concurrent markAsRead calls', () async {
    final racyLocal = _RacyLocalDataSource(<AppNotification>[
      buildNotification(id: '1'),
      buildNotification(id: '2'),
    ]);
    final racyRepository = NotificationRepositoryImpl(
      remote: remote,
      local: racyLocal,
    );

    await Future.wait(<Future<void>>[
      racyRepository.markAsRead('1'),
      racyRepository.markAsRead('2'),
    ]);

    final cached = await racyLocal.readAll();
    expect(
      cached
          .where((AppNotification item) => item.isRead)
          .map((item) => item.id),
      unorderedEquals(<String>['1', '2']),
    );
  });

  test('getUnreadCount counts unread cached notifications', () async {
    when(() => local.readAll()).thenAnswer(
      (_) async => <AppNotification>[
        buildNotification(id: '1'),
        buildNotification(id: '2', isRead: true),
        buildNotification(id: '3'),
      ],
    );

    expect(await repository.getUnreadCount(), 2);
  });

  test('clear delegates to the local cache', () async {
    when(() => local.clear()).thenAnswer((_) async {});

    await repository.clear();

    verify(() => local.clear()).called(1);
  });
}

class _RacyLocalDataSource implements NotificationLocalDataSource {
  _RacyLocalDataSource(List<AppNotification> items) : _items = items;

  List<AppNotification> _items;

  @override
  Future<List<AppNotification>> readAll() async =>
      List<AppNotification>.of(_items);

  @override
  Future<void> writeAll(List<AppNotification> notifications) async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
    _items = List<AppNotification>.of(notifications);
  }

  @override
  Future<void> markAsRead(String id) async {
    final current = await readAll();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _items = <AppNotification>[
      for (final item in current)
        item.id == id ? item.copyWith(isRead: true) : item,
    ];
  }

  @override
  Future<void> clear() async {
    _items = <AppNotification>[];
  }
}
