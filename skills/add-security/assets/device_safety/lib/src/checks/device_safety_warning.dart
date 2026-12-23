import 'package:flutter/foundation.dart';

/// Whether the customer is owed the warning that this phone is rooted or
/// jailbroken: once for each run of the app, on the first screen that can
/// show it.
///
/// Apart from `DeviceSafetyGate`, so the router is not told of it: it
/// speaks once, when the checks find the phone rooted, to the screens that
/// show the warning.
class DeviceSafetyWarning extends ChangeNotifier {
  DeviceSafetyWarning();

  bool _isRaised = false;
  bool _isShown = false;

  /// The phone was found rooted and the customer has not been told yet in
  /// this run.
  bool get isOwed => _isRaised && !_isShown;

  /// The checks found the phone rooted or jailbroken. They say so more than
  /// once; only the first is news.
  void raise() {
    if (_isRaised) return;
    _isRaised = true;
    notifyListeners();
  }

  /// The warning opened: the customer has been told for this run.
  void markShown() => _isShown = true;
}
