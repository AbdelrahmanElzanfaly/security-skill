import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import 'device_threat.dart';

/// What the device's checks are started with in this build, and what the
/// app does about what they find.
///
/// The app says who it is and which builds the checks run in
/// ([DeviceSafetySettings.ofBuild]); `--dart-define=DEVICE_SECURITY=true`
/// turns them on in any other build. The rest is given by the build, each as
/// a `--dart-define` of its own (this package's README lists them): none of
/// it is kept in the source.
///
/// `--dart-define=DEVICE_SECURITY_AUDIT=true` makes an audit build of it
/// ([isAudit]), for a security audit of the checks. No build anybody else
/// gets has it.
class DeviceSafetySettings extends Equatable {
  const DeviceSafetySettings({
    required this.isOn,
    required this.androidId,
    required this.iosId,
    this.stopsOnUnsafeDevice = false,
    this.isAudit = false,
    this.reportsMail = '',
    this.iosTeamId = '',
    this.androidCertificateHashes = const [],
  });

  /// The settings of this build: what the app says of itself, and what the
  /// build was given.
  ///
  /// [isProd] is the build customers get, the one that stops on an unsafe
  /// phone ([stopsOnUnsafeDevice]). [isOnByDefault] runs the checks without
  /// being told to; by default they run in [isProd].
  ///
  /// The values after them are read from the build, and are parameters only
  /// so that tests can give their own.
  factory DeviceSafetySettings.ofBuild({
    required String androidId,
    required String iosId,
    required bool isProd,
    bool? isOnByDefault,
    bool isTurnedOn = const bool.fromEnvironment('DEVICE_SECURITY'),
    bool isAudit = const bool.fromEnvironment('DEVICE_SECURITY_AUDIT'),
    String reportsMail = const String.fromEnvironment('DEVICE_SECURITY_MAIL'),
    String iosTeamId = const String.fromEnvironment('DEVICE_SECURITY_IOS_TEAM'),
    String androidCertificates = const String.fromEnvironment(
      'DEVICE_SECURITY_ANDROID_CERTS',
    ),
  }) => DeviceSafetySettings(
    isOn: (isOnByDefault ?? isProd) || isTurnedOn,
    androidId: androidId,
    iosId: iosId,
    stopsOnUnsafeDevice: isProd,
    isAudit: isAudit,
    reportsMail: reportsMail.trim(),
    iosTeamId: iosTeamId.trim(),
    androidCertificateHashes: [
      for (final hash in androidCertificates.split(','))
        if (hash.trim().isNotEmpty) hash.trim(),
    ],
  );

  /// Whether the checks run in this build.
  final bool isOn;

  /// The app's identifier on Android (`applicationId`). An app under another
  /// is a modified one.
  final String androidId;

  /// The app's identifier on iOS (the bundle id), as [androidId].
  final String iosId;

  /// Whether a rooted or jailbroken phone, an emulator, and an app that
  /// did not come from a store stop the app: so in the prod flavor, the one
  /// customers get. In any other build a rooted phone is warned of and the
  /// other two are let be, so testers and developers can still
  /// use theirs, and builds handed to them outside the stores.
  final bool stopsOnUnsafeDevice;

  /// Whether this build is made for a security audit. It stops on a rooted
  /// phone, as the prod flavor does, but still runs on an emulator, where
  /// the audit is done; and it says in the device's log what it stopped for
  /// (`DeviceThreat.auditName`), so the audit knows the reason and not only
  /// that the app closed.
  final bool isAudit;

  /// Whether the app stops for [threat] in this build, for the rest of the
  /// run.
  ///
  /// A hooked, modified or debugged app always stops, and so do data
  /// copied from another phone and a build that is not obfuscated, and a
  /// run whose checks did not finish: the checks fail closed. A rooted
  /// phone, an emulator and an app from outside the stores stop it as
  /// [stopsOnUnsafeDevice] says, and a rooted phone in an audit build too.
  bool stopsFor(DeviceThreat threat) => switch (threat) {
    DeviceThreat.hooked ||
    DeviceThreat.modified ||
    DeviceThreat.debugged ||
    DeviceThreat.copied ||
    DeviceThreat.unobfuscated ||
    DeviceThreat.unchecked => true,
    DeviceThreat.rooted => stopsOnUnsafeDevice || isAudit,
    DeviceThreat.emulator || DeviceThreat.sideloaded => stopsOnUnsafeDevice,
  };

  /// How long the blocked screen shows for [threat] before the app closes
  /// itself: the threat's own time, except on a rooted phone in an audit
  /// build. The audit attaches Frida on that same phone, some 15 seconds
  /// into the run, and an app that had closed for the root by then would
  /// look like one that had noticed Frida.
  Duration closesAppAfter(DeviceThreat threat) =>
      isAudit && threat == DeviceThreat.rooted
          ? const Duration(minutes: 1)
          : threat.closesAppAfter;

  /// The address the checks' maker sends its security reports to. The
  /// checks do not start without one.
  final String reportsMail;

  /// The Apple team that signs the app; needed on iOS, where a build
  /// signed by another team is a modified app.
  final String iosTeamId;

  /// The SHA-256 of each certificate the Android app may be signed with,
  /// in Base64. With none, the checks cannot tell a build signed by someone
  /// else, and Android's answer about a modified app is not acted on.
  final List<String> androidCertificateHashes;

  /// Whether a modified app can be told on Android.
  bool get knowsAndroidSigner => androidCertificateHashes.isNotEmpty;

  /// What is wrong with a build with the checks on, on [platform], named by
  /// the `--dart-define` at fault: one it lacks, or one it must not have;
  /// null when nothing is.
  String? problemOn(TargetPlatform platform) {
    if (!isOn) return null;
    if (isAudit && stopsOnUnsafeDevice) {
      return 'DEVICE_SECURITY_AUDIT is set in the prod flavor, which is no '
          'audit build';
    }
    if (reportsMail.isEmpty) return 'DEVICE_SECURITY_MAIL is not set';
    if (!_mail.hasMatch(reportsMail)) {
      return 'DEVICE_SECURITY_MAIL holds "$reportsMail", which is not an '
          'e-mail address';
    }
    if (platform == TargetPlatform.android && androidId.isEmpty) {
      return 'the app gives no androidId';
    }
    if (platform == TargetPlatform.iOS && iosId.isEmpty) {
      return 'the app gives no iosId';
    }
    if (platform == TargetPlatform.iOS && iosTeamId.isEmpty) {
      return 'DEVICE_SECURITY_IOS_TEAM is not set';
    }
    for (final hash in androidCertificateHashes) {
      if (!_isSha256(hash)) {
        return 'DEVICE_SECURITY_ANDROID_CERTS holds "$hash", which is not '
            'a SHA-256 in Base64';
      }
    }
    return null;
  }

  /// An address's shape, as the publish pipeline checks it: something, an
  /// `@`, and a domain with a dot.
  static final RegExp _mail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static bool _isSha256(String hash) {
    try {
      return base64.decode(hash).length == 32;
    } on FormatException {
      return false;
    }
  }

  @override
  List<Object?> get props => [
    isOn,
    androidId,
    iosId,
    stopsOnUnsafeDevice,
    isAudit,
    reportsMail,
    iosTeamId,
    androidCertificateHashes,
  ];
}
