import 'package:equatable/equatable.dart';
import 'package:material_ui/material_ui.dart';

/// Puts [child], the blocked page, on a backdrop of the app's: a picture, a
/// gradient, or a widget of its own (`MyBackdrop.new`).
typedef DeviceSafetyBackdrop = Widget Function({required Widget child});

/// The surface the warning is on, with [title] and a way to close it above
/// [child], which fills the rest: the app's own sheet (`MySheet.new`).
typedef DeviceSafetySheet =
    Widget Function({
      required String title,
      required String closeTooltip,
      required VoidCallback onClose,
      required Widget child,
    });

/// The warning's button: the app's own (`MyButton.new`).
typedef DeviceSafetyButton =
    Widget Function({required String label, required VoidCallback onPressed});

/// How the blocked page and the warning look. All of it can be left out:
/// what is null comes from the app's theme, so both follow its colours, its
/// font and its dark mode.
///
/// Given to one of them as `style`, or to both at once as an extension of
/// the app's theme, one for light and one for dark:
///
/// ```dart
/// ThemeData(extensions: const [DeviceSafetyStyle(iconColor: Colors.red)])
/// ```
///
/// What is given as `style` goes over what the theme's extension says. The
/// text styles go over the page's own one property at a time, so
/// `TextStyle(color: Colors.red)` changes a line's colour and leaves its
/// size.
class DeviceSafetyStyle extends ThemeExtension<DeviceSafetyStyle>
    with Equatable {
  const DeviceSafetyStyle({
    this.background,
    this.backdrop,
    this.maxWidth,
    this.padding,
    this.icon,
    this.iconColor,
    this.iconBackground,
    this.titleStyle,
    this.bodyStyle,
    this.closingStyle,
    this.reasonStyle,
    this.warningBackground,
    this.warningPadding,
    this.warningIcon,
    this.warningIconColor,
    this.warningIconBackground,
    this.warningTitleStyle,
    this.warningBodyStyle,
    this.warningSheet,
    this.warningButton,
  });

  /// [style] over what the theme's extension says, for a widget at
  /// [context].
  static DeviceSafetyStyle of(
    BuildContext context, [
    DeviceSafetyStyle? style,
  ]) => (Theme.of(context).extension<DeviceSafetyStyle>() ??
          const DeviceSafetyStyle())
      .merge(style);

  /// The blocked page's colour; the theme's `scaffoldBackgroundColor` when
  /// null.
  final Color? background;

  /// Drawn over [background], behind what the page says.
  final DeviceSafetyBackdrop? backdrop;

  /// The widest the page's column gets; 380 when null.
  final double? maxWidth;

  /// Around the page's column; 28 on every side when null.
  final EdgeInsetsGeometry? padding;

  /// The mark at the top of the page, its colour and its disc's; a crossed
  /// shield in the theme's error colours when null.
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackground;

  /// The page's lines, from the top.
  final TextStyle? titleStyle;
  final TextStyle? bodyStyle;
  final TextStyle? closingStyle;
  final TextStyle? reasonStyle;

  /// The colour of the warning's own sheet; the theme's surface when null.
  /// A [warningSheet] of the app's brings its own.
  final Color? warningBackground;

  /// Around the warning's words and its button, above the home indicator, so
  /// they stand in line with the title of a [warningSheet] of the app's; 20
  /// at the sides and 24 at the bottom when null.
  final EdgeInsetsGeometry? warningPadding;

  /// The mark beside the warning's words, its colour and its disc's; a
  /// shield in amber when null.
  final IconData? warningIcon;
  final Color? warningIconColor;
  final Color? warningIconBackground;

  /// The warning's title, unless a [warningSheet] of the app's draws it, and
  /// its words.
  final TextStyle? warningTitleStyle;
  final TextStyle? warningBodyStyle;

  /// The app's own sheet and button, in place of the warning's.
  final DeviceSafetySheet? warningSheet;
  final DeviceSafetyButton? warningButton;

  /// This one with everything [other] gives in place of its own; text
  /// styles one property at a time.
  DeviceSafetyStyle merge(DeviceSafetyStyle? other) {
    if (other == null) return this;
    return copyWith(
      background: other.background,
      backdrop: other.backdrop,
      maxWidth: other.maxWidth,
      padding: other.padding,
      icon: other.icon,
      iconColor: other.iconColor,
      iconBackground: other.iconBackground,
      titleStyle: titleStyle?.merge(other.titleStyle) ?? other.titleStyle,
      bodyStyle: bodyStyle?.merge(other.bodyStyle) ?? other.bodyStyle,
      closingStyle:
          closingStyle?.merge(other.closingStyle) ?? other.closingStyle,
      reasonStyle: reasonStyle?.merge(other.reasonStyle) ?? other.reasonStyle,
      warningBackground: other.warningBackground,
      warningPadding: other.warningPadding,
      warningIcon: other.warningIcon,
      warningIconColor: other.warningIconColor,
      warningIconBackground: other.warningIconBackground,
      warningTitleStyle:
          warningTitleStyle?.merge(other.warningTitleStyle) ??
          other.warningTitleStyle,
      warningBodyStyle:
          warningBodyStyle?.merge(other.warningBodyStyle) ??
          other.warningBodyStyle,
      warningSheet: other.warningSheet,
      warningButton: other.warningButton,
    );
  }

  @override
  DeviceSafetyStyle copyWith({
    Color? background,
    DeviceSafetyBackdrop? backdrop,
    double? maxWidth,
    EdgeInsetsGeometry? padding,
    IconData? icon,
    Color? iconColor,
    Color? iconBackground,
    TextStyle? titleStyle,
    TextStyle? bodyStyle,
    TextStyle? closingStyle,
    TextStyle? reasonStyle,
    Color? warningBackground,
    EdgeInsetsGeometry? warningPadding,
    IconData? warningIcon,
    Color? warningIconColor,
    Color? warningIconBackground,
    TextStyle? warningTitleStyle,
    TextStyle? warningBodyStyle,
    DeviceSafetySheet? warningSheet,
    DeviceSafetyButton? warningButton,
  }) => DeviceSafetyStyle(
    background: background ?? this.background,
    backdrop: backdrop ?? this.backdrop,
    maxWidth: maxWidth ?? this.maxWidth,
    padding: padding ?? this.padding,
    icon: icon ?? this.icon,
    iconColor: iconColor ?? this.iconColor,
    iconBackground: iconBackground ?? this.iconBackground,
    titleStyle: titleStyle ?? this.titleStyle,
    bodyStyle: bodyStyle ?? this.bodyStyle,
    closingStyle: closingStyle ?? this.closingStyle,
    reasonStyle: reasonStyle ?? this.reasonStyle,
    warningBackground: warningBackground ?? this.warningBackground,
    warningPadding: warningPadding ?? this.warningPadding,
    warningIcon: warningIcon ?? this.warningIcon,
    warningIconColor: warningIconColor ?? this.warningIconColor,
    warningIconBackground: warningIconBackground ?? this.warningIconBackground,
    warningTitleStyle: warningTitleStyle ?? this.warningTitleStyle,
    warningBodyStyle: warningBodyStyle ?? this.warningBodyStyle,
    warningSheet: warningSheet ?? this.warningSheet,
    warningButton: warningButton ?? this.warningButton,
  );

  /// Blends the colours, the text styles and the sizes; what cannot be
  /// blended switches halfway.
  @override
  DeviceSafetyStyle lerp(DeviceSafetyStyle? other, double t) {
    if (other == null) return this;
    final nearest = t < 0.5 ? this : other;
    return DeviceSafetyStyle(
      background: Color.lerp(background, other.background, t),
      backdrop: nearest.backdrop,
      maxWidth: nearest.maxWidth,
      padding: EdgeInsetsGeometry.lerp(padding, other.padding, t),
      icon: nearest.icon,
      iconColor: Color.lerp(iconColor, other.iconColor, t),
      iconBackground: Color.lerp(iconBackground, other.iconBackground, t),
      titleStyle: TextStyle.lerp(titleStyle, other.titleStyle, t),
      bodyStyle: TextStyle.lerp(bodyStyle, other.bodyStyle, t),
      closingStyle: TextStyle.lerp(closingStyle, other.closingStyle, t),
      reasonStyle: TextStyle.lerp(reasonStyle, other.reasonStyle, t),
      warningBackground: Color.lerp(
        warningBackground,
        other.warningBackground,
        t,
      ),
      warningPadding: EdgeInsetsGeometry.lerp(
        warningPadding,
        other.warningPadding,
        t,
      ),
      warningIcon: nearest.warningIcon,
      warningIconColor: Color.lerp(warningIconColor, other.warningIconColor, t),
      warningIconBackground: Color.lerp(
        warningIconBackground,
        other.warningIconBackground,
        t,
      ),
      warningTitleStyle: TextStyle.lerp(
        warningTitleStyle,
        other.warningTitleStyle,
        t,
      ),
      warningBodyStyle: TextStyle.lerp(
        warningBodyStyle,
        other.warningBodyStyle,
        t,
      ),
      warningSheet: nearest.warningSheet,
      warningButton: nearest.warningButton,
    );
  }

  @override
  List<Object?> get props => [
    background,
    backdrop,
    maxWidth,
    padding,
    icon,
    iconColor,
    iconBackground,
    titleStyle,
    bodyStyle,
    closingStyle,
    reasonStyle,
    warningBackground,
    warningPadding,
    warningIcon,
    warningIconColor,
    warningIconBackground,
    warningTitleStyle,
    warningBodyStyle,
    warningSheet,
    warningButton,
  ];
}
