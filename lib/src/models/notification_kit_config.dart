import 'package:equatable/equatable.dart';

import 'notification_channel_config.dart';

/// Settings shared by the notification services of one application.
class NotificationKitConfig extends Equatable {
  /// Creates a kit configuration.
  const NotificationKitConfig({
    required this.androidIcon,
    required this.channels,
    required this.defaultChannelId,
    this.timeZoneName,
    this.schedulingEnabled = true,
    this.channelByType = const <String, String>{},
    this.knownTypes = const <String>{},
    this.cacheMaxAge = NotificationKitConfig.defaultCacheMaxAge,
    this.cacheMaxItems = NotificationKitConfig.defaultCacheMaxItems,
  });

  /// Default cache retention age shared with the repository defaults, so
  /// one named constant owns the policy in both places.
  static const Duration defaultCacheMaxAge = Duration(days: 30);

  /// Default maximum number of retained cached notifications, shared with
  /// the repository defaults.
  static const int defaultCacheMaxItems = 100;

  /// Drawable resource name used as the Android notification icon.
  final String androidIcon;

  /// Android channels created during initialization.
  final List<NotificationChannelConfig> channels;

  /// Channel used when a type has no explicit mapping.
  final String defaultChannelId;

  /// IANA time zone used to interpret scheduled local times.
  ///
  /// Required when [schedulingEnabled] is true. When scheduling is
  /// disabled the value is ignored: [validate] skips it and initialization
  /// does not load the time zone database.
  final String? timeZoneName;

  /// Whether the application schedules notifications.
  ///
  /// Defaults to true so existing configurations keep scheduling. When
  /// false, [timeZoneName] is optional and unused, `schedule()` throws a
  /// [StateError], the exact alarm helpers report false because scheduling
  /// is disabled (not because permission was denied), and there are no
  /// pending scheduled notifications. Showing notifications, the cached
  /// inbox, and badges are unaffected.
  final bool schedulingEnabled;

  /// Optional mapping from notification type to channel id.
  final Map<String, String> channelByType;

  /// Types the application knows how to render and link.
  ///
  /// Informational only: the kit does not filter or drop notifications
  /// based on this set. Read it in application code when deciding whether
  /// a type is known.
  final Set<String> knownTypes;

  /// How long cached notifications are retained, counted back from the
  /// newest. The repository drops older cached items when it writes the
  /// cache; the returned list is not trimmed by this setting.
  final Duration cacheMaxAge;

  /// Maximum number of cached notifications retained, newest first.
  final int cacheMaxItems;

  /// The configured default channel.
  NotificationChannelConfig get defaultChannel {
    final channel = channelById(defaultChannelId);
    if (channel == null) {
      throw StateError('Default channel not found: $defaultChannelId');
    }
    return channel;
  }

  /// Returns the channel configured for [type], or the default channel.
  NotificationChannelConfig channelForType(String type) {
    final channelId = channelByType[type];
    if (channelId == null) {
      return defaultChannel;
    }
    return channelById(channelId) ?? defaultChannel;
  }

  /// Finds a channel by id.
  NotificationChannelConfig? channelById(String id) {
    for (final channel in channels) {
      if (channel.id == id) {
        return channel;
      }
    }
    return null;
  }

  /// Validates the configuration before the services initialize.
  ///
  /// Throws a [StateError] describing the first invalid entry.
  void validate() {
    if (androidIcon.trim().isEmpty) {
      throw StateError('androidIcon is required.');
    }
    if (schedulingEnabled) {
      final zoneName = timeZoneName;
      if (zoneName == null || zoneName.trim().isEmpty) {
        throw StateError('timeZoneName is required.');
      }
      if (!_isIanaTimeZoneName(zoneName)) {
        throw StateError(
          'timeZoneName must be an IANA name such as Africa/Cairo: '
          '$zoneName',
        );
      }
    }
    if (channels.isEmpty) {
      throw StateError('At least one notification channel is required.');
    }
    if (cacheMaxItems < 1) {
      throw StateError('Cache max items must be at least 1.');
    }
    if (cacheMaxAge.isNegative) {
      throw StateError('Cache max age must not be negative.');
    }

    final ids = <String>{};
    for (final channel in channels) {
      if (channel.id.trim().isEmpty) {
        throw StateError('Channel id is required.');
      }
      if (channel.name.trim().isEmpty) {
        throw StateError('Channel name is required for ${channel.id}.');
      }
      if (!ids.add(channel.id)) {
        throw StateError('Duplicate channel id: ${channel.id}');
      }
    }

    if (!ids.contains(defaultChannelId)) {
      throw StateError('Default channel not found: $defaultChannelId');
    }

    for (final entry in channelByType.entries) {
      if (!ids.contains(entry.value)) {
        throw StateError(
          'Notification type ${entry.key} maps to unknown channel '
          '${entry.value}.',
        );
      }
    }
  }

  @override
  List<Object?> get props => <Object?>[
    androidIcon,
    channels,
    defaultChannelId,
    timeZoneName,
    schedulingEnabled,
    channelByType,
    knownTypes,
    cacheMaxAge,
    cacheMaxItems,
  ];

  static const Set<String> _ianaRegions = <String>{
    'Africa',
    'America',
    'Antarctica',
    'Arctic',
    'Asia',
    'Atlantic',
    'Australia',
    'Brazil',
    'Canada',
    'Chile',
    'Etc',
    'Europe',
    'Indian',
    'Mexico',
    'Pacific',
    'US',
  };

  static const Set<String> _ianaAliases = <String>{
    'CET',
    'CST6CDT',
    'Cuba',
    'EET',
    'EST',
    'EST5EDT',
    'Egypt',
    'Eire',
    'GB',
    'GB-Eire',
    'GMT',
    'GMT+0',
    'GMT-0',
    'GMT0',
    'Greenwich',
    'HST',
    'Hongkong',
    'Iceland',
    'Iran',
    'Israel',
    'Jamaica',
    'Japan',
    'Kwajalein',
    'Libya',
    'MET',
    'MST',
    'MST7MDT',
    'NZ',
    'NZ-CHAT',
    'Navajo',
    'PRC',
    'PST8PDT',
    'Poland',
    'Portugal',
    'ROC',
    'ROK',
    'Singapore',
    'Turkey',
    'UCT',
    'UTC',
    'Universal',
    'W-SU',
    'WET',
    'Zulu',
  };

  /// Rejects names whose region is not part of the IANA database.
  ///
  /// The membership of the city itself is checked by the timezone database
  /// during initialization, which catches names such as Africa/Nowhere.
  static bool _isIanaTimeZoneName(String name) {
    final zone = name.trim();
    if (_ianaAliases.contains(zone)) {
      return true;
    }
    final parts = zone.split('/');
    if (parts.length < 2 || !_ianaRegions.contains(parts.first)) {
      return false;
    }
    return parts
        .skip(1)
        .every((String part) => part.isNotEmpty && !part.contains(' '));
  }
}
