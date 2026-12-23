import 'package:flutter/foundation.dart';
import 'package:freerasp/freerasp.dart';

import 'device_safety_settings.dart';
import 'device_safety_source.dart';
import 'device_threat.dart';

/// The device's checks as freeRASP runs them, in native code on both
/// platforms. It only says what it finds: what the app does about it is
/// `DeviceSafetyWatch`'s to decide.
///
/// Of everything it can find, eight things are passed on. The rest (a
/// phone with no passcode, a VPN, developer options and the like) is left
/// alone: none of it is the customer's fault or a reason to stop.
class TalsecDeviceSafetySource implements DeviceSafetySource {
  const TalsecDeviceSafetySource();

  /// A certificate hash of the right shape that no certificate has: the
  /// checks do not start on Android without one.
  static const String _noCertificate =
      'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';

  @override
  Future<void> start(
    DeviceSafetySettings settings, {
    required void Function(DeviceThreat threat) onThreat,
    required void Function() onCriticalChecked,
    required void Function() onChecked,
  }) async {
    final talsec = Talsec.instance;
    // Listening before the start: nothing found is missed.
    await talsec.attachListener(
      ThreatCallback(
        onHooks: () => onThreat(DeviceThreat.hooked),
        onDebug: () => onThreat(DeviceThreat.debugged),
        onPrivilegedAccess: () => onThreat(DeviceThreat.rooted),
        onSimulator: () => onThreat(DeviceThreat.emulator),
        onDeviceBinding: () => onThreat(DeviceThreat.copied),
        // Google Play, Huawei AppGallery, the App Store and TestFlight are
        // the stores it knows without being told of more.
        onUnofficialStore: () => onThreat(DeviceThreat.sideloaded),
        // Android only: there is no such check on an iPhone.
        onObfuscationIssues: () => onThreat(DeviceThreat.unobfuscated),
        // Without the certificate the Android app is signed with, every
        // build looks modified.
        onAppIntegrity:
            _tellsModifiedApp(settings)
                ? () => onThreat(DeviceThreat.modified)
                : null,
      ),
    );
    // The round is the fast checks, not the critical ones: copied data on
    // Android, and the simulator on an iPhone, are reported after the
    // critical checks are over, and before the fast ones are.
    await talsec.attachExecutionStateListener(
      RaspExecutionStateCallback(
        onCriticalChecksFinished: onCriticalChecked,
        onFastChecksFinished: onChecked,
      ),
    );
    await talsec.start(_configOf(settings));
  }

  bool _tellsModifiedApp(DeviceSafetySettings settings) =>
      defaultTargetPlatform != TargetPlatform.android ||
      settings.knowsAndroidSigner;

  TalsecConfig _configOf(DeviceSafetySettings settings) => _SentWhole(
    TalsecConfig(
      watcherMail: settings.reportsMail,
      // Every check, in a build made to try them too: a debugger and a
      // build signed by someone else are looked for only so.
      isProd: true,
      // A tool that keeps what is found from reaching the app gets an app
      // that closes instead. Android only: freeRASP has no such switch on
      // iOS.
      killOnBypass: true,
      androidConfig: AndroidConfig(
        packageName: settings.androidId,
        certificateHashes:
            settings.knowsAndroidSigner
                ? settings.androidCertificateHashes
                : const [_noCertificate],
      ),
      iosConfig: IOSConfig(
        appBundleIds: [settings.iosId],
        appTeamId: settings.iosTeamId,
      ),
    ),
  );
}

/// freeRASP's settings, sent to its native side whole.
///
/// freeRASP 9.2.1 has the kill switch (`TalsecConfig.killOnBypass`) but
/// leaves it out of what it sends to the native side: its generated
/// `toJson` is older than the switch, and Android reads it as off. This one
/// sends it.
class _SentWhole extends TalsecConfig {
  _SentWhole(TalsecConfig config)
    : super(
        watcherMail: config.watcherMail,
        isProd: config.isProd,
        killOnBypass: config.killOnBypass,
        androidConfig: config.androidConfig,
        iosConfig: config.iosConfig,
      );

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'killOnBypass': killOnBypass,
  };
}
