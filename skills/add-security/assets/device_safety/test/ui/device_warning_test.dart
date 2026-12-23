import 'package:device_safety/device_safety.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/package_app.dart';

void main() {
  late PageParts parts;

  setUp(() => parts = PageParts());

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await parts.dispose();
  });

  final sheet = find.byType(DeviceWarningSheet);
  final understand = find.widgetWithText(FilledButton, 'I understand');

  /// The device's checks find the phone rooted.
  Future<void> findRooted(WidgetTester tester) async {
    parts.warning.raise();
    await tester.pumpAndSettle();
  }

  /// A screen the warning may open over, in a navigator of its own under a
  /// bar, as a tab is. [onShow] turns its tickers on and off, as a tab shell
  /// does for a tab that is not open. Tapping it opens another sheet.
  Future<void> pumpScreen(
    WidgetTester tester, {
    String language = 'en',
    ThemeData? theme,
    ValueNotifier<bool>? onShow,
    String name = 'Home',
    DeviceSafetyStyle? style,
    DeviceWarningTextsOf? texts,
    DeviceWarningBuilder? warningBuilder,
  }) async {
    final shown = onShow ?? ValueNotifier(true);
    if (onShow == null) addTearDown(shown.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: Locale(language),
        supportedLocales: testLocales,
        localizationsDelegates: testLocalizations,
        home: Scaffold(
          bottomNavigationBar: const SizedBox(
            height: 56,
            child: Center(child: Text('Tab bar')),
          ),
          body: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder:
                (context, isShown, child) =>
                    TickerMode(enabled: isShown, child: child!),
            child: Navigator(
              onGenerateRoute:
                  (settings) => MaterialPageRoute<void>(
                    settings: settings,
                    builder:
                        (context) => DeviceWarning(
                          key: ValueKey(name),
                          appName: 'Acme',
                          style: style,
                          texts: texts,
                          warningBuilder: warningBuilder,
                          child: Scaffold(
                            body: Center(
                              child: TextButton(
                                onPressed:
                                    () => showModalBottomSheet<void>(
                                      context: context,
                                      builder:
                                          (context) => const SizedBox(
                                            height: 200,
                                            child: Text('Another sheet'),
                                          ),
                                    ),
                                child: Text(name),
                              ),
                            ),
                          ),
                        ),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, size) in const [
    ('a phone', Size(390, 844)),
    ('a tablet', Size(900, 1024)),
  ]) {
    testWidgets('on $name: a sheet says the phone is rooted and what it '
        'means, over the screen and the tab bar', (tester) async {
      useScreen(tester, size);
      parts.warning.raise();

      await pumpScreen(tester);

      expect(find.text('This phone is rooted'), findsOneWidget);
      expect(find.textContaining('away from Acme'), findsOneWidget);
      expect(understand, findsOneWidget);
      expect(find.text('Home'), findsOneWidget, reason: 'still under it');
      expect(find.text('Tab bar').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('in Arabic it reads right to left, in Arabic', (tester) async {
    parts.warning.raise();

    await pumpScreen(tester, language: 'ar');

    expect(find.text('تم كسر حماية هذا الهاتف'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'فهمت'), findsOneWidget);
    expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
  });

  testWidgets('on an iPhone the word is jailbroken', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    parts.warning.raise();

    await pumpScreen(tester);

    expect(find.text('This phone is jailbroken'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a phone that is not rooted sees none; checks that say so '
      'later open it then', (tester) async {
    await pumpScreen(tester);
    expect(sheet, findsNothing);

    await findRooted(tester);

    expect(sheet, findsOneWidget);
  });

  for (final (name, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('its button', (tester) => tester.tap(understand)),
    ('the cross', (tester) => tester.tap(find.byTooltip('Close'))),
    ('a tap outside', (tester) => tester.tapAt(const Offset(20, 20))),
    ('the system\'s back', pressSystemBack),
  ]) {
    testWidgets('$name closes it, and the customer goes on', (tester) async {
      parts.warning.raise();
      await pumpScreen(tester);

      await leave(tester);
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      expect(find.text('Home').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('told once in a run: not on coming back to the screen, nor '
      'when the checks say it again, nor on another screen', (tester) async {
    final onShow = ValueNotifier(true);
    addTearDown(onShow.dispose);
    parts.warning.raise();
    await pumpScreen(tester, onShow: onShow);
    await tester.tap(understand);
    await tester.pumpAndSettle();

    onShow.value = false;
    await tester.pumpAndSettle();
    onShow.value = true;
    await tester.pumpAndSettle();
    await findRooted(tester);
    expect(sheet, findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpScreen(tester, name: 'Sign-in');
    expect(find.text('Sign-in'), findsOneWidget);
    expect(sheet, findsNothing);
  });

  testWidgets('a screen that is not on show opens nothing; it opens once the '
      'screen is back', (tester) async {
    final onShow = ValueNotifier(false);
    addTearDown(onShow.dispose);
    await pumpScreen(tester, onShow: onShow);

    await findRooted(tester);
    expect(sheet, findsNothing);
    expect(parts.warning.isOwed, isTrue);

    onShow.value = true;
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(parts.warning.isOwed, isFalse);
  });

  testWidgets('it waits for a sheet that is open over the screen, and opens '
      'when that one closes', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    await findRooted(tester);
    expect(find.text('Another sheet'), findsOneWidget);
    expect(sheet, findsNothing);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('Another sheet'), findsNothing);
    expect(sheet, findsOneWidget);
  });

  testWidgets('an app can open it whenever it likes', (tester) async {
    await pumpScreen(tester);

    var isClosed = false;
    showDeviceWarning(
      tester.element(find.text('Home')),
      appName: 'Acme',
    ).then((_) => isClosed = true);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(isClosed, isFalse);

    await tester.tap(understand);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(isClosed, isTrue);
  });

  testWidgets('a screen that is gone hears of nothing', (tester) async {
    await pumpScreen(tester);
    await tester.pumpWidget(const SizedBox.shrink());

    await findRooted(tester);

    expect(tester.takeException(), isNull);
    expect(parts.warning.isOwed, isTrue);
  });

  testWidgets('a small phone with large text keeps the button in the sheet: '
      'the words scroll above it', (tester) async {
    useScreen(tester, const Size(320, 568), textScale: 2);
    parts.warning.raise();

    await pumpScreen(tester);

    expect(tester.takeException(), isNull);
    expect(understand.hitTestable(), findsOneWidget);
    final words = tester.state<ScrollableState>(
      find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    expect(words.position.maxScrollExtent, greaterThan(0));
  });

  group('the app can change', () {
    testWidgets('the words and the look', (tester) async {
      parts.warning.raise();

      await pumpScreen(
        tester,
        texts: (defaults) => defaults.copyWith(title: 'Careful'),
        style: const DeviceSafetyStyle(
          warningBackground: Color(0xFF000001),
          warningIcon: Icons.warning,
          warningIconColor: Color(0xFF000002),
          warningIconBackground: Color(0xFF000003),
          warningTitleStyle: TextStyle(color: Color(0xFF000004)),
          warningBodyStyle: TextStyle(color: Color(0xFF000005)),
        ),
      );

      final title = tester.widget<Text>(find.text('Careful'));
      expect(title.style!.color, const Color(0xFF000004));
      expect(title.style!.fontSize, 20);
      expect(
        tester.widget<Text>(find.textContaining('Rooting')).style!.color,
        const Color(0xFF000005),
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.warning)).color,
        const Color(0xFF000002),
      );
      expect(
        tester
            .widgetList<Material>(
              find.descendant(of: sheet, matching: find.byType(Material)),
            )
            .first
            .color,
        const Color(0xFF000001),
      );
    });

    testWidgets('the sheet and the button, for its own', (tester) async {
      parts.warning.raise();

      await pumpScreen(
        tester,
        // As an app gives it to both pages at once.
        theme: ThemeData(
          extensions: const [
            DeviceSafetyStyle(
              warningSheet: _Sheet.new,
              warningButton: _Button.new,
            ),
          ],
        ),
      );

      expect(find.text('Sheet: This phone is rooted'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      await tester.tap(find.text('Button: I understand'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets('the whole of it: it is told what to say and how to close', (
      tester,
    ) async {
      parts.warning.raise();

      await pumpScreen(
        tester,
        warningBuilder:
            (context, details) => TextButton(
              onPressed: details.close,
              child: Text('Own: ${details.texts.title}'),
            ),
      );
      await tester.tap(find.text('Own: This phone is rooted'));
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      expect(find.text('Home').hitTestable(), findsOneWidget);
    });
  });
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.closeTooltip,
    required this.onClose,
    required this.child,
  });

  final String title;
  final String closeTooltip;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    child: Column(children: [Text('Sheet: $title'), Expanded(child: child)]),
  );
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: onPressed, child: Text('Button: $label'));
}
