import 'dart:async';

/// Proposed foreground poll interval (J-P1-20 agreed position).
///
/// These four values are proposed defaults pending senior approval of the
/// exact interval. They live here, in the example app - not in the kit -
/// so a value change never touches the trigger logic or the kit API.
const Duration kInboxPollInterval = Duration(seconds: 60);

/// Proposed interval after repeated pull failures.
const Duration kInboxBackoffInterval = Duration(minutes: 5);

/// Consecutive failures before the backoff interval applies.
const int kInboxBackoffFailureThreshold = 3;

/// Proposed ceiling the effective poll interval never grows beyond.
const Duration kInboxMaxPollInterval = Duration(minutes: 5);

/// One inbox pull. Returns true when the sync succeeded; a throw counts
/// as a failure. The demo app wires this to the existing cubit load.
typedef InboxPull = Future<bool> Function();

/// Pulls the inbox on foreground entry and then periodically while the
/// app stays foregrounded.
///
/// Behaviour: an immediate pull on [handleForeground], then one pull per
/// [currentInterval]. After the configured consecutive-failure threshold
/// the interval backs off to the configured backoff interval (capped at
/// the configured ceiling); any success resets the interval to the
/// configured poll interval. [handleBackground] cancels the timer entirely - no
/// polling in background. Repeated foreground entries cancel the pending
/// timer first, so timers never stack up. The pull itself only refreshes
/// the inbox through the existing load path; it never fires OEM
/// deep-link attempts. Example code only.
class InboxPullTrigger {
  /// Creates a trigger. All timings default to the proposed constants
  /// above and can be overridden without touching this logic.
  InboxPullTrigger({
    required this._pull,
    this._pollInterval = kInboxPollInterval,
    this._backoffInterval = kInboxBackoffInterval,
    this._backoffFailureThreshold = kInboxBackoffFailureThreshold,
    this._maxPollInterval = kInboxMaxPollInterval,
  });

  final InboxPull _pull;
  final Duration _pollInterval;
  final Duration _backoffInterval;
  final int _backoffFailureThreshold;
  final Duration _maxPollInterval;

  Timer? _timer;
  int _generation = 0;
  int _consecutiveFailures = 0;
  bool _running = false;
  bool _disposed = false;

  /// Consecutive failed pulls since the last success.
  int get consecutiveFailures => _consecutiveFailures;

  /// Whether the trigger is foregrounded and scheduling pulls.
  bool get isActive => _running && !_disposed;

  /// Whether a pull timer is currently pending.
  bool get hasPendingTimer => _timer?.isActive ?? false;

  /// Interval until the next pull (or the backing-off interval).
  Duration get currentInterval {
    final desired = _consecutiveFailures >= _backoffFailureThreshold
        ? _backoffInterval
        : _pollInterval;
    return desired > _maxPollInterval ? _maxPollInterval : desired;
  }

  /// App-open / foreground-resume entry point: pull now, then schedule.
  void handleForeground() {
    if (_disposed) {
      return;
    }
    _running = true;
    _timer?.cancel();
    _timer = null;
    unawaited(_pullAndSchedule(++_generation));
  }

  /// Background entry point: stop entirely until the next foreground.
  void handleBackground() {
    _generation++;
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Cancels any pending pull. The trigger cannot be reused afterwards.
  void dispose() {
    _disposed = true;
    handleBackground();
  }

  Future<void> _pullAndSchedule(int generation) async {
    var succeeded = false;
    try {
      succeeded = await _pull();
    } catch (_) {
      succeeded = false;
    }
    if (generation != _generation || _disposed || !_running) {
      return;
    }
    _consecutiveFailures = succeeded ? 0 : _consecutiveFailures + 1;
    _timer = Timer(currentInterval, () {
      if (generation == _generation && _running && !_disposed) {
        unawaited(_pullAndSchedule(generation));
      }
    });
  }
}
