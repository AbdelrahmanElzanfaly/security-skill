import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

import '../checks/app_exit.dart';
import '../checks/device_safety_gate.dart';
import '../checks/device_safety_source.dart';
import '../checks/device_safety_warning.dart';
import '../checks/device_safety_watch.dart';
import '../checks/frida_watch.dart';
import '../checks/talsec_device_safety_source.dart';

/// What `device_safety` registers into an app's container.
///
/// Named in the app's `@InjectableInit(externalPackageModulesBefore: ...)`;
/// an app without `injectable` calls [registerDeviceSafety]. Written by hand
/// rather than generated, so this package has no build step.
///
/// * [DeviceSafetyWatch], which the app starts in `main()`
/// * [DeviceSafetyGate], whether the checks stopped the app, and
///   [DeviceSafetyWarning], whether the phone is to be warned of: the pages
///   and the router's guards read them
/// * [AppExit], which ends the app's process
/// * [DeviceSafetySource], freeRASP, and [FridaWatch], the look for Frida;
///   a test replaces them (`package:device_safety/testing.dart`)
class DeviceSafetyPackageModule extends MicroPackageModule {
  @override
  FutureOr<void> init(GetItHelper gh) {
    gh.lazySingleton<AppExit>(() => AppExit());
    gh.lazySingleton<DeviceSafetyGate>(() => DeviceSafetyGate());
    gh.lazySingleton<DeviceSafetyWarning>(() => DeviceSafetyWarning());
    gh.lazySingleton<DeviceSafetySource>(
      () => const TalsecDeviceSafetySource(),
    );
    gh.lazySingleton<FridaWatch>(() => FridaWatch());
    gh.lazySingleton<DeviceSafetyWatch>(
      () => DeviceSafetyWatch(
        gh<DeviceSafetySource>(),
        gh<FridaWatch>(),
        gh<DeviceSafetyGate>(),
        gh<DeviceSafetyWarning>(),
        gh<AppExit>(),
      ),
    );
  }
}

/// Registers `device_safety` in `GetIt.instance`, where its pages and guards
/// look for it, for an app that does not use `injectable`. Called once, in
/// `main()`, before the checks are started.
void registerDeviceSafety() {
  // Nothing in it waits.
  unawaited(
    Future.value(DeviceSafetyPackageModule().init(GetItHelper(GetIt.instance))),
  );
}
