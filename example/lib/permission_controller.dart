import 'package:flutter/foundation.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

/// Shared notification-permission state for the example surfaces.
///
/// One controller owns the passive status read, the explicit request,
/// the blocked-after-request flag, and the busy flag, so the home card,
/// the inbox banner, and the health tile cannot drift apart (D4-DETECT
/// in docs/internal/oem-notification-coverage-report-2026-12-10.md):
/// passive reads stay neutral, and only a `requestPermission()` result
/// of permanently denied surfaces the blocked copy and Settings path.
///
/// Example code only.
class NotificationPermissionController extends ChangeNotifier {
  /// Creates a controller over [service].
  NotificationPermissionController(this._service);

  final LocalNotificationService _service;

  /// Last known permission status, from a passive read or a request.
  NotificationPermissionStatus? status;

  /// True only when `requestPermission()` returned permanently denied.
  bool blockedAfterRequest = false;

  /// Whether a permission request is in flight.
  bool busy = false;

  /// Whether the blocked (Settings) path should be shown right now.
  bool get isBlocked =>
      blockedAfterRequest &&
      status == NotificationPermissionStatus.permanentlyDenied;

  /// Passive status read. A granted status clears the blocked flag;
  /// failures surface through [onError] when supplied, else are
  /// swallowed so best-effort banners never break the screen.
  Future<void> refresh({void Function(Object error)? onError}) async {
    try {
      final next = await _service.permissionStatus();
      status = next;
      if (next == NotificationPermissionStatus.granted) {
        blockedAfterRequest = false;
      }
      notifyListeners();
    } catch (error) {
      onError?.call(error);
    }
  }

  /// Explicit request. Returns false when the request itself failed.
  Future<bool> request() async {
    if (busy) {
      return true;
    }
    busy = true;
    notifyListeners();
    try {
      final next = await _service.requestPermission();
      status = next;
      blockedAfterRequest =
          next == NotificationPermissionStatus.permanentlyDenied;
      return true;
    } catch (_) {
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Opens system notification settings, then refreshes passively.
  /// Returns false when settings could not be opened.
  Future<bool> openSettings() async {
    try {
      final opened = await _service.openNotificationSettings();
      if (opened) {
        await refresh();
      }
      return opened;
    } catch (_) {
      return false;
    }
  }

  /// Clears the blocked flag without touching [status] (the health
  /// tile reads its status from the device snapshot, not this field).
  void clearBlocked() {
    if (blockedAfterRequest) {
      blockedAfterRequest = false;
      notifyListeners();
    }
  }
}
