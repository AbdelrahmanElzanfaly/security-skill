import 'package:material_ui/material_ui.dart';

import 'device_safety_style.dart';
import 'device_safety_texts.dart';

/// What the blocked page looks like: one centred column, with no way back
/// and nothing to tap. It scrolls where the words are larger than the
/// screen.
///
/// Only the look: `DeviceBlockedPage` is what holds the customer on it and
/// closes the app.
class DeviceBlockedView extends StatelessWidget {
  const DeviceBlockedView({
    super.key,
    required this.texts,
    this.style,
    this.logo,
    this.footer,
    this.showClosing = true,
    this.showReason = true,
  });

  final DeviceBlockedTexts texts;
  final DeviceSafetyStyle? style;

  /// Above the mark, such as the app's logo.
  final Widget? logo;

  /// Under the last line, such as how to reach support.
  final Widget? footer;

  final bool showClosing;
  final bool showReason;

  @override
  Widget build(BuildContext context) {
    final style = DeviceSafetyStyle.of(context, this.style);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleFont = theme.textTheme.headlineSmall;
    final logo = this.logo;
    final footer = this.footer;

    final page = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: style.maxWidth ?? 380),
            child: Padding(
              padding: style.padding ?? const EdgeInsetsDirectional.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (logo != null) ...[
                    Center(child: logo),
                    const SizedBox(height: 32),
                  ],
                  _Mark(
                    icon: style.icon ?? Icons.gpp_bad_outlined,
                    color: style.iconColor ?? scheme.error,
                    background: style.iconBackground ?? scheme.errorContainer,
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: Text(
                      texts.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: titleFont?.fontFamily,
                        fontFamilyFallback: titleFont?.fontFamilyFallback,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ).merge(style.titleStyle),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    texts.body,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ).merge(style.bodyStyle),
                  ),
                  if (showClosing) ...[
                    const SizedBox(height: 16),
                    Text(
                      texts.closing,
                      key: const Key('device-blocked-closing'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ).merge(style.closingStyle),
                    ),
                  ],
                  if (showReason) ...[
                    const SizedBox(height: 16),
                    Text(
                      texts.reason,
                      key: const Key('device-blocked-reason'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ).merge(style.reasonStyle),
                    ),
                  ],
                  if (footer != null) ...[const SizedBox(height: 28), footer],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: style.background,
      body: style.backdrop?.call(child: page) ?? page,
    );
  }
}

/// The mark at the top: an icon on a tinted disc.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, size: 44, color: color),
    ),
  );
}
