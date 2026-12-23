import 'package:device_safety/device_safety.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Stand-ins for an app's screens.
const _splash = '/splash';
const _home = '/home';
const _login = '/login';
const _guarded = '/guarded';

void main() {
  late DeviceSafetyGate gate;

  setUp(() {
    gate = DeviceSafetyGate();
    GetIt.instance.registerSingleton<DeviceSafetyGate>(gate);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    gate.dispose();
  });

  /// A router behind the two guards, and an app's own under them that sends
  /// `/guarded` to sign-in.
  Future<GoRouter> pumpRouter(
    WidgetTester tester, {
    String initialLocation = _home,
    String blockedPath = deviceBlockedPath,
    GoRouterRedirect? redirect,
  }) async {
    final router = GoRouter(
      initialLocation: initialLocation,
      refreshListenable: gate,
      redirect:
          redirect ??
          withDeviceSafety(
            splash: _splash,
            blockedPath: blockedPath,
            guard: withDeviceChecks(
              splash: _splash,
              guard:
                  (context, state) =>
                      state.uri.path == _guarded ? _login : null,
            ),
          ),
      routes: [
        for (final path in [_splash, _home, _login, _guarded, blockedPath])
          GoRoute(
            path: path,
            builder: (context, state) => Scaffold(body: Text('Opened $path')),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('an app the checks stop lands on the blocked page, wherever '
      'it was', (tester) async {
    await pumpRouter(tester);
    expect(find.text('Opened $_home'), findsOneWidget);

    gate.stop(DeviceThreat.hooked);
    await tester.pumpAndSettle();

    expect(find.text('Opened $deviceBlockedPath'), findsOneWidget);
    expect(find.text('Opened $_home'), findsNothing);
  });

  testWidgets('and stays there whatever it asks for: a screen, sign-in, the '
      'splash, a link into the app', (tester) async {
    gate.stop(DeviceThreat.modified);
    final router = await pumpRouter(tester);
    expect(find.text('Opened $deviceBlockedPath'), findsOneWidget);

    for (final location in [
      _home,
      _login,
      _splash,
      _guarded,
      'some-app://pay/1',
    ]) {
      router.go(location);
      await tester.pumpAndSettle();
      expect(
        find.text('Opened $deviceBlockedPath'),
        findsOneWidget,
        reason: location,
      );
    }
  });

  testWidgets('a launch the checks stopped before the first screen opens on '
      'the blocked page', (tester) async {
    gate.stop(DeviceThreat.debugged);

    await pumpRouter(tester, initialLocation: _splash);

    expect(find.text('Opened $deviceBlockedPath'), findsOneWidget);
    expect(find.text('Opened $_splash'), findsNothing);
  });

  testWidgets('the blocked page is not a place to go to by itself', (
    tester,
  ) async {
    await pumpRouter(tester, initialLocation: deviceBlockedPath);

    expect(find.text('Opened $_splash'), findsOneWidget);
  });

  testWidgets('until the checks have had their say every location is the '
      'splash; then the guard under it decides', (tester) async {
    gate.expectChecks();
    final router = await pumpRouter(tester);
    expect(find.text('Opened $_splash'), findsOneWidget);

    for (final location in [_home, _login, _guarded]) {
      router.go(location);
      await tester.pumpAndSettle();
      expect(find.text('Opened $_splash'), findsOneWidget, reason: location);
    }

    gate.markChecked();
    router.go(_guarded);
    await tester.pumpAndSettle();
    expect(find.text('Opened $_login'), findsOneWidget);
  });

  testWidgets('checks that stop the app meanwhile open the blocked page '
      'from there', (tester) async {
    gate.expectChecks();
    await pumpRouter(tester);

    gate.stop(DeviceThreat.unchecked);
    await tester.pumpAndSettle();

    expect(find.text('Opened $deviceBlockedPath'), findsOneWidget);
  });

  testWidgets('otherwise the guard under it decides', (tester) async {
    final router = await pumpRouter(tester);

    router.go(_guarded);
    await tester.pumpAndSettle();

    expect(find.text('Opened $_login'), findsOneWidget);
  });

  testWidgets('an app without a guard of its own opens what is asked for, '
      'and is stopped all the same', (tester) async {
    gate.expectChecks();
    final router = await pumpRouter(
      tester,
      redirect: withDeviceSafety(
        splash: _splash,
        guard: withDeviceChecks(splash: _splash),
      ),
    );
    expect(find.text('Opened $_splash'), findsOneWidget);

    gate.markChecked();
    router.go(_guarded);
    await tester.pumpAndSettle();
    expect(find.text('Opened $_guarded'), findsOneWidget);

    gate.stop(DeviceThreat.hooked);
    await tester.pumpAndSettle();
    expect(find.text('Opened $deviceBlockedPath'), findsOneWidget);
  });

  testWidgets('an app can put the blocked page on a path of its own', (
    tester,
  ) async {
    final router = await pumpRouter(tester, blockedPath: '/stopped');

    router.go('/stopped');
    await tester.pumpAndSettle();
    expect(find.text('Opened $_splash'), findsOneWidget);

    gate.stop(DeviceThreat.hooked);
    await tester.pumpAndSettle();
    expect(find.text('Opened /stopped'), findsOneWidget);
  });
}
