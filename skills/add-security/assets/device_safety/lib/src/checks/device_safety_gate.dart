import 'dart:async';

import 'package:flutter/foundation.dart';

import 'device_threat.dart';

/// Whether the device's checks stopped the app, and whether the launch may
/// go past them.
///
/// A [ChangeNotifier] so it can be part of `GoRouter.refreshListenable`: it
/// speaks once, when the checks find something the app stops for, and the
/// guard (`withDeviceSafety`) then holds every location on the screen that
/// says so. Nothing opens it again in this run: a tool that was in the app
/// once is not trusted to have left.
///
/// The splash waits for [settled] before it sends the launch anywhere, and
/// a launch by a link waits there too (`withDeviceChecks`), so no screen past
/// it shows before the checks have had their say.
class DeviceSafetyGate extends ChangeNotifier {
  DeviceSafetyGate();

  DeviceThreat? _stoppedBy;
  Duration? _closesAfter;
  bool _awaitsChecks = false;
  bool _isChecked = false;
  final Completer<void> _settled = Completer<void>();

  /// What the app stopped for; null while it runs.
  DeviceThreat? get stoppedBy => _stoppedBy;

  bool get isStopped => _stoppedBy != null;

  /// How long the blocked screen shows before the app closes itself; null
  /// while the app runs.
  Duration? get closesAfter => _closesAfter;

  /// Whether the launch may go past the splash: the checks do not run in
  /// this run, or they have had their say, or they stopped the app.
  bool get isSettled => !_awaitsChecks || _isChecked || isStopped;

  /// Completes once [isSettled]; at once in a run without the checks.
  Future<void> get settled => isSettled ? Future.value() : _settled.future;

  /// The checks were started for this run: the launch waits for them.
  void expectChecks() => _awaitsChecks = true;

  /// The checks have had their say: their first round is done, or as much
  /// of it as a launch waits for (`DeviceSafetyWatch`). What they find after
  /// it still stops the app.
  void markChecked() {
    _isChecked = true;
    _settle();
  }

  /// The checks found [threat], one this build stops for. The first one
  /// found stays the reason the screen gives, whatever is found after it.
  /// The screen shows for [closesAfter], the threat's own time when not
  /// given.
  void stop(DeviceThreat threat, {Duration? closesAfter}) {
    if (_stoppedBy != null) return;
    _stoppedBy = threat;
    _closesAfter = closesAfter ?? threat.closesAppAfter;
    _settle();
    notifyListeners();
  }

  void _settle() {
    if (!_settled.isCompleted) _settled.complete();
  }
}
