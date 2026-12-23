import 'package:device_safety/device_safety.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/package_app.dart';

void main() {
  late GlobalKey<NavigatorState> navigator;

  /// Made when a test first asks for them: what waits for the gate then
  /// waits on the test's own clock.
  late PageParts Function() madeParts;
  PageParts parts() => madeParts();

  setUp(() {
    navigator = GlobalKey<NavigatorState>();
    PageParts? made;
    madeParts = () => made ??= PageParts();
  });

  tearDown(() => parts().dispose());

  /// An app without a router, under the cover.
  Future<void> pumpApp(
    WidgetTester tester, {
    Widget? splash,
    Widget? logo,
    DeviceBlockedBuilder? blockedBuilder,
  }) async {
    parts();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: testLocalizations,
        supportedLocales: testLocales,
        builder:
            (context, child) => DeviceSafetyCover(
              appName: 'Acme',
              splash: splash,
              logo: logo,
              blockedBuilder: blockedBuilder,
              child: child,
            ),
        home: const Scaffold(body: Text('Home')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a run without the checks shows the app at once', (tester) async {
    await pumpApp(tester);

    expect(find.text('Home'), findsOneWidget);
    expect(parts().appExit.requests, isEmpty);
  });

  testWidgets('the app waits for the checks: the logo shows until they have '
      'had their say', (tester) async {
    parts().gate.expectChecks();
    await pumpApp(tester, logo: const Text('LOGO'));
    expect(find.text('LOGO'), findsOneWidget);
    expect(find.text('Home'), findsNothing);

    parts().gate.markChecked();
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('LOGO'), findsNothing);
  });

  testWidgets('or a splash of the app\'s own', (tester) async {
    parts().gate.expectChecks();

    await pumpApp(tester, splash: const Text('Starting'));

    expect(find.text('Starting'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('checks that stop the app before that never show it', (
    tester,
  ) async {
    parts().gate.expectChecks();
    await pumpApp(tester);

    parts().gate.stop(DeviceThreat.unchecked);
    await tester.pumpAndSettle();

    expect(find.text("Acme couldn't check this phone"), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    expect(parts().appExit.requests, [const Duration(seconds: 10)]);
  });

  testWidgets('a stopped app is gone, with whatever was open over it, and '
      'closes', (tester) async {
    await pumpApp(tester);
    showDialog<void>(
      context: navigator.currentContext!,
      builder: (context) => const AlertDialog(content: Text('A dialog')),
    );
    await tester.pumpAndSettle();
    expect(find.text('A dialog'), findsOneWidget);

    parts().gate.stop(DeviceThreat.hooked);
    await tester.pumpAndSettle();

    expect(find.text("Acme can't run on this device"), findsOneWidget);
    expect(find.text('A dialog'), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(parts().appExit.requests, [const Duration(seconds: 2)]);
  });

  testWidgets('the system\'s back leaves neither the page nor the app, and '
      'Android is told the app takes it', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpApp(tester);
    final calls = watchPlatformCalls(tester);

    parts().gate.stop(DeviceThreat.hooked);
    await tester.pumpAndSettle();
    await pressSystemBack(tester);

    expect(find.text("Acme can't run on this device"), findsOneWidget);
    final methods = calls.map((call) => call.method);
    expect(methods, isNot(contains('SystemNavigator.pop')));
    expect(
      calls
          .where(
            (call) => call.method == 'SystemNavigator.setFrameworkHandlesBack',
          )
          .map((call) => call.arguments),
      contains(true),
    );
  });

  testWidgets('a page of the app\'s own closes too', (tester) async {
    await pumpApp(
      tester,
      blockedBuilder:
          (context, details) =>
              Scaffold(body: Text('Own page: ${details.threat.name}')),
    );

    parts().gate.stop(DeviceThreat.modified);
    await tester.pumpAndSettle();

    expect(find.text('Own page: modified'), findsOneWidget);
    expect(parts().appExit.requests, [const Duration(seconds: 2)]);
  });
}
