import 'dart:async';

/// Timers on the frame clock: while it is held, every `Timer` the app makes
/// (a cursor's blink, a `Future.delayed`, a scrollbar's fade, a debounce)
/// waits for clock time, not wall time, and fires in deadline order when
/// the clock is stepped past it. Released, the ones still waiting are handed
/// to real timers for what is left of them.
///
/// Only timers made inside the zone [ClockTimers.zone] builds are caught,
/// which is why the app is started inside it ([FrameClock.run]).
class ClockTimers {
  /// The clock's time now: the last frame's time, or a timer's deadline
  /// while that timer fires.
  Duration get now => _now;
  Duration _now = Duration.zero;

  /// Whether new timers go on the clock (true) or are real (false).
  bool get capturing => _capturing;
  bool _capturing = false;

  final _waiting = <_ClockTimer>[];
  int _made = 0;

  /// How many timers have fired on the clock so far.
  int get fired => _fired;
  int _fired = 0;

  /// How many timers are waiting on the clock.
  int get waiting => _waiting.length;

  /// The zone the app runs in: its timers come to this queue while
  /// [capturing].
  ZoneSpecification get zone => ZoneSpecification(
    createTimer: (self, parent, zone, duration, callback) {
      if (!_capturing) return parent.createTimer(zone, duration, callback);
      return _add(duration, once: callback);
    },
    createPeriodicTimer: (self, parent, zone, period, callback) {
      if (!_capturing) {
        return parent.createPeriodicTimer(zone, period, callback);
      }
      return _add(period, periodic: callback);
    },
  );

  /// Starts putting new timers on the clock, at time zero.
  void capture() {
    _capturing = true;
    _now = Duration.zero;
  }

  /// Stops: new timers are real, and those still waiting become real ones
  /// for the time they had left.
  void release() {
    _capturing = false;
    for (final t in List.of(_waiting)) {
      t._goReal(t._deadline - _now);
    }
    _waiting.clear();
  }

  _ClockTimer _add(
    Duration d, {
    void Function()? once,
    void Function(Timer)? periodic,
  }) {
    final t = _ClockTimer(
      this,
      _now + (d.isNegative ? Duration.zero : d),
      d,
      once,
      periodic,
      _made++,
    );
    _waiting.add(t);
    return t;
  }

  _ClockTimer? _nextDue(Duration t) {
    _ClockTimer? best;
    for (final x in _waiting) {
      if (x._deadline > t) continue;
      if (best == null ||
          x._deadline < best._deadline ||
          (x._deadline == best._deadline && x._order < best._order)) {
        best = x;
      }
    }
    return best;
  }

  /// Fires every timer due by [t], earliest first (made first, on a tie),
  /// each at its own deadline, letting the microtasks it queued run before
  /// the next, as Dart's event loop would. Timers they make that are due by
  /// [t] fire too. [between] is a real pause that drains microtasks.
  Future<void> fireDue(Duration t, Future<void> Function() between) async {
    for (var guard = 0; guard < 100000; guard++) {
      final next = _nextDue(t);
      if (next == null) break;
      _now = next._deadline;
      _fired++;
      if (next._periodic != null) {
        next._tick++;
        // A zero period would never let time move; Dart treats it as 1 ms.
        final p = next._period > Duration.zero
            ? next._period
            : const Duration(milliseconds: 1);
        next._deadline += p;
        next._order = _made++;
        next._periodic(next);
      } else {
        _waiting.remove(next);
        next._active = false;
        next._once!();
      }
      await between();
    }
    _now = t;
  }
}

class _ClockTimer implements Timer {
  _ClockTimer(
    this._owner,
    this._deadline,
    this._period,
    this._once,
    this._periodic,
    this._order,
  );

  final ClockTimers _owner;
  Duration _deadline;
  final Duration _period;
  final void Function()? _once;
  final void Function(Timer)? _periodic;
  int _order;
  int _tick = 0;
  bool _active = true;
  Timer? _real;

  /// Hands the timer to a real one, [left] from now.
  void _goReal(Duration left) {
    final wait = left.isNegative ? Duration.zero : left;
    if (_periodic == null) {
      // The callback is already bound to the app's zone.
      _real = Zone.root.createTimer(wait, () {
        _active = false;
        _once!();
      });
      return;
    }
    _real = Zone.root.createTimer(wait, () {
      if (!_active) return;
      _tick++;
      _periodic(this);
      if (!_active) return;
      _real = Zone.root.createPeriodicTimer(_period, (_) {
        _tick++;
        _periodic(this);
      });
    });
  }

  @override
  bool get isActive => _real?.isActive ?? _active;

  @override
  int get tick => _tick;

  @override
  void cancel() {
    _active = false;
    _real?.cancel();
    _owner._waiting.remove(this);
  }
}
