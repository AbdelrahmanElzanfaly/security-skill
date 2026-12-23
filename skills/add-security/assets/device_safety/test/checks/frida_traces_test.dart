import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';

import '../support/process_folder.dart';

void main() {
  late ProcessFolder process;

  setUp(() => process = ProcessFolder.create());
  tearDown(() => process.delete());

  bool look() => FridaTraces(process: process.path).areThere;

  test('it looks in the app\'s own process', () {
    expect(const FridaTraces().process, '/proc/self');
  });

  test('a process with only the app\'s own threads and files has none', () {
    expect(look(), isFalse);
  });

  for (final name in const [
    'gum-js-loop',
    'pool-frida',
    // Cut at 15 characters, as Android cuts it.
    'frida-agent-ema',
  ]) {
    test('a thread named $name is Frida\'s', () {
      process.addThread(name);

      expect(look(), isTrue);
    });
  }

  for (final file in const [
    '/data/local/tmp/re.frida.server/frida-agent-64.so',
    '/memfd:frida-agent-64.so (deleted)',
    '/data/app/some.app/lib/arm64/frida-gadget.so',
    '/data/local/tmp/re.frida.server/linjector-12',
  ]) {
    test('so is a mapped file named $file', () {
      process.addFile(file);

      expect(look(), isTrue);
    });
  }

  test('a name that only looks like it is the app\'s own', () {
    process
      ..addThread('friday-sync')
      ..addThread('black-friday')
      ..addThread('gmain')
      ..addFile('/data/app/some.bank/lib/arm64/libfriday_offers.so');

    expect(look(), isFalse);
  });

  test('a thread that ended meanwhile does not hide the next one', () {
    Directory('${process.path}/task/100').createSync();
    process.addThread('gum-js-loop');

    expect(look(), isTrue);
  });

  test('names that are not text do not stop the look', () {
    process
      ..addFile(String.fromCharCodes([0xff, 0xfe, 0x80]))
      ..addFile('/memfd:frida-agent-64.so (deleted)');

    expect(look(), isTrue);
  });

  test('a process that cannot be read has none', () {
    expect(FridaTraces(process: '${process.path}/gone').areThere, isFalse);
  });

  test('its threads are looked at where its files cannot be read', () {
    process.addThread('gum-js-loop');
    File('${process.path}/maps').deleteSync();

    expect(look(), isTrue);
  });
}
