import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../checks/app_exit.dart';
import '../checks/device_safety_gate.dart';
import '../checks/device_threat.dart';
import 'device_blocked_view.dart';
import 'device_safety_style.dart';
import 'device_safety_texts.dart';

/// Builds the app's own page in place of the blocked one, from what it has
/// to say.
typedef DeviceBlockedBuilder =
    Widget Function(BuildContext context, DeviceBlockedDetails details);

/// What a blocked page has to say.
class DeviceBlockedDetails extends Equatable {
  const DeviceBlockedDetails({
    required this.threat,
    required this.texts,
    required this.closesAfter,
  });

  /// What the app stopped for.
  final DeviceThreat threat;

  /// The words for it, the app's own where it gave any.
  final DeviceBlockedTexts texts;

  /// How long after the page opened the app closes.
  final Duration closesAfter;

  @override
  List<Object?> get props => [threat, texts, closesAfter];
}

/// The page that takes the app's place once the device's checks stopped it:
/// that it stopped, what to do about it, and why.
///
/// Whatever it looks like, the app's own page ([blockedBuilder]) included,
/// it cannot be left, and the app closes by itself after the time the gate
/// gives (`DeviceSafetyGate.closesAfter`): both are done around what it
/// shows. Nothing in this run undoes it.
///
/// An app reaches it by `deviceBlockedRoute` or `DeviceSafetyCover`.
class DeviceBlockedPage extends StatefulWidget {
  const DeviceBlockedPage({
    super.key,
    required this.appName,
    this.logo,
    this.style,
    this.texts,
    this.footer,
    this.showClosing = true,
    this.showReason = true,
    this.blockedBuilder,
  });

  /// The app's name in the words the page comes with.
  final String appName;

  /// Above the mark, such as the app's logo.
  final Widget? logo;

  final DeviceSafetyStyle? style;

  /// The app's own words, where they are not the ones it comes with.
  final DeviceBlockedTextsOf? texts;

  /// Under the last line, such as how to reach support.
  final Widget? footer;

  /// Whether it says that the app is about to close, which it does either
  /// way.
  final bool showClosing;

  /// Whether it names the check that stopped the app.
  final bool showReason;

  /// The app's own page in place of this one.
  final DeviceBlockedBuilder? blockedBuilder;

  @override
  State<DeviceBlockedPage> createState() => _DeviceBlockedPageState();
}

class _DeviceBlockedPageState extends State<DeviceBlockedPage> {
  final DeviceSafetyGate _gate = GetIt.instance<DeviceSafetyGate>();
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _gate.addListener(_onStopped);
    _close();
    // A message the screen before this one raised would stay over it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    });
  }

  @override
  void dispose() {
    _gate.removeListener(_onStopped);
    super.dispose();
  }

  void _onStopped() => setState(_close);

  /// Closes the app once the gate says when. Asked for before anything is
  /// drawn, so nothing the page shows can keep the app open.
  void _close() {
    final closesAfter = _gate.closesAfter;
    if (closesAfter == null || _isClosing) return;
    _isClosing = true;
    GetIt.instance<AppExit>().after(closesAfter);
  }

  @override
  Widget build(BuildContext context) {
    final threat = _gate.stoppedBy;
    final closesAfter = _gate.closesAfter;
    // Opened while the app runs: there is nothing to say, and the app stays.
    if (threat == null || closesAfter == null) return const Scaffold();

    final defaults = DeviceBlockedTexts.defaults(
      threat,
      appName: widget.appName,
      locale: Localizations.maybeLocaleOf(context),
      platform: defaultTargetPlatform,
    );
    final texts = widget.texts?.call(threat, defaults) ?? defaults;
    final blockedBuilder = widget.blockedBuilder;
    return PopScope(
      canPop: false,
      child:
          blockedBuilder != null
              ? blockedBuilder(
                context,
                DeviceBlockedDetails(
                  threat: threat,
                  texts: texts,
                  closesAfter: closesAfter,
                ),
              )
              : DeviceBlockedView(
                texts: texts,
                style: widget.style,
                logo: widget.logo,
                footer: widget.footer,
                showClosing: widget.showClosing,
                showReason: widget.showReason,
              ),
    );
  }
}
