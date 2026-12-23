import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';
import 'package:device_safety/testing.dart';

/// The app's identifier.
const _id = 'test.app';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late DeviceSafetySourceFake checks;
  late FridaWatchFake frida;
  late DeviceSafetyGate gate;
  late DeviceSafetyWarning warning;
  late AppExitFake appExit;
  late DeviceSafetyWatch watch;

  setUp(() {
    checks = DeviceSafetySourceFake();
    frida = FridaWatchFake();
    gate = DeviceSafetyGate();
    warning = DeviceSafetyWarning();
    appExit = AppExitFake();
    watch = DeviceSafetyWatch(checks, frida, gate, warning, appExit);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    DeviceSafetyWatch.checkBudget = const Duration(seconds: 15);
    DeviceSafetyWatch.roundGrace = const Duration(seconds: 5);
    DeviceSafetyWatch.roundBudget = const Duration(minutes: 3);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    gate.dispose();
    warning.dispose();
  });

  group('starting', () {
    test('a build with the checks off starts none', () {
      watch.start(
        const DeviceSafetySettings(isOn: false, androidId: _id, iosId: _id),
      );

      expect(checks.starts, 0);
    });

    test('a build with them on starts them with its settings', () {
      watch.start(deviceSafetyOn);

      expect(checks.starts, 1);
      expect(checks.startedWith, deviceSafetyOn);
    });

    test('they are started once in a run', () {
      watch
        ..start(deviceSafetyOn)
        ..start(deviceSafetyOn);

      expect(checks.starts, 1);
    });

    test('a build with them on and no address for the reports does not '
        'start at all', () {
      expect(
        () => watch.start(
          const DeviceSafetySettings(isOn: true, androidId: _id, iosId: _id),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'The device checks are on, but DEVICE_SECURITY_MAIL is not set.',
          ),
        ),
      );
      expect(checks.starts, 0);
    });

    test('nor does an iOS build with no Apple team', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(
        () => watch.start(
          const DeviceSafetySettings(
            isOn: true,
            androidId: _id,
            iosId: _id,
            reportsMail: 'security@app.test',
          ),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'The device checks are on, but DEVICE_SECURITY_IOS_TEAM is not '
                'set.',
          ),
        ),
      );
      expect(checks.starts, 0);
      debugDefaultTargetPlatformOverride = null;
    });

    test('a platform that cannot start them stops the app: it cannot tell '
        'whether this phone is safe', () async {
      checks.startFailure = StateError('No such plugin.');

      // Nothing is thrown at the caller, now or later.
      watch.start(deviceSafetyOn);
      await pumpEventQueue();

      expect(checks.starts, 1);
      expect(gate.stoppedBy, DeviceThreat.unchecked);
      expect(warning.isOwed, isFalse);
    });

    test('a build with them off leaves the launch nothing to wait for', () {
      watch.start(
        const DeviceSafetySettings(isOn: false, androidId: _id, iosId: _id),
      );

      expect(gate.isSettled, isTrue);
    });

    test('the launch does not wait for the platform to answer the start, '
        'and what the checks find before it answers counts', () {
      // As on an iPhone, where the answer comes after most of the checks.
      checks.startHold = Completer<void>();

      // Returns with the answer still out.
      watch.start(deviceSafetyOn);
      expect(checks.starts, 1);

      checks.find(DeviceThreat.debugged);
      expect(gate.stoppedBy, DeviceThreat.debugged);
    });
  });

  group('what is found', () {
    setUp(() => watch.start(deviceSafetyOn));

    for (final threat in const [
      DeviceThreat.hooked,
      DeviceThreat.modified,
      DeviceThreat.debugged,
      DeviceThreat.copied,
      DeviceThreat.unobfuscated,
    ]) {
      test('${threat.name}: the app stops, and nobody is warned', () {
        checks.find(threat);

        expect(gate.stoppedBy, threat);
        expect(warning.isOwed, isFalse);
      });
    }

    test('rooted: the customer is owed the warning, and the app goes on', () {
      checks.find(DeviceThreat.rooted);

      expect(warning.isOwed, isTrue);
      expect(gate.isStopped, isFalse);
    });

    for (final threat in const [
      DeviceThreat.emulator,
      // A tester's build comes from a computer or a link, not a store.
      DeviceThreat.sideloaded,
    ]) {
      test('${threat.name}: nothing happens', () {
        checks.find(threat);

        expect(warning.isOwed, isFalse);
        expect(gate.isStopped, isFalse);
      });
    }

    test('rooted and hooked: the app stops', () {
      checks
        ..find(DeviceThreat.rooted)
        ..find(DeviceThreat.hooked);

      expect(gate.stoppedBy, DeviceThreat.hooked);
    });

    test('the same thing found again, as the checks repeat, changes '
        'nothing', () {
      var closings = 0;
      gate.addListener(() => closings++);

      checks
        ..find(DeviceThreat.debugged)
        ..find(DeviceThreat.debugged);

      expect(gate.stoppedBy, DeviceThreat.debugged);
      expect(closings, 1);
    });
  });

  group('what is found in the prod flavor', () {
    setUp(() => watch.start(deviceSafetyStrict));

    for (final threat in const [
      DeviceThreat.rooted,
      DeviceThreat.emulator,
      DeviceThreat.sideloaded,
    ]) {
      test('${threat.name}: the app stops, and nobody is warned', () {
        checks.find(threat);

        expect(gate.stoppedBy, threat);
        expect(warning.isOwed, isFalse);
      });
    }

    test('hooked: the app stops, as anywhere', () {
      checks.find(DeviceThreat.hooked);

      expect(gate.stoppedBy, DeviceThreat.hooked);
    });
  });

  group('the app\'s own look for Frida', () {
    test('starts with the checks on Android', () {
      watch.start(deviceSafetyOn);

      expect(frida.starts, 1);
    });

    test('is not there on iOS, whose checks are freeRASP\'s alone', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      watch.start(deviceSafetyOn);

      expect(checks.starts, 1);
      expect(frida.starts, 0);
      debugDefaultTargetPlatformOverride = null;
    });

    test('does not start in a build with the checks off', () {
      watch.start(
        const DeviceSafetySettings(isOn: false, androidId: _id, iosId: _id),
      );

      expect(frida.starts, 0);
    });

    test('Frida found: the app stops as for any hooking tool', () {
      watch.start(deviceSafetyOn);

      frida.find();

      expect(gate.stoppedBy, DeviceThreat.hooked);
      expect(warning.isOwed, isFalse);
    });

    test('goes on where the platform could not start the checks', () async {
      checks.startFailure = StateError('No such plugin.');
      watch.start(deviceSafetyOn);
      await pumpEventQueue();

      expect(frida.starts, 1);
    });
  });

  group('closing the app', () {
    setUp(() => watch.start(deviceSafetyStrict));

    test('is the blocked screen\'s to ask for, at the first find', () {
      checks.find(DeviceThreat.hooked);

      expect(appExit.requests, isEmpty);
    });

    test('comes forward to 2 seconds for Frida found after the app stopped '
        'for something else, and the reason on screen stays', () {
      checks.find(DeviceThreat.rooted);

      frida.find();

      expect(gate.stoppedBy, DeviceThreat.rooted);
      expect(appExit.requests, [const Duration(seconds: 2)]);
    });

    test('and for whatever else leaves less time', () {
      checks
        ..find(DeviceThreat.emulator)
        ..find(DeviceThreat.debugged);

      expect(gate.stoppedBy, DeviceThreat.emulator);
      expect(appExit.requests, [const Duration(seconds: 2)]);
    });

    test('is left alone by a find that leaves as much time or more', () {
      checks
        ..find(DeviceThreat.hooked)
        ..find(DeviceThreat.hooked)
        ..find(DeviceThreat.rooted)
        ..find(DeviceThreat.debugged);

      expect(appExit.requests, isEmpty);
    });
  });

  test('a hooking tool found after the customer was warned of a rooted '
      'phone stops the app, and its screen closes it', () {
    watch.start(deviceSafetyOn);
    checks.find(DeviceThreat.rooted);

    frida.find();

    expect(gate.stoppedBy, DeviceThreat.hooked);
    expect(appExit.requests, isEmpty);
  });

  group('an audit build', () {
    /// What the run writes to the device's log.
    List<String> printedIn(void Function() run) {
      final lines = <String>[];
      runZoned(
        run,
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => lines.add(line),
        ),
      );
      return lines;
    }

    test('stops on a rooted phone, tells the audit, and warns nobody', () {
      final lines = printedIn(() {
        watch.start(deviceSafetyAudit);
        checks.find(DeviceThreat.rooted);
      });

      expect(lines, ['AegisProbe: root blocked']);
      expect(gate.stoppedBy, DeviceThreat.rooted);
      expect(gate.closesAfter, const Duration(minutes: 1));
      expect(warning.isOwed, isFalse);
    });

    test('tells it of Frida found on that phone, and closes 2 seconds '
        'later', () {
      final lines = printedIn(() {
        watch.start(deviceSafetyAudit);
        checks.find(DeviceThreat.rooted);
        frida.find();
      });

      expect(lines, [
        'AegisProbe: root blocked',
        'AegisProbe: hooking blocked',
      ]);
      expect(appExit.requests, [const Duration(seconds: 2)]);
    });

    test('says it again when the checks find it again: the audit reads only '
        'what comes after it changed the phone', () {
      final lines = printedIn(() {
        watch.start(deviceSafetyAudit);
        checks
          ..find(DeviceThreat.modified)
          ..find(DeviceThreat.modified);
      });

      expect(lines, [
        'AegisProbe: repackage blocked',
        'AegisProbe: repackage blocked',
      ]);
    });

    test('says nothing of what it lets be, nor of what the audit has no '
        'check for', () {
      final lines = printedIn(() {
        watch.start(deviceSafetyAudit);
        checks
          ..find(DeviceThreat.emulator)
          ..find(DeviceThreat.copied);
      });

      expect(lines, isEmpty);
    });

    test('is the only one that says anything', () {
      for (final settings in [deviceSafetyOn, deviceSafetyStrict]) {
        final checks = DeviceSafetySourceFake();
        final gate = DeviceSafetyGate();
        addTearDown(gate.dispose);
        final lines = printedIn(() {
          DeviceSafetyWatch(
            checks,
            FridaWatchFake(),
            gate,
            warning,
            appExit,
          ).start(settings);
          DeviceThreat.values.forEach(checks.find);
        });

        expect(lines, isEmpty);
        gate.markChecked();
      }
    });
  });

  group('the first round', () {
    test('the launch waits for it from the moment the checks start', () {
      watch.start(deviceSafetyOn);

      expect(gate.isSettled, isFalse);

      checks.finishFirstRound();

      expect(gate.isSettled, isTrue);
      expect(gate.isStopped, isFalse);
    });

    test('a find in it stops the app before the round ends', () {
      watch.start(deviceSafetyStrict);

      checks
        ..find(DeviceThreat.emulator)
        ..finishFirstRound();

      expect(gate.stoppedBy, DeviceThreat.emulator);
    });

    test('by default: 15 seconds for the critical checks, 5 more for the '
        'rest before the launch goes on, 3 minutes for all of it', () {
      expect(DeviceSafetyWatch.checkBudget, const Duration(seconds: 15));
      expect(DeviceSafetyWatch.roundGrace, const Duration(seconds: 5));
      expect(DeviceSafetyWatch.roundBudget, const Duration(minutes: 3));
    });

    test('not done in time, while the app is in front: the app stops', () {
      fakeAsync((async) {
        watch.start(deviceSafetyOn);

        async.elapse(const Duration(seconds: 14));
        expect(gate.isStopped, isFalse);

        async.elapse(const Duration(seconds: 1));
        expect(gate.stoppedBy, DeviceThreat.unchecked);

        // A round that ends after that does not open it again.
        checks.finishFirstRound();
        expect(gate.stoppedBy, DeviceThreat.unchecked);
      });
    });

    test('done in time, nothing happens when the time is up', () {
      fakeAsync((async) {
        watch.start(deviceSafetyOn);

        async.elapse(const Duration(seconds: 5));
        checks.finishFirstRound();
        async.elapse(const Duration(seconds: 30));

        expect(gate.isStopped, isFalse);
      });
    });

    test('time away from the app does not count: the customer who leaves it '
        'is not stopped for that', () {
      fakeAsync((async) {
        watch.start(deviceSafetyOn);
        async.elapse(const Duration(seconds: 10));

        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 1));
        expect(gate.isStopped, isFalse);

        // Back in front, the checks have what was left of the time.
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 4));
        expect(gate.isStopped, isFalse);

        async.elapse(const Duration(seconds: 1));
        expect(gate.stoppedBy, DeviceThreat.unchecked);
      });
    });
  });

  // The rest of the round waits for the network, on Android for close to a
  // minute and on an iPhone for seconds. The rule is one for both.
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    group('on ${platform.name}, the critical checks done and the rest of the '
        'round late', () {
      setUp(() => debugDefaultTargetPlatformOverride = platform);

      void leaveApp() =>
          binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
            ..handleAppLifecycleStateChanged(AppLifecycleState.paused);

      void comeBack() =>
          binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      test('the launch goes on 5 seconds later, and the app is not stopped '
          'when the 15 seconds are up', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();

          async.elapse(const Duration(milliseconds: 4900));
          expect(gate.isSettled, isFalse);

          async.elapse(const Duration(milliseconds: 100));
          expect(gate.isSettled, isTrue);

          async.elapse(const Duration(seconds: 60));
          expect(gate.isStopped, isFalse);
        });
      });

      test('a round that ends before that lets the launch go on at once', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 1));

          checks.finishFirstRound();

          expect(gate.isSettled, isTrue);
          async.elapse(const Duration(minutes: 5));
          expect(gate.isStopped, isFalse);
        });
      });

      test('critical checks that end in the last of their time still count: '
          'the launch has its 5 seconds', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(milliseconds: 14900));
          checks.finishCriticalChecks();

          async.elapse(const Duration(seconds: 4));
          expect(gate.isSettled, isFalse);

          async.elapse(const Duration(seconds: 1));
          expect(gate.isSettled, isTrue);
          expect(gate.isStopped, isFalse);
        });
      });

      test('what the rest finds stops the app while the launch waits', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 1));

          checks.find(DeviceThreat.copied);
          expect(gate.stoppedBy, DeviceThreat.copied);

          async.elapse(const Duration(minutes: 5));
          expect(gate.stoppedBy, DeviceThreat.copied);
        });
      });

      test('and once it went on too', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 50));
          expect(gate.isSettled, isTrue);
          expect(gate.isStopped, isFalse);

          checks.find(DeviceThreat.copied);

          expect(gate.stoppedBy, DeviceThreat.copied);
        });
      });

      test('a round that never ends stops the app after 3 minutes', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();

          async.elapse(const Duration(seconds: 175));
          expect(gate.isStopped, isFalse);

          async.elapse(const Duration(seconds: 1));
          expect(gate.stoppedBy, DeviceThreat.unchecked);
        });
      });

      test('a round that ends within them does not', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 110));
          checks.finishFirstRound();

          async.elapse(const Duration(minutes: 5));

          expect(gate.isStopped, isFalse);
        });
      });

      test('time away from the app does not count toward the 3 minutes', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          async.elapse(const Duration(seconds: 4));
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 56));

          leaveApp();
          async.elapse(const Duration(minutes: 10));
          expect(gate.isStopped, isFalse);

          comeBack();
          async.elapse(const Duration(seconds: 119));
          expect(gate.isStopped, isFalse);

          async.elapse(const Duration(seconds: 1));
          expect(gate.stoppedBy, DeviceThreat.unchecked);
        });
      });

      test('their end said again does not start the 5 seconds over', () {
        fakeAsync((async) {
          watch.start(deviceSafetyOn);
          checks.finishCriticalChecks();
          async.elapse(const Duration(seconds: 3));
          checks.finishCriticalChecks();

          async.elapse(const Duration(seconds: 2));

          expect(gate.isSettled, isTrue);
        });
      });
    });

    test('on ${platform.name}, critical checks held back stop the app at 15 '
        'seconds: a cut network is no way past them', () {
      debugDefaultTargetPlatformOverride = platform;
      fakeAsync((async) {
        watch.start(deviceSafetyOn);

        async.elapse(const Duration(seconds: 15));
        expect(gate.stoppedBy, DeviceThreat.unchecked);

        // Their end coming later does not open it again.
        checks.finishCriticalChecks();
        async.elapse(const Duration(minutes: 5));
        expect(gate.stoppedBy, DeviceThreat.unchecked);
      });
    });
  }
}
