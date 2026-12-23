import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';

void main() {
  group('DeviceSafetyGate', () {
    late DeviceSafetyGate gate;
    late int news;

    setUp(() {
      gate = DeviceSafetyGate();
      news = 0;
      gate.addListener(() => news++);
    });

    tearDown(() => gate.dispose());

    test('the app runs until something is found', () {
      expect(gate.isStopped, isFalse);
      expect(gate.stoppedBy, isNull);
      expect(gate.closesAfter, isNull);
    });

    test('its screen shows for the find\'s own time, or for the time given, '
        'and a later find changes neither', () {
      gate
        ..stop(DeviceThreat.rooted)
        ..stop(DeviceThreat.hooked);
      expect(gate.closesAfter, const Duration(seconds: 10));

      final other = DeviceSafetyGate();
      addTearDown(other.dispose);
      other.stop(DeviceThreat.rooted, closesAfter: const Duration(minutes: 1));
      expect(other.closesAfter, const Duration(minutes: 1));
    });

    test('a find stops it, and says so once', () {
      gate.stop(DeviceThreat.hooked);

      expect(gate.isStopped, isTrue);
      expect(gate.stoppedBy, DeviceThreat.hooked);
      expect(news, 1);
    });

    test('the first find stays the reason, whatever is found after it', () {
      gate
        ..stop(DeviceThreat.debugged)
        ..stop(DeviceThreat.modified)
        ..stop(DeviceThreat.debugged);

      expect(gate.stoppedBy, DeviceThreat.debugged);
      expect(news, 1);
    });

    group('the launch', () {
      test('goes on at once in a run without the checks', () async {
        expect(gate.isSettled, isTrue);
        await gate.settled;
      });

      test('waits for their first round in a run with them', () async {
        gate.expectChecks();
        var settled = false;
        unawaited(gate.settled.then((_) => settled = true));
        await pumpEventQueue();

        expect(gate.isSettled, isFalse);
        expect(settled, isFalse);

        gate.markChecked();
        await pumpEventQueue();

        expect(gate.isSettled, isTrue);
        expect(settled, isTrue);
        expect(gate.isStopped, isFalse);
        expect(news, 0, reason: 'the router has nothing to redo');
      });

      test('or until they stop the app', () async {
        gate.expectChecks();
        var settled = false;
        unawaited(gate.settled.then((_) => settled = true));

        gate.stop(DeviceThreat.unchecked);
        await pumpEventQueue();

        expect(gate.isSettled, isTrue);
        expect(settled, isTrue);
        expect(gate.stoppedBy, DeviceThreat.unchecked);
      });

      test('a round that ends after the app stopped leaves it stopped', () {
        gate
          ..expectChecks()
          ..stop(DeviceThreat.hooked)
          ..markChecked();

        expect(gate.stoppedBy, DeviceThreat.hooked);
      });
    });
  });

  group('DeviceSafetyWarning', () {
    late DeviceSafetyWarning warning;
    late int news;

    setUp(() {
      warning = DeviceSafetyWarning();
      news = 0;
      warning.addListener(() => news++);
    });

    tearDown(() => warning.dispose());

    test('nothing is owed until the phone is found rooted', () {
      expect(warning.isOwed, isFalse);
    });

    test('found rooted, the warning is owed, and the screens are told once '
        'however often the checks say it', () {
      warning
        ..raise()
        ..raise();

      expect(warning.isOwed, isTrue);
      expect(news, 1);
    });

    test('once shown it is not owed again in this run, whatever the checks '
        'say after', () {
      warning
        ..raise()
        ..markShown()
        ..raise();

      expect(warning.isOwed, isFalse);
      expect(news, 1);
    });
  });
}
