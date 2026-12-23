import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../checks/device_safety_gate.dart';
import 'device_blocked_page.dart';
import 'device_safety_style.dart';
import 'device_safety_texts.dart';

/// The blocked page for an app that does not use `go_router`, or would
/// rather leave its router alone:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) =>
///       DeviceSafetyCover(appName: 'My app', child: child),
/// )
/// ```
///
/// It shows [splash] until the device's checks have had their say, then
/// [child], the app. Once they stop the app it takes the whole of it away
/// and shows [DeviceBlockedPage] in its place, which it hands everything
/// else it is given.
class DeviceSafetyCover extends StatefulWidget {
  const DeviceSafetyCover({
    super.key,
    required this.appName,
    required this.child,
    this.splash,
    this.logo,
    this.style,
    this.texts,
    this.footer,
    this.showClosing = true,
    this.showReason = true,
    this.blockedBuilder,
  });

  final String appName;

  /// The app, as `MaterialApp.builder` gives it.
  final Widget? child;

  /// What shows until the checks have had their say, the first seconds of a
  /// run; the blocked page's background and [logo] when null.
  final Widget? splash;

  final Widget? logo;
  final DeviceSafetyStyle? style;
  final DeviceBlockedTextsOf? texts;
  final Widget? footer;
  final bool showClosing;
  final bool showReason;
  final DeviceBlockedBuilder? blockedBuilder;

  @override
  State<DeviceSafetyCover> createState() => _DeviceSafetyCoverState();
}

class _DeviceSafetyCoverState extends State<DeviceSafetyCover> {
  final DeviceSafetyGate _gate = GetIt.instance<DeviceSafetyGate>();

  @override
  void initState() {
    super.initState();
    _gate.addListener(_onChanged);
    if (!_gate.isSettled) _gate.settled.then((_) => _onChanged());
  }

  @override
  void dispose() {
    _gate.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_gate.isStopped) {
      return _KeepsBack(
        child: DeviceBlockedPage(
          appName: widget.appName,
          logo: widget.logo,
          style: widget.style,
          texts: widget.texts,
          footer: widget.footer,
          showClosing: widget.showClosing,
          showReason: widget.showReason,
          blockedBuilder: widget.blockedBuilder,
        ),
      );
    }
    if (!_gate.isSettled) {
      return widget.splash ?? _Splash(logo: widget.logo, style: widget.style);
    }
    return widget.child ?? const SizedBox.shrink();
  }
}

/// The blocked page's background, with the app's logo.
class _Splash extends StatelessWidget {
  const _Splash({required this.logo, required this.style});

  final Widget? logo;
  final DeviceSafetyStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = DeviceSafetyStyle.of(context, this.style);
    final page = Center(child: logo);
    return Scaffold(
      backgroundColor: style.background,
      body: style.backdrop?.call(child: page) ?? page,
    );
  }
}

/// Keeps the system's back from doing anything over [child].
///
/// The page is not in a navigator here, so its `PopScope` hears of no back:
/// without this, one would leave the app.
class _KeepsBack extends StatefulWidget {
  const _KeepsBack({required this.child});

  final Widget child;

  @override
  State<_KeepsBack> createState() => _KeepsBackState();
}

class _KeepsBackState extends State<_KeepsBack> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Android asks the app about a back only while something says it will
    // take it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        const NavigationNotification(canHandlePop: true).dispatch(context);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async => true;

  @override
  Widget build(BuildContext context) => widget.child;
}
