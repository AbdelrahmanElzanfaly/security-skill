import 'package:device_safety/device_safety.dart';
import 'package:device_safety/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart' show GetItHelper;

void main() {
  late GetIt getIt;

  setUp(() async {
    getIt = GetIt.asNewInstance();
    await DeviceSafetyPackageModule().init(GetItHelper(getIt));
  });

  tearDown(() => getIt.reset());

  test('registers what the app starts, reads and shows', () {
    expect(getIt<DeviceSafetyWatch>(), isNotNull);
    expect(getIt<DeviceSafetySource>(), isA<TalsecDeviceSafetySource>());
    expect(getIt<FridaWatch>(), isNotNull);
    expect(getIt<AppExit>(), isNotNull);
  });

  test('one of each for the whole run: what the checks close is the gate '
      'the pages and the guards read', () {
    expect(getIt<DeviceSafetyGate>(), same(getIt<DeviceSafetyGate>()));
    expect(getIt<DeviceSafetyWarning>(), same(getIt<DeviceSafetyWarning>()));
    expect(getIt<DeviceSafetyWatch>(), same(getIt<DeviceSafetyWatch>()));
    expect(getIt<AppExit>(), same(getIt<AppExit>()));
  });

  test('the checks close that gate', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final checks = DeviceSafetySourceFake();
    await getIt.unregister<DeviceSafetySource>();
    await getIt.unregister<FridaWatch>();
    getIt
      ..registerSingleton<DeviceSafetySource>(checks)
      ..registerSingleton<FridaWatch>(FridaWatchFake());

    getIt<DeviceSafetyWatch>().start(deviceSafetyOn);
    checks.find(DeviceThreat.hooked);

    expect(getIt<DeviceSafetyGate>().stoppedBy, DeviceThreat.hooked);
  });

  test('an app without injectable registers the same by one call', () async {
    addTearDown(GetIt.instance.reset);

    registerDeviceSafety();

    expect(GetIt.instance<DeviceSafetyWatch>(), isNotNull);
    expect(GetIt.instance<DeviceSafetyGate>().isSettled, isTrue);
  });
}
