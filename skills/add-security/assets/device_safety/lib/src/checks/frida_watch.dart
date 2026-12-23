import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'frida_traces.dart';

/// Looks for Frida in the app's process every [interval], for as long as
/// the app runs.
///
/// freeRASP looks for it too, and in more ways, but from time to time: a
/// Frida attached to an app already open worked on it for 20 to 30 seconds
/// before it was found. This look is a small one of the app's own, so it can
/// be often.
///
/// It runs in an isolate of its own, since a look takes longer than a
/// frame, and the UI's hears of it only when Frida is found.
class FridaWatch {
  FridaWatch() : _process = FridaTraces.ownProcess, _every = interval;

  /// One that looks in [process] instead of the app's own, for a test.
  @visibleForTesting
  FridaWatch.over(String process, {Duration every = interval})
    : _process = process,
      _every = every;

  /// The time from one look to the next.
  static const Duration interval = Duration(seconds: 2);

  final String _process;
  final Duration _every;

  ReceivePort? _found;
  Isolate? _isolate;

  /// Starts looking, at once and then every [interval], and calls
  /// [onFound] the first time Frida is there; the look ends with it.
  ///
  /// A phone that cannot start it is left to freeRASP's own check.
  Future<void> start(void Function() onFound) async {
    if (_found != null) return;
    final found = _found = ReceivePort();
    found.listen((_) {
      stop();
      onFound();
    });
    try {
      final isolate = await Isolate.spawn(_look, (
        process: _process,
        every: _every,
        found: found.sendPort,
      ));
      // Stopped, or found, before the isolate's handle came back.
      if (_found == null) return isolate.kill();
      _isolate = isolate;
    } on Object catch (error) {
      debugPrint('The look for Frida did not start: $error');
      found.close();
    }
  }

  /// Ends the look.
  @visibleForTesting
  void stop() {
    _found?.close();
    _isolate?.kill();
    _found = null;
    _isolate = null;
  }

  static void _look(
    ({String process, Duration every, SendPort found}) request,
  ) {
    final traces = FridaTraces(process: request.process);

    bool lookOnce() {
      final isFound = traces.areThere;
      if (isFound) request.found.send(null);
      return isFound;
    }

    if (lookOnce()) return;
    Timer.periodic(request.every, (timer) {
      if (lookOnce()) timer.cancel();
    });
  }
}
