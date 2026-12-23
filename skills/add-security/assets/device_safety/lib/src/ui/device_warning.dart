import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../checks/device_safety_warning.dart';
import 'device_safety_style.dart';
import 'device_safety_texts.dart';
import 'device_warning_sheet.dart';

/// Opens the warning that the phone is rooted or jailbroken, over the whole
/// app, a tab bar included, and completes once it is closed: by its button,
/// its cross, a tap outside it or the system's back.
///
/// [DeviceWarning] opens it when it is due. This opens it whenever it is
/// called, for an app with rules of its own about when.
Future<void> showDeviceWarning(
  BuildContext context, {
  required String appName,
  DeviceSafetyStyle? style,
  DeviceWarningTextsOf? texts,
  DeviceWarningBuilder? warningBuilder,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  // The sheet draws its own surface.
  backgroundColor: Colors.transparent,
  elevation: 0,
  builder:
      (sheetContext) => DeviceWarningSheet(
        appName: appName,
        style: style,
        texts: texts,
        warningBuilder: warningBuilder,
        onDone: () => Navigator.of(sheetContext).pop(),
      ),
);

/// Wraps a screen the warning that the phone is rooted or jailbroken may
/// open over: one where nothing is under way that a sheet could interrupt,
/// such as the first screen and sign-in.
///
/// Only in a build that does not stop for it
/// (`DeviceSafetySettings.stopsOnUnsafeDevice`). It opens once in each run
/// of the app, whichever screen it opens over: when the checks find the
/// phone rooted while [child] is on show with nothing over it, or else the
/// next time it is (first opened, back from another tab or a screen over it,
/// or once a sheet over it closes).
class DeviceWarning extends StatefulWidget {
  const DeviceWarning({
    super.key,
    required this.appName,
    required this.child,
    this.style,
    this.texts,
    this.warningBuilder,
  });

  /// The app's name in the words the warning comes with.
  final String appName;

  final Widget child;
  final DeviceSafetyStyle? style;

  /// The app's own words, where they are not the ones it comes with.
  final DeviceWarningTextsOf? texts;

  /// The app's own sheet in place of the warning's.
  final DeviceWarningBuilder? warningBuilder;

  @override
  State<DeviceWarning> createState() => _DeviceWarningState();
}

class _DeviceWarningState extends State<DeviceWarning> {
  final DeviceSafetyWarning _warning = GetIt.instance<DeviceSafetyWarning>();

  /// The screen is the one on show, with nothing over it: a tab shell and
  /// the navigator turn tickers off for a tab that is not open and for a
  /// screen under another, and its route is not the current one while a
  /// sheet is open over it.
  bool _isOnShow = false;

  /// The warning is open: nothing asks for a second one over it.
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _warning.addListener(_offer);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasOnShow = _isOnShow;
    _isOnShow =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    // Not while the tree is being built: a sheet cannot open then.
    if (_isOnShow && !wasOnShow) scheduleMicrotask(_offer);
  }

  @override
  void dispose() {
    _warning.removeListener(_offer);
    super.dispose();
  }

  Future<void> _offer() async {
    if (!mounted || !_warning.isOwed || _isOpen || !_isOnShow) return;
    _isOpen = true;
    _warning.markShown();
    await showDeviceWarning(
      context,
      appName: widget.appName,
      style: widget.style,
      texts: widget.texts,
      warningBuilder: widget.warningBuilder,
    );
    _isOpen = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
