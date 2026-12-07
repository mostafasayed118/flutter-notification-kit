import 'package:equatable/equatable.dart';

/// Importance used when creating an Android notification channel.
enum NotificationImportance { min, low, defaultImportance, high, max }

/// Configuration for one Android notification channel and its iOS sounds.
class NotificationChannelConfig extends Equatable {
  /// Creates a channel configuration.
  const NotificationChannelConfig({
    required this.id,
    required this.name,
    this.description = '',
    this.soundName,
    this.importance = NotificationImportance.defaultImportance,
    this.playSound = true,
    this.enableVibration = true,
    this.showBadge = true,
  });

  /// Android channel id. Keep it stable across releases.
  final String id;

  /// User visible channel name.
  final String name;

  /// User visible channel description.
  final String description;

  /// Sound resource name without an extension.
  ///
  /// Android reads it from `res/raw`, iOS from the application bundle.
  final String? soundName;

  /// Android channel importance.
  final NotificationImportance importance;

  /// Whether the channel plays a sound.
  final bool playSound;

  /// Whether the channel enables vibration.
  final bool enableVibration;

  /// Whether the notification may update the app badge.
  final bool showBadge;

  @override
  List<Object?> get props => <Object?>[
    id,
    name,
    description,
    soundName,
    importance,
    playSound,
    enableVibration,
    showBadge,
  ];
}
