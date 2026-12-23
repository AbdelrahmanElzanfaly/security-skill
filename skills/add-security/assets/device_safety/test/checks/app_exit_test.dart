import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';

void main() {
  group('AppExit', () {
    test('ends the run, as the app\'s own exit, once the time is up', () {
      fakeAsync((async) {
        final codes = <int>[];
        AppExit.ending(codes.add).after(const Duration(seconds: 2));

        async.elapse(const Duration(milliseconds: 1999));
        expect(codes, isEmpty);

        async.elapse(const Duration(milliseconds: 1));
        expect(codes, [0]);
      });
    });

    test('a later ask that leaves less time brings the close forward, and '
        'the app closes once', () {
      fakeAsync((async) {
        final codes = <int>[];
        final exit = AppExit.ending(codes.add)
          ..after(const Duration(seconds: 10));
        async.elapse(const Duration(seconds: 3));
        exit.after(const Duration(seconds: 2));

        async.elapse(const Duration(milliseconds: 1999));
        expect(codes, isEmpty);

        async.elapse(const Duration(milliseconds: 1));
        expect(codes, [0]);

        async.elapse(const Duration(seconds: 30));
        expect(codes, [0]);
      });
    });

    test('a later ask never puts the close off', () {
      fakeAsync((async) {
        final codes = <int>[];
        final exit = AppExit.ending(codes.add)
          ..after(const Duration(seconds: 10));
        async.elapse(const Duration(seconds: 9));
        exit.after(const Duration(seconds: 2));

        async.elapse(const Duration(seconds: 1));
        expect(codes, [0]);
      });
    });
  });

  test('DeviceThreat.auditName is aegis\'s own name for the check', () {
    expect(
      {for (final threat in DeviceThreat.values) threat: threat.auditName},
      {
        DeviceThreat.hooked: 'hooking',
        DeviceThreat.modified: 'repackage',
        DeviceThreat.debugged: 'debugger',
        DeviceThreat.rooted: 'root',
        DeviceThreat.emulator: null,
        DeviceThreat.copied: null,
        DeviceThreat.sideloaded: null,
        DeviceThreat.unobfuscated: null,
        DeviceThreat.unchecked: null,
      },
    );
  });

  group('DeviceThreat.closesAppAfter', () {
    test('2 seconds when someone is working on this run, 10 for the rest, '
        'which the customer should have time to read', () {
      expect(
        {
          for (final threat in DeviceThreat.values)
            threat: threat.closesAppAfter.inSeconds,
        },
        {
          DeviceThreat.hooked: 2,
          DeviceThreat.modified: 2,
          DeviceThreat.debugged: 2,
          DeviceThreat.rooted: 10,
          DeviceThreat.emulator: 10,
          DeviceThreat.copied: 10,
          DeviceThreat.sideloaded: 10,
          DeviceThreat.unobfuscated: 10,
          DeviceThreat.unchecked: 10,
        },
      );
    });
  });
}
