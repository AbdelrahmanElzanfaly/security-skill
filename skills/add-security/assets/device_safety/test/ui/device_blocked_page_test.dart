import 'package:device_safety/device_safety.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../support/package_app.dart';

const _closing = Key('device-blocked-closing');
const _reason = Key('device-blocked-reason');

void main() {
  late PageParts parts;

  setUp(() => parts = PageParts());

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await parts.dispose();
  });

  /// An app behind the package's guard, with [route] as its blocked page. It
  /// opens on Home, which raises a message when tapped.
  Future<GoRouter> pumpApp(
    WidgetTester tester, {
    GoRoute? route,
    String language = 'en',
    ThemeData? theme,
  }) async {
    final router = GoRouter(
      initialLocation: '/home',
      refreshListenable: parts.gate,
      redirect: withDeviceSafety(splash: '/splash'),
      routes: [
        route ?? deviceBlockedRoute(appName: 'Acme'),
        GoRoute(
          path: '/home',
          builder:
              (context, state) => Scaffold(
                body: TextButton(
                  onPressed:
                      () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('It failed.')),
                      ),
                  child: const Text('Home'),
                ),
              ),
        ),
        GoRoute(
          path: '/splash',
          builder: (context, state) => const Scaffold(body: Text('Splash')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: theme,
        locale: Locale(language),
        supportedLocales: testLocales,
        localizationsDelegates: testLocalizations,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> stop(WidgetTester tester, DeviceThreat threat) async {
    parts.gate.stop(threat);
    await tester.pumpAndSettle();
  }

  TextStyle styleOf(WidgetTester tester, Finder text) =>
      tester.widget<Text>(text).style!;

  for (final (name, size) in const [
    ('a phone', Size(390, 844)),
    ('a tablet', Size(900, 1024)),
  ]) {
    testWidgets('on $name: that it stopped, what to do and why, and nothing '
        'to tap', (tester) async {
      useScreen(tester, size);
      await pumpApp(tester);

      await stop(tester, DeviceThreat.modified);

      expect(find.text('Home'), findsNothing);
      expect(find.text("Acme can't run on this device"), findsOneWidget);
      expect(
        find.textContaining('For your safety, Acme stops when the app'),
        findsOneWidget,
      );
      expect(find.text('Acme will close in a few seconds.'), findsOneWidget);
      expect(find.text('Reason: the app has been modified'), findsOneWidget);
      expect(find.byType(ButtonStyleButton), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      // One column in the middle, no wider than a form.
      final body = tester.getRect(find.textContaining('For your safety'));
      expect(body.width, lessThanOrEqualTo(380 - 56));
      expect(body.center.dx, moreOrLessEquals(size.width / 2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('in Arabic it reads right to left, in Arabic', (tester) async {
    await pumpApp(tester, language: 'ar');

    await stop(tester, DeviceThreat.modified);

    final title = find.text('لا يمكن تشغيل Acme على هذا الجهاز');
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(find.text('السبب: تم تعديل التطبيق'), findsOneWidget);
  });

  testWidgets('on an iPhone, in its words', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpApp(tester);

    await stop(tester, DeviceThreat.rooted);

    expect(find.text('Reason: the phone is jailbroken'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  group('the app closes', () {
    for (final threat in DeviceThreat.values) {
      testWidgets('${threat.closesAppAfter.inSeconds} s after it says '
          '${threat.name}', (tester) async {
        await pumpApp(tester);
        expect(parts.appExit.requests, isEmpty);

        await stop(tester, threat);

        expect(parts.appExit.requests, [threat.closesAppAfter]);
      });
    }

    testWidgets('or after the time the gate was given', (tester) async {
      await pumpApp(tester);

      parts.gate.stop(
        DeviceThreat.rooted,
        closesAfter: const Duration(minutes: 1),
      );
      await tester.pumpAndSettle();

      expect(parts.appExit.requests, [const Duration(minutes: 1)]);
    });

    testWidgets('once, however often the page is built', (tester) async {
      await pumpApp(tester);
      await stop(tester, DeviceThreat.hooked);

      useScreen(tester, const Size(320, 600));
      await tester.pumpAndSettle();

      expect(parts.appExit.requests, hasLength(1));
    });

    testWidgets('also when the page was open before the checks stopped it', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: DeviceBlockedPage(appName: 'Acme')),
      );
      expect(find.byType(Text), findsNothing);
      expect(parts.appExit.requests, isEmpty);

      await stop(tester, DeviceThreat.hooked);

      expect(find.text("Acme can't run on this device"), findsOneWidget);
      expect(parts.appExit.requests, [DeviceThreat.hooked.closesAppAfter]);
    });
  });

  group('it cannot be left', () {
    testWidgets('by the system\'s back', (tester) async {
      await pumpApp(tester);
      await stop(tester, DeviceThreat.hooked);
      final calls = watchPlatformCalls(tester);

      await pressSystemBack(tester);
      await pressSystemBack(tester);

      expect(find.text("Acme can't run on this device"), findsOneWidget);
      expect(
        calls.map((call) => call.method),
        isNot(contains('SystemNavigator.pop')),
      );
    });

    testWidgets('by anything the app asks for', (tester) async {
      final router = await pumpApp(tester);
      await stop(tester, DeviceThreat.hooked);

      for (final location in ['/home', '/splash']) {
        router.go(location);
        await tester.pumpAndSettle();
        expect(find.text("Acme can't run on this device"), findsOneWidget);
      }
    });
  });

  testWidgets('what is found after it does not change the reason given', (
    tester,
  ) async {
    await pumpApp(tester);
    await stop(tester, DeviceThreat.debugged);

    await stop(tester, DeviceThreat.modified);

    expect(
      find.text('Reason: a debugger is attached to the app'),
      findsOneWidget,
    );
  });

  testWidgets('a message the screen before it raised does not stay over it', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Home'));
    await tester.pump();
    expect(find.text('It failed.'), findsOneWidget);

    await stop(tester, DeviceThreat.hooked);

    expect(find.text('It failed.'), findsNothing);
  });

  testWidgets('a small phone with large text still shows all of it, by '
      'scrolling', (tester) async {
    useScreen(tester, const Size(320, 480), textScale: 2);
    await pumpApp(tester);

    await stop(tester, DeviceThreat.modified);

    expect(tester.takeException(), isNull);
    expect(find.byKey(_reason).hitTestable(), findsNothing);
    await tester.ensureVisible(find.byKey(_reason));
    await tester.pumpAndSettle();
    expect(find.byKey(_reason).hitTestable(), findsOneWidget);
  });

  group('without a style', () {
    for (final brightness in Brightness.values) {
      testWidgets('it takes the app\'s ${brightness.name} colours', (
        tester,
      ) async {
        final theme = ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal,
            brightness: brightness,
          ),
        );
        await pumpApp(tester, theme: theme);

        await stop(tester, DeviceThreat.modified);

        final scheme = theme.colorScheme;
        final icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.icon, Icons.gpp_bad_outlined);
        expect(icon.color, scheme.error);
        expect(
          styleOf(tester, find.text("Acme can't run on this device")).color,
          scheme.onSurface,
        );
        expect(
          styleOf(tester, find.byKey(_reason)).color,
          scheme.onSurfaceVariant,
        );
      });
    }
  });

  group('the app can change', () {
    testWidgets('the words of any threat, and leave the rest', (tester) async {
      await pumpApp(
        tester,
        route: deviceBlockedRoute(
          appName: 'Acme',
          texts:
              (threat, defaults) =>
                  defaults.copyWith(title: 'Stopped for ${threat.name}'),
        ),
      );

      await stop(tester, DeviceThreat.copied);

      expect(find.text('Stopped for copied'), findsOneWidget);
      expect(find.text('Acme will close in a few seconds.'), findsOneWidget);
    });

    testWidgets('the logo and the footer', (tester) async {
      await pumpApp(
        tester,
        route: deviceBlockedRoute(
          appName: 'Acme',
          logo: const Text('LOGO'),
          footer: const Text('Call 1234'),
        ),
      );

      await stop(tester, DeviceThreat.hooked);

      final mark = tester.getCenter(find.byIcon(Icons.gpp_bad_outlined)).dy;
      expect(tester.getCenter(find.text('LOGO')).dy, lessThan(mark));
      expect(
        tester.getCenter(find.text('Call 1234')).dy,
        greaterThan(tester.getCenter(find.byKey(_reason)).dy),
      );
    });

    testWidgets('whether it says why, and that it closes; it closes all the '
        'same', (tester) async {
      await pumpApp(
        tester,
        route: deviceBlockedRoute(
          appName: 'Acme',
          showClosing: false,
          showReason: false,
        ),
      );

      await stop(tester, DeviceThreat.hooked);

      expect(find.text("Acme can't run on this device"), findsOneWidget);
      expect(find.byKey(_closing), findsNothing);
      expect(find.byKey(_reason), findsNothing);
      expect(parts.appExit.requests, hasLength(1));
    });

    testWidgets('the mark, every line, the background and what is behind', (
      tester,
    ) async {
      const style = DeviceSafetyStyle(
        background: Color(0xFF101010),
        backdrop: _Backdrop.new,
        maxWidth: 300,
        padding: EdgeInsets.all(10),
        icon: Icons.lock,
        iconColor: Color(0xFF000001),
        iconBackground: Color(0xFF000002),
        titleStyle: TextStyle(color: Color(0xFF000003)),
        bodyStyle: TextStyle(color: Color(0xFF000004), fontSize: 18),
        closingStyle: TextStyle(color: Color(0xFF000005)),
        reasonStyle: TextStyle(color: Color(0xFF000006)),
      );
      await pumpApp(
        tester,
        route: deviceBlockedRoute(appName: 'Acme', style: style),
      );

      await stop(tester, DeviceThreat.hooked);

      final icon = tester.widget<Icon>(find.byIcon(Icons.lock));
      expect(icon.color, style.iconColor);
      final disc = tester.widget<Container>(
        find.ancestor(
          of: find.byIcon(Icons.lock),
          matching: find.byType(Container),
        ),
      );
      expect((disc.decoration! as BoxDecoration).color, style.iconBackground);

      final title = styleOf(tester, find.text("Acme can't run on this device"));
      expect(title.color, const Color(0xFF000003));
      expect(title.fontSize, 24, reason: 'only its colour was given');
      final body = find.textContaining('For your safety');
      expect(styleOf(tester, body).color, const Color(0xFF000004));
      expect(styleOf(tester, body).fontSize, 18);
      expect(tester.getSize(body).width, lessThanOrEqualTo(280));
      expect(
        styleOf(tester, find.byKey(_closing)).color,
        const Color(0xFF000005),
      );
      expect(
        styleOf(tester, find.byKey(_reason)).color,
        const Color(0xFF000006),
      );

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        style.background,
      );
      expect(
        find.descendant(of: find.byType(_Backdrop), matching: body),
        findsOneWidget,
      );
    });

    testWidgets('the whole page: it is told what to say, and is held and '
        'closed as the package\'s own', (tester) async {
      late DeviceBlockedDetails details;
      await pumpApp(
        tester,
        route: deviceBlockedRoute(
          appName: 'Acme',
          texts: (threat, defaults) => defaults.copyWith(title: 'Ours'),
          blockedBuilder: (context, given) {
            details = given;
            return Scaffold(body: Text('Own page: ${given.texts.title}'));
          },
        ),
      );

      await stop(tester, DeviceThreat.copied);
      await pressSystemBack(tester);

      expect(find.text('Own page: Ours'), findsOneWidget);
      expect(find.byType(DeviceBlockedView), findsNothing);
      expect(details.threat, DeviceThreat.copied);
      expect(details.closesAfter, const Duration(seconds: 10));
      expect(parts.appExit.requests, [const Duration(seconds: 10)]);
    });

    testWidgets('even a page of its own that fails to build does not keep '
        'the app open', (tester) async {
      await pumpApp(
        tester,
        route: deviceBlockedRoute(
          appName: 'Acme',
          blockedBuilder: (context, details) => throw StateError('broken'),
        ),
      );

      parts.gate.stop(DeviceThreat.hooked);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isStateError);
      expect(parts.appExit.requests, [const Duration(seconds: 2)]);
    });

    testWidgets('the path it is on', (tester) async {
      final router = GoRouter(
        initialLocation: '/home',
        refreshListenable: parts.gate,
        redirect: withDeviceSafety(splash: '/home', blockedPath: '/stopped'),
        routes: [
          deviceBlockedRoute(appName: 'Acme', path: '/stopped'),
          GoRoute(
            path: '/home',
            builder: (context, state) => const Scaffold(body: Text('Home')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));

      await stop(tester, DeviceThreat.hooked);

      expect(router.state.uri.path, '/stopped');
      expect(find.text("Acme can't run on this device"), findsOneWidget);
    });
  });
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
