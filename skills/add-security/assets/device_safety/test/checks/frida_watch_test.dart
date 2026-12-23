import 'package:flutter_test/flutter_test.dart';
import 'package:device_safety/device_safety.dart';

import '../support/process_folder.dart';

void main() {
  const every = Duration(milliseconds: 20);

  /// Time for many looks.
  Future<void> aWhile() => Future.delayed(const Duration(milliseconds: 400));

  late ProcessFolder process;
  late FridaWatch watch;
  late int finds;

  setUp(() {
    process = ProcessFolder.create();
    watch = FridaWatch.over(process.path, every: every);
    finds = 0;
  });

  tearDown(() {
    watch.stop();
    process.delete();
  });

  test('it looks every 2 seconds', () {
    expect(FridaWatch.interval, const Duration(seconds: 2));
  });

  test('says nothing while Frida is not there', () async {
    await watch.start(() => finds++);
    await aWhile();

    expect(finds, 0);
  });

  test('says so when Frida was there before the app started', () async {
    process.addThread('gum-js-loop');

    // Once an hour: only the look at the start can find it.
    watch = FridaWatch.over(process.path, every: const Duration(hours: 1));
    await watch.start(() => finds++);
    await aWhile();

    expect(finds, 1);
  });

  test('and when it is attached later, once', () async {
    await watch.start(() => finds++);
    await aWhile();
    expect(finds, 0);

    process.addFile('/memfd:frida-agent-64.so (deleted)');
    await aWhile();
    expect(finds, 1);
  });

  test('started again, it looks as before', () async {
    await watch.start(() => finds++);
    await watch.start(() => finds += 100);

    process.addThread('gum-js-loop');
    await aWhile();

    expect(finds, 1);
  });

  test('stopped, it says nothing more', () async {
    await watch.start(() => finds++);
    watch.stop();

    process.addThread('gum-js-loop');
    await aWhile();

    expect(finds, 0);
  });
}
