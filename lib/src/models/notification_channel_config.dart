import 'package:equatable/equatable.dart';

/// Importance used when creating an Android notification channel.
enum NotificationImportance { min, low, defaultImportance, high, max }

/// How much notification content may appear on the lock screen.
///
/// Mirrors Android notification visibility. The safe default is
/// [private]: the lock shade shows that a notification arrived without
/// revealing its content. Hosts that need the full title and body on the
/// lock screen opt in explicitly with [public].
enum NotificationLockScreenVisibility {
  /// Full title and body may appear on the lock screen.
  public,

  /// The lock shade shows a redacted summary, not the content.
  private,

  /// Nothing about the notification appears on the lock screen.
  secret,
}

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
    this.visibility = NotificationLockScreenVisibility.private,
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

  /// How much content may appear on the lock screen for this channel.
  final NotificationLockScreenVisibility visibility;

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
    visibility,
  ];
}
