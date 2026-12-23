import 'dart:async';

import '../checks/app_exit.dart';
import '../checks/device_safety_settings.dart';
import '../checks/device_safety_source.dart';
import '../checks/device_threat.dart';
import '../checks/frida_watch.dart';

/// Settings with the checks on and everything they need.
const deviceSafetyOn = DeviceSafetySettings(
  isOn: true,
  androidId: 'test.app',
  iosId: 'test.app',
  reportsMail: 'security@app.test',
  iosTeamId: 'TEAM123456',
);

/// The same, as the prod flavor has them: a rooted phone and an emulator
/// stop the app too.
const deviceSafetyStrict = DeviceSafetySettings(
  isOn: true,
  androidId: 'test.app',
  iosId: 'test.app',
  stopsOnUnsafeDevice: true,
  reportsMail: 'security@app.test',
  iosTeamId: 'TEAM123456',
);

/// The same, as an audit build has them.
const deviceSafetyAudit = DeviceSafetySettings(
  isOn: true,
  androidId: 'test.app',
  iosId: 'test.app',
  isAudit: true,
  reportsMail: 'security@app.test',
  iosTeamId: 'TEAM123456',
);

/// The device's checks, without the platform: remembers what it was
/// started with, and finds what the test tells it to.
class DeviceSafetySourceFake implements DeviceSafetySource {
  int starts = 0;
  DeviceSafetySettings? startedWith;

  /// Thrown by [start], when set: the platform could not start the checks.
  Object? startFailure;

  /// Holds [start]'s answer until it completes, when set.
  Completer<void>? startHold;

  void Function(DeviceThreat threat)? _onThreat;
  void Function()? _onCriticalChecked;
  void Function()? _onChecked;

  @override
  Future<void> start(
    DeviceSafetySettings settings, {
    required void Function(DeviceThreat threat) onThreat,
    required void Function() onCriticalChecked,
    required void Function() onChecked,
  }) async {
    starts++;
    startedWith = settings;
    _onThreat = onThreat;
    _onCriticalChecked = onCriticalChecked;
    _onChecked = onChecked;
    final failure = startFailure;
    if (failure != null) throw failure;
    await startHold?.future;
  }

  /// The checks find [threat].
  void find(DeviceThreat threat) => _onThreat!(threat);

  /// The critical checks of the first round are done, the rest still out.
  void finishCriticalChecks() => _onCriticalChecked!();

  /// The checks' first round is done.
  void finishFirstRound() => _onChecked!();
}

/// The app's own look for Frida, without the isolate: finds it when the
/// test says so.
class FridaWatchFake implements FridaWatch {
  int starts = 0;
  void Function()? _onFound;

  @override
  Future<void> start(void Function() onFound) async {
    starts++;
    _onFound = onFound;
  }

  /// Frida is there.
  void find() => _onFound!();

  @override
  void stop() {}
}

/// The app's own exit, without ending anything: remembers each close the
/// app asked for and after how long. A test that opens the blocked screen
/// registers it, so the screen's close does not end the test.
class AppExitFake implements AppExit {
  final List<Duration> requests = [];

  /// The shortest delay asked for. The app closes at the earliest of the
  /// times, which is this one while they are asked for close together.
  Duration? get closesAfter =>
      requests.isEmpty
          ? null
          : requests.reduce((one, other) => one < other ? one : other);

  @override
  void after(Duration delay) => requests.add(delay);
}
