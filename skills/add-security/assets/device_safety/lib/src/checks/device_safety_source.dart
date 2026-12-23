import 'device_safety_settings.dart';
import 'device_threat.dart';

/// The device's own checks, as the app needs them: started once, they say
/// what they find for as long as the app runs.
abstract class DeviceSafetySource {
  /// Starts the checks with [settings]. [onThreat] is told each thing
  /// found, when it is found, and may be told the same one again: the
  /// checks run again from time to time.
  ///
  /// [onCriticalChecked] is told once the critical checks of the first
  /// round are done, after whatever they found, and [onChecked] once the
  /// whole round is. On Android the round's end waits for the network, for
  /// close to a minute when nothing answers, and so does each thing found;
  /// the critical checks' end waits for nothing but what they found.
  ///
  /// Its answer can take seconds, and things are found before it comes.
  /// Throws when the platform cannot start them.
  Future<void> start(
    DeviceSafetySettings settings, {
    required void Function(DeviceThreat threat) onThreat,
    required void Function() onCriticalChecked,
    required void Function() onChecked,
  });
}
