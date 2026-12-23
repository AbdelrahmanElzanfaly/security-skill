import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'device_safety_style.dart';
import 'device_safety_texts.dart';

/// Builds the app's own sheet in place of the warning's, from what it has
/// to say.
typedef DeviceWarningBuilder =
    Widget Function(BuildContext context, DeviceWarningDetails details);

/// What the warning has to say, and how to close it.
class DeviceWarningDetails {
  const DeviceWarningDetails({required this.texts, required this.close});

  /// The words, the app's own where it gave any.
  final DeviceWarningTexts texts;

  /// Closes the warning; the customer goes on. A tap outside the sheet and
  /// the system's back do too.
  final VoidCallback close;
}

/// Says that the phone is rooted or jailbroken and what that means. It asks
/// nothing of the customer: its button closes it.
class DeviceWarningSheet extends StatelessWidget {
  const DeviceWarningSheet({
    super.key,
    required this.appName,
    required this.onDone,
    this.style,
    this.texts,
    this.warningBuilder,
  });

  final String appName;
  final VoidCallback onDone;
  final DeviceSafetyStyle? style;
  final DeviceWarningTextsOf? texts;
  final DeviceWarningBuilder? warningBuilder;

  /// The sheet's height above the home indicator: its title, four lines of
  /// text and the button.
  static const double _height = 300;

  @override
  Widget build(BuildContext context) {
    final defaults = DeviceWarningTexts.defaults(
      appName: appName,
      locale: Localizations.maybeLocaleOf(context),
      platform: defaultTargetPlatform,
    );
    final texts = this.texts?.call(defaults) ?? defaults;
    final warningBuilder = this.warningBuilder;
    if (warningBuilder != null) {
      return warningBuilder(
        context,
        DeviceWarningDetails(texts: texts, close: onDone),
      );
    }

    final style = DeviceSafetyStyle.of(context, this.style);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final words = Padding(
      padding: (style.warningPadding ??
              const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 24))
          .add(EdgeInsets.only(bottom: bottom)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The text scrolls when it is larger than its place, so the
          // button under it never leaves the sheet.
          Expanded(
            child: SingleChildScrollView(
              child: _Message(text: texts.body, style: style),
            ),
          ),
          const SizedBox(height: 16),
          style.warningButton?.call(label: texts.action, onPressed: onDone) ??
              _Button(label: texts.action, onPressed: onDone),
        ],
      ),
    );
    return SizedBox(
      height: _height + bottom,
      child:
          style.warningSheet?.call(
            title: texts.title,
            closeTooltip: texts.close,
            onClose: onDone,
            child: words,
          ) ??
          _Sheet(
            title: texts.title,
            closeTooltip: texts.close,
            onClose: onDone,
            style: style,
            child: words,
          ),
    );
  }
}

/// The mark on its disc, with the words beside it.
class _Message extends StatelessWidget {
  const _Message({required this.text, required this.style});

  final String text;
  final DeviceSafetyStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            // A theme has no colour for a warning.
            color:
                style.warningIconBackground ??
                (isDark ? const Color(0xFF3D2E12) : const Color(0xFFFFF3E0)),
            shape: BoxShape.circle,
          ),
          child: Icon(
            style.warningIcon ?? Icons.gpp_maybe_outlined,
            size: 20,
            color:
                style.warningIconColor ??
                (isDark ? const Color(0xFFFFB74D) : const Color(0xFF9A5B00)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ).merge(style.warningBodyStyle),
          ),
        ),
      ],
    );
  }
}

/// The warning's own surface: a grabber, the title with a cross beside it,
/// and [child] filling the rest.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.closeTooltip,
    required this.onClose,
    required this.style,
    required this.child,
  });

  final String title;
  final String closeTooltip;
  final VoidCallback onClose;
  final DeviceSafetyStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleFont = theme.textTheme.titleLarge;
    return Material(
      color: style.warningBackground ?? scheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: titleFont?.fontFamily,
                        fontFamilyFallback: titleFont?.fontFamilyFallback,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ).merge(style.warningTitleStyle),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  onPressed: onClose,
                  tooltip: closeTooltip,
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// The warning's own button, in the app's theme.
class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
    child: Text(label),
  );
}
