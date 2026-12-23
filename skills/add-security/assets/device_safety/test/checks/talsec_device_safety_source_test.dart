import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';
import 'package:device_safety/testing.dart';

/// The codes freeRASP's native side sends for what it finds.
const _hooks = 209533833;
const _debugger = 1268968002;
const _appIntegrity = 1115787534;
const _privilegedAccess = 44506749;
const _simulator = 477190884;
const _unofficialStore = 629780916;
const _deviceBinding = 1806586319;
const _obfuscationIssues = 1001443554;
const _passcode = 1293399086;
const _developerMode = 45291047;
const _adbEnabled = 379769839;
const _systemVpn = 659382561;

/// The codes it sends as the rounds of checks end.
const _criticalChecksFinished = 614702;
const _fastChecksFinished = 187429;
const _postponedChecksFinished = 952318;

/// A certificate's SHA-256, in Base64.
const _hash = 'yv66vgAAADQAyv66vgAAADQAyv66vgAAADQAyv66vgA=';

/// The app's identifier.
const _id = 'test.app';

/// freeRASP's plugin runs as it is, over a stand-in for its native side:
/// what the app starts it with, and what the app makes of its codes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const methods = MethodChannel('talsec.app/freerasp/methods');
  const events = EventChannel('talsec.app/freerasp/events');
  const rounds = EventChannel('talsec.app/freerasp/execution_state');

  late List<MethodCall> calls;
  MockStreamHandlerEventSink? threats;
  MockStreamHandlerEventSink? roundEnds;

  late List<DeviceThreat> found;
  late int criticalDone;
  late int roundsDone;

  setUp(() {
    calls = [];
    found = [];
    criticalDone = 0;
    roundsDone = 0;
    threats = null;
    roundEnds = null;
    messenger
      ..setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        return null;
      })
      ..setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (_, sink) => threats = sink),
      )
      ..setMockStreamHandler(
        rounds,
        MockStreamHandler.inline(onListen: (_, sink) => roundEnds = sink),
      );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger
      ..setMockMethodCallHandler(methods, null)
      ..setMockStreamHandler(events, null)
      ..setMockStreamHandler(rounds, null);
  });

  Future<void> start(DeviceSafetySettings settings) async {
    await const TalsecDeviceSafetySource().start(
      settings,
      onThreat: found.add,
      onCriticalChecked: () => criticalDone++,
      onChecked: () => roundsDone++,
    );
    // The plugin's listeners reach its native side.
    await pumpEventQueue();
  }

  Future<void> nativeFinds(int code) async {
    threats!.success(code);
    await pumpEventQueue();
  }

  Future<void> nativeEnds(int round) async {
    roundEnds!.success(round);
    await pumpEventQueue();
  }

  /// What the plugin was started with, as its native side reads it.
  Map<String, dynamic> startedWith() {
    final start = calls.singleWhere((call) => call.method == 'start');
    final arguments = start.arguments as Map<Object?, Object?>;
    return jsonDecode(arguments['config']! as String) as Map<String, dynamic>;
  }

  group('what the checks are started with', () {
    test('the address for the reports, every check on, and the app\'s '
        'identifier on both platforms', () async {
      await start(deviceSafetyOn);

      final config = startedWith();
      expect(config['watcherMail'], 'security@app.test');
      expect(config['isProd'], isTrue);
      // A tool that keeps the finds from the app gets an app that closes.
      expect(config['killOnBypass'], isTrue);
      expect((config['androidConfig'] as Map)['packageName'], 'test.app');
      expect(config['iosConfig'], {
        'appBundleIds': ['test.app'],
        'appTeamId': 'TEAM123456',
      });
    });

    test('the certificates the Android app may be signed with', () async {
      await start(
        const DeviceSafetySettings(
          isOn: true,
          androidId: _id,
          iosId: _id,
          reportsMail: 'security@app.test',
          androidCertificateHashes: [_hash],
        ),
      );

      expect((startedWith()['androidConfig'] as Map)['certificateHashes'], [
        _hash,
      ]);
    });

    test('with none known, a hash no certificate has: the checks still '
        'start on Android', () async {
      await start(deviceSafetyOn);

      final hashes =
          (startedWith()['androidConfig'] as Map)['certificateHashes'] as List;
      expect(hashes, hasLength(1));
      expect(base64.decode(hashes.single as String), List.filled(32, 0));
    });

    test('on an iPhone too', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await start(deviceSafetyOn);

      expect(calls.where((call) => call.method == 'start'), hasLength(1));
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('what the app makes of what is found', () {
    test('a hooking tool, a debugger, elevated rights and an emulator are '
        'passed on as hooked, debugged, rooted and emulator', () async {
      await start(deviceSafetyOn);

      await nativeFinds(_hooks);
      await nativeFinds(_debugger);
      await nativeFinds(_privilegedAccess);
      await nativeFinds(_simulator);

      expect(found, [
        DeviceThreat.hooked,
        DeviceThreat.debugged,
        DeviceThreat.rooted,
        DeviceThreat.emulator,
      ]);
    });

    test('data from another phone, an install from outside the stores and '
        'a build that is not obfuscated are passed on as copied, sideloaded '
        'and unobfuscated', () async {
      await start(deviceSafetyOn);

      await nativeFinds(_deviceBinding);
      await nativeFinds(_unofficialStore);
      await nativeFinds(_obfuscationIssues);

      expect(found, [
        DeviceThreat.copied,
        DeviceThreat.sideloaded,
        DeviceThreat.unobfuscated,
      ]);
    });

    test('everything else is left alone: no passcode, developer options, '
        'ADB, a VPN', () async {
      await start(deviceSafetyOn);

      for (final code in const [
        _passcode,
        _developerMode,
        _adbEnabled,
        _systemVpn,
      ]) {
        await nativeFinds(code);
      }

      expect(found, isEmpty);
    });

    test('on Android, a modified app is passed on once the signing '
        'certificate is known', () async {
      await start(
        const DeviceSafetySettings(
          isOn: true,
          androidId: _id,
          iosId: _id,
          reportsMail: 'security@app.test',
          androidCertificateHashes: [_hash],
        ),
      );

      await nativeFinds(_appIntegrity);

      expect(found, [DeviceThreat.modified]);
    });

    test('and not before: without it every build looks modified', () async {
      await start(deviceSafetyOn);

      await nativeFinds(_appIntegrity);

      expect(found, isEmpty);
    });

    test('on an iPhone a modified app is always passed on', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await start(deviceSafetyOn);

      await nativeFinds(_appIntegrity);

      expect(found, [DeviceThreat.modified]);
      debugDefaultTargetPlatformOverride = null;
    });

    test('the same find, said again, is passed on again', () async {
      await start(deviceSafetyOn);

      await nativeFinds(_privilegedAccess);
      await nativeFinds(_privilegedAccess);

      expect(found, [DeviceThreat.rooted, DeviceThreat.rooted]);
    });
  });

  group('the first round', () {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('on ${platform.name}, is done when the fast checks are, and the '
          'critical ones, which end before it, are told apart', () async {
        debugDefaultTargetPlatformOverride = platform;
        await start(deviceSafetyOn);

        await nativeEnds(_criticalChecksFinished);
        expect((criticalDone, roundsDone), (1, 0));

        await nativeEnds(_fastChecksFinished);
        expect((criticalDone, roundsDone), (1, 1));

        await nativeEnds(_postponedChecksFinished);
        expect((criticalDone, roundsDone), (1, 1));
        debugDefaultTargetPlatformOverride = null;
      });
    }

    test('is listened for before the checks start: its end is not '
        'missed', () async {
      final listenedBeforeStart = <bool>[];
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        if (call.method == 'start') {
          listenedBeforeStart.add(roundEnds != null);
        }
        return null;
      });

      await start(deviceSafetyOn);

      expect(listenedBeforeStart, [isTrue]);
    });
  });

  test('what is found before the native side answers the start is passed '
      'on: on an iPhone the answer comes after most of the checks', () async {
    final answer = Completer<void>();
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      if (call.method == 'start') await answer.future;
      return null;
    });

    final started = const TalsecDeviceSafetySource().start(
      deviceSafetyOn,
      onThreat: found.add,
      onCriticalChecked: () => criticalDone++,
      onChecked: () => roundsDone++,
    );
    await pumpEventQueue();
    expect(calls.where((call) => call.method == 'start'), hasLength(1));

    await nativeFinds(_debugger);
    expect(found, [DeviceThreat.debugged]);

    answer.complete();
    await started;
  });

  test('a native side that refuses to start is the caller\'s to hear '
      'of', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'start') {
        throw PlatformException(code: 'config-error', message: 'Refused.');
      }
      return null;
    });

    await expectLater(start(deviceSafetyOn), throwsA(isA<Exception>()));
  });
}
