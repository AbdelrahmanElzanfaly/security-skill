import 'package:device_safety/device_safety.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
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
  Widget build(BuildContext context) => child;
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Text(label);
}

/// A style that says everything.
const _full = DeviceSafetyStyle(
  background: Color(0xFF000001),
  backdrop: _Backdrop.new,
  maxWidth: 300,
  padding: EdgeInsets.all(10),
  icon: Icons.lock,
  iconColor: Color(0xFF000002),
  iconBackground: Color(0xFF000003),
  titleStyle: TextStyle(fontSize: 30),
  bodyStyle: TextStyle(fontSize: 31),
  closingStyle: TextStyle(fontSize: 32),
  reasonStyle: TextStyle(fontSize: 33),
  warningBackground: Color(0xFF000004),
  warningPadding: EdgeInsets.all(11),
  warningIcon: Icons.warning,
  warningIconColor: Color(0xFF000005),
  warningIconBackground: Color(0xFF000006),
  warningTitleStyle: TextStyle(fontSize: 34),
  warningBodyStyle: TextStyle(fontSize: 35),
  warningSheet: _Sheet.new,
  warningButton: _Button.new,
);

void main() {
  const none = DeviceSafetyStyle();

  test('one style over another changes only what it says', () {
    expect(_full.merge(null), _full);
    expect(_full.merge(none), _full);
    expect(none.merge(_full), _full);
    expect(
      _full.merge(const DeviceSafetyStyle(maxWidth: 200)),
      _full.copyWith(maxWidth: 200),
    );
  });

  test('a line\'s colour alone leaves its size', () {
    const red = TextStyle(color: Color(0xFFFF0000));
    final merged = _full.merge(
      const DeviceSafetyStyle(
        titleStyle: red,
        bodyStyle: red,
        closingStyle: red,
        reasonStyle: red,
        warningTitleStyle: red,
        warningBodyStyle: red,
      ),
    );

    expect(
      [
        merged.titleStyle,
        merged.bodyStyle,
        merged.closingStyle,
        merged.reasonStyle,
        merged.warningTitleStyle,
        merged.warningBodyStyle,
      ].map((style) => (style!.fontSize, style.color)),
      [
        for (final size in const [30.0, 31.0, 32.0, 33.0, 34.0, 35.0])
          (size, const Color(0xFFFF0000)),
      ],
    );
  });

  test('two that say the same are equal, so a theme that holds one is not '
      'taken for a new theme', () {
    expect(_full.copyWith(), _full);
    expect(_full.copyWith().hashCode, _full.hashCode);
    expect(_full, isNot(none));
    expect(
      ThemeData(extensions: [_full.copyWith()]).extension<DeviceSafetyStyle>(),
      ThemeData(extensions: const [_full]).extension<DeviceSafetyStyle>(),
    );
  });

  test('from light to dark it ends as the other, blending on the way', () {
    const dark = DeviceSafetyStyle(
      background: Color(0xFFFFFFFF),
      icon: Icons.key,
    );

    expect(_full.lerp(null, 0.5), _full);
    expect(_full.lerp(_full, 0.5), _full);
    expect(_full.lerp(dark, 0).background, _full.background);
    expect(_full.lerp(dark, 1).background, dark.background);
    expect(_full.lerp(dark, 0.4).icon, Icons.lock);
    expect(_full.lerp(dark, 0.6).icon, Icons.key);
  });

  testWidgets('what a page is given goes over what the theme says', (
    tester,
  ) async {
    late DeviceSafetyStyle fromTheme;
    late DeviceSafetyStyle given;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [_full]),
        home: Builder(
          builder: (context) {
            fromTheme = DeviceSafetyStyle.of(context);
            given = DeviceSafetyStyle.of(
              context,
              const DeviceSafetyStyle(icon: Icons.key),
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(fromTheme, _full);
    expect(given, _full.copyWith(icon: Icons.key));
  });
}
