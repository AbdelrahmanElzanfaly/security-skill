import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Ends the app's own process, as if the customer had closed it.
///
/// The blocked screen asks for it ([DeviceThreat.closesAppAfter]): a run
/// the device's checks stopped has nothing left to do, and whatever was
/// working on it (a hooking tool attached to the process, a debugger) goes
/// with the process. Android records it as the app's own exit
/// (`ApplicationExitInfo.REASON_EXIT_SELF`), which is how a security audit
/// tells that the app reacted.
class AppExit {
  AppExit() : _end = exit;

  /// One that ends the run with [end] instead of the process, for a test.
  @visibleForTesting
  AppExit.ending(void Function(int code) end) : _end = end;

  final void Function(int code) _end;
  final List<Timer> _closings = [];

  /// Closes the app [delay] from now. Asked for more than once, the app
  /// closes at the earliest of the times: what is found while the blocked
  /// screen is up can bring the close forward and never puts it off.
  void after(Duration delay) => _closings.add(Timer(delay, _close));

  void _close() {
    for (final closing in _closings) {
      closing.cancel();
    }
    _end(0);
  }
}
