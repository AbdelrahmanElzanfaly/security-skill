import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app_exit.dart';
import 'audit_log.dart';
import 'device_safety_gate.dart';
import 'device_safety_settings.dart';
import 'device_safety_source.dart';
import 'device_safety_warning.dart';
import 'device_threat.dart';
import 'frida_watch.dart';

/// Starts the device's checks for this run and decides what each thing
/// found does, as the build's settings say (`DeviceSafetySettings.stopsFor`):
/// the app stops (`DeviceSafetyGate`), or the customer is warned of a rooted
/// or jailbroken phone (`DeviceSafetyWarning`), or nothing happens.
///
/// On Android the app also looks for Frida itself, more often than the
/// checks do ([FridaWatch]); what that finds is a hooking tool like any
/// other.
///
/// The launch waits for the checks' first round, but not for a network that
/// does not answer: on Android the round's end waits for one, on a safe
/// phone too. Once the critical checks are done the launch gives the rest of
/// the round [roundGrace], then goes on, and what the rest finds stops the
/// app when it is found.
///
/// It fails closed: checks that cannot start, whose critical checks are not
/// done within [checkBudget], or whose round is not done within
/// [roundBudget], stop the app as [DeviceThreat.unchecked]. Cutting the
/// network is no way past them: what the critical checks find is told before
/// their end, so either it is told in time or their end is not.
///
/// `main()` starts it once, before the first screen. A run that never
/// starts it (a build with the checks off, a test that opens the app
/// without `main()`) is stopped by nothing.
class DeviceSafetyWatch {
  DeviceSafetyWatch(
    this._source,
    this._fridaWatch,
    this._gate,
    this._warning,
    this._appExit,
  );

  final DeviceSafetySource _source;
  final FridaWatch _fridaWatch;
  final DeviceSafetyGate _gate;
  final DeviceSafetyWarning _warning;
  final AppExit _appExit;

  /// How long the critical checks may take while the app is in front before
  /// the app stops. They took 3 to 6 seconds on an Android emulator and an
  /// iPhone simulator; the rest is room for a slow
  /// phone.
  @visibleForTesting
  static Duration checkBudget = const Duration(seconds: 15);

  /// How long a launch waits, once the critical checks are done, for the
  /// rest of the round, which took under 2 seconds on a good network.
  @visibleForTesting
  static Duration roundGrace = const Duration(seconds: 5);

  /// How long the whole round may take while the app is in front before the
  /// app stops. With no answer from the network, and one thing found that the
  /// app lets be, it took under 2 minutes: a round still out by now is not
  /// waiting for a weak network.
  @visibleForTesting
  static Duration roundBudget = const Duration(minutes: 3);

  bool _isStarted = false;
  bool _isCriticalDone = false;
  Timer? _clock;
  Timer? _grace;
  int _secondsInFront = 0;

  /// Starts the checks when [settings] turn them on, and returns at once.
  ///
  /// The launch does not wait here: the splash waits for the checks
  /// (`DeviceSafetyGate.settled`), which come over the first seconds of a
  /// run, while the rest is made ready. On iOS the platform answers the
  /// start itself only once most of the checks are done. Whatever is found
  /// later, as the checks repeat, still stops the app or raises the warning
  /// when it is found, wherever the app is by then.
  ///
  /// Throws a [StateError] when they are on and the build lacks what they
  /// need: such a build must not reach a customer looking as if it were
  /// protected.
  void start(DeviceSafetySettings settings) {
    if (!settings.isOn || _isStarted) return;
    final problem = settings.problemOn(defaultTargetPlatform);
    if (problem != null) {
      throw StateError('The device checks are on, but $problem.');
    }

    _isStarted = true;
    _gate.expectChecks();
    _countTimeInFront();
    unawaited(_run(settings));
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(
        _fridaWatch.start(() => _onThreat(settings, DeviceThreat.hooked)),
      );
    }
  }

  Future<void> _run(DeviceSafetySettings settings) async {
    try {
      await _source.start(
        settings,
        onThreat: (threat) => _onThreat(settings, threat),
        onCriticalChecked: _onCriticalChecked,
        onChecked: _onChecked,
      );
    } on Object catch (error) {
      debugPrint('Device checks did not start: $error');
      _stopUnchecked();
    }
  }

  void _onCriticalChecked() {
    if (_isCriticalDone) return;
    _isCriticalDone = true;
    _grace = Timer(roundGrace, _gate.markChecked);
  }

  void _onChecked() {
    _isCriticalDone = true;
    _clock?.cancel();
    _grace?.cancel();
    _gate.markChecked();
  }

  void _stopUnchecked() {
    _clock?.cancel();
    _grace?.cancel();
    _gate.stop(DeviceThreat.unchecked);
  }

  void _onThreat(DeviceSafetySettings settings, DeviceThreat threat) {
    if (settings.stopsFor(threat)) {
      final closesAfter = settings.closesAppAfter(threat);
      _closeSooner(closesAfter);
      _gate.stop(threat, closesAfter: closesAfter);
      if (settings.isAudit) _tellAudit(threat);
    } else if (threat == DeviceThreat.rooted) {
      _warning.raise();
    }
  }

  /// The blocked screen closes the app after the time its own reason gives.
  /// Something found later that leaves less time brings that close forward:
  /// a hooking tool attached while the screen says the phone is rooted does
  /// not get the rest of those 10 seconds.
  void _closeSooner(Duration closesAfter) {
    final onScreen = _gate.closesAfter;
    if (onScreen != null && closesAfter < onScreen) _appExit.after(closesAfter);
  }

  /// Writes the line aegis's probe reads in the device's log: what the app
  /// stopped for. Said again each time it is found again, since the probe
  /// reads only what comes after it made the phone unsafe.
  void _tellAudit(DeviceThreat threat) {
    final check = threat.auditName;
    if (check != null) debugPrint('$auditLogTag $check blocked');
  }

  /// Counts the seconds the app is in front until the first round is done,
  /// and stops the app once they reach [checkBudget] with the critical
  /// checks still out, or [roundBudget] with the rest: a customer who leaves
  /// the app in its first seconds is not stopped for the time they were
  /// away.
  void _countTimeInFront() {
    _clock = Timer.periodic(const Duration(seconds: 1), (clock) {
      if (_gate.isStopped) {
        clock.cancel();
        return;
      }
      if (!_isInFront) return;
      _secondsInFront++;
      final budget = _isCriticalDone ? roundBudget : checkBudget;
      if (_secondsInFront >= budget.inSeconds) _stopUnchecked();
    });
  }

  bool get _isInFront {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }
}
