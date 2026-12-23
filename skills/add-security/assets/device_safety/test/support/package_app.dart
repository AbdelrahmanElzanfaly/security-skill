import 'package:device_safety/device_safety.dart';
import 'package:device_safety/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

/// What the pages read, registered as `registerDeviceSafety` does, with an
/// exit that ends no test.
class PageParts {
  PageParts() {
    GetIt.instance
      ..registerSingleton<DeviceSafetyGate>(gate)
      ..registerSingleton<DeviceSafetyWarning>(warning)
      ..registerSingleton<AppExit>(appExit);
  }

  final gate = DeviceSafetyGate();
  final warning = DeviceSafetyWarning();
  final appExit = AppExitFake();

  Future<void> dispose() async {
    await GetIt.instance.reset();
    gate.dispose();
    warning.dispose();
  }
}

/// What a test's app is made with, whichever of the constructors it uses.
const testLocales = [Locale('en'), Locale('ar'), Locale('fr')];
const testLocalizations = GlobalMaterialLocalizations.delegates;

/// Gives the app a screen of [size], for the rest of the test.
void useScreen(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Android's system back, as the platform sends it to the app.
Future<void> pressSystemBack(WidgetTester tester) async {
  // ignore: invalid_use_of_protected_member
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The calls the app makes to the platform from now on in the test, such as
/// `SystemNavigator.pop`, which leaves it.
List<MethodCall> watchPlatformCalls(WidgetTester tester) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    calls.add(call);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}
