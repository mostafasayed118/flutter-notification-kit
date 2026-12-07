/// Result of checking or requesting the notification permission.
enum NotificationPermissionStatus {
  /// Notifications are allowed.
  granted,

  /// The user denied the request but can be asked again.
  denied,

  /// The user denied the request permanently; open app settings instead.
  permanentlyDenied;

  /// Whether notifications are allowed.
  bool get isGranted => this == NotificationPermissionStatus.granted;
}
