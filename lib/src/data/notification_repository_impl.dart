import 'dart:async';
import 'dart:math';

import '../core/notification_kit_exception.dart';
import '../core/notification_logger.dart';
import '../data/datasources/notification_local_data_source.dart';
import '../data/datasources/notification_remote_data_source.dart';
import '../domain/notification_repository.dart';
import '../models/app_notification.dart';
import '../models/notification_fetch_result.dart';
import '../models/notification_kit_config.dart';

Future<void> _defaultRetryDelay(Duration duration) =>
    Future<void>.delayed(duration);

DateTime _systemNow() => DateTime.now();

/// Remote first repository that keeps a local cache for offline fallback.
class NotificationRepositoryImpl implements NotificationRepository {
  /// Creates a repository.
  ///
  /// [remoteTimeout] bounds each remote attempt. [retryBaseDelay] is the
  /// initial full jitter base; the repository makes at most three attempts.
  /// [now] is the clock used for cache retention. [maxCacheAge] and
  /// [maxCachedItems] bound what the cache retains (defaults: 30 days,
  /// 100 items, matching `NotificationKitConfig`); pass the config values
  /// to keep one retention policy for the app.
  NotificationRepositoryImpl({
    required NotificationRemoteDataSource remote,
    required NotificationLocalDataSource local,
    NotificationLogger logger = const NoopNotificationLogger(),
    Duration remoteTimeout = const Duration(seconds: 10),
    Duration retryBaseDelay = const Duration(milliseconds: 500),
    Future<void> Function(Duration) retryDelay = _defaultRetryDelay,
    DateTime Function() now = _systemNow,
    Duration maxCacheAge = NotificationKitConfig.defaultCacheMaxAge,
    int maxCachedItems = NotificationKitConfig.defaultCacheMaxItems,
  }) : _remote = remote,
       _local = local,
       _logger = logger,
       _remoteTimeout = remoteTimeout,
       _retryBaseDelay = retryBaseDelay,
       _retryDelay = retryDelay,
       _now = now,
       _maxCacheAge = _validateMaxCacheAge(maxCacheAge),
       _maxCachedItems = _validateMaxCachedItems(maxCachedItems);

  static Duration _validateMaxCacheAge(Duration value) {
    if (value.isNegative) {
      throw ArgumentError.value(
        value,
        'maxCacheAge',
        'Cache max age must not be negative.',
      );
    }
    return value;
  }

  static int _validateMaxCachedItems(int value) {
    if (value < 1) {
      throw ArgumentError.value(
        value,
        'maxCachedItems',
        'Cache max items must be at least 1.',
      );
    }
    return value;
  }

  static const int _maxAttempts = 3;

  final NotificationRemoteDataSource _remote;
  final NotificationLocalDataSource _local;
  final NotificationLogger _logger;
  final Duration _remoteTimeout;
  final Duration _retryBaseDelay;
  final Future<void> Function(Duration) _retryDelay;
  final DateTime Function() _now;
  final Duration _maxCacheAge;
  final int _maxCachedItems;
  final Random _random = Random();
  Future<void> _writeTail = Future<void>.value();

  @override
  Future<NotificationFetchResult> getNotifications() async {
    late List<AppNotification> remoteItems;
    var attempt = 0;
    while (true) {
      try {
        remoteItems = await _remote.fetchNotifications().timeout(
          _remoteTimeout,
        );
        break;
      } catch (error) {
        final cached = await _readCacheOrEmpty();
        if (cached.isNotEmpty) {
          _logger.warning(
            'Remote notifications failed. Falling back to the local cache.',
            error,
          );
          return NotificationFetchResult(notifications: cached, isStale: true);
        }
        if (!_isTransient(error) || attempt >= _maxAttempts - 1) {
          _logger.warning(
            'Remote notifications failed with no cache available.',
            error,
          );
          rethrow;
        }
        final baseMs = _retryBaseDelay.inMilliseconds * (1 << attempt);
        final jitterMs = _random.nextInt(baseMs + 1);
        await _retryDelay(Duration(milliseconds: jitterMs));
        attempt++;
      }
    }

    final readIds = <String>{};
    try {
      final cached = await _local.readAll();
      for (final item in cached) {
        if (item.isRead) {
          readIds.add(item.id);
        }
      }
    } catch (error) {
      _logger.warning('Reading the notification cache failed.', error);
    }

    final merged = <AppNotification>[
      for (final item in remoteItems)
        readIds.contains(item.id) && !item.isRead
            ? item.copyWith(isRead: true)
            : item,
    ];

    try {
      await _serializeWrite(() => _local.writeAll(_trimForCache(merged)));
    } catch (error) {
      _logger.warning('Writing the notification cache failed.', error);
    }

    return NotificationFetchResult(notifications: merged);
  }

  @override
  Future<void> markAsRead(String id) =>
      _serializeWrite(() => _local.markAsRead(id));

  @override
  Future<int> getUnreadCount() async {
    final cached = await _local.readAll();
    return cached.where((AppNotification item) => !item.isRead).length;
  }

  @override
  Future<void> clear() => _serializeWrite(() => _local.clear());

  /// Runs one write after every earlier write finished.
  ///
  /// Single key cache writes are read-modify-write operations, so two writes
  /// that overlap could lose an update. The queue keeps them in order.
  Future<T> _serializeWrite<T>(Future<T> Function() action) {
    final result = _writeTail.then((_) => action());
    _writeTail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<List<AppNotification>> _readCacheOrEmpty() async {
    try {
      return await _local.readAll();
    } catch (error) {
      _logger.warning('Reading the notification cache failed.', error);
      return const <AppNotification>[];
    }
  }

  /// Returns the cache subset: newest first, at most 100 items, no older
  /// than 30 days.
  ///
  /// The trim before `writeAll` caps what is cached (30 days, 100 most recent
  /// items). The returned `NotificationFetchResult` intentionally keeps the
  /// full merged remote list; a display cap is a separate product decision for
  /// the senior.
  List<AppNotification> _trimForCache(List<AppNotification> items) {
    final cutoff = _now().subtract(_maxCacheAge);
    final retained =
        <AppNotification>[
          for (final item in items)
            if (!item.createdAt.isBefore(cutoff)) item,
        ]..sort(
          (AppNotification a, AppNotification b) =>
              b.createdAt.compareTo(a.createdAt),
        );
    if (retained.length <= _maxCachedItems) {
      return retained;
    }
    return retained.sublist(0, _maxCachedItems);
  }

  bool _isTransient(Object error) {
    if (error is TimeoutException) {
      return true;
    }
    if (error is FormatException) {
      return false;
    }
    if (error is NotificationFetchException) {
      final statusCode = error.statusCode;
      return statusCode == null || statusCode >= 500;
    }
    return true;
  }
}
