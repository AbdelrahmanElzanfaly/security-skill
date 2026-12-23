import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../ui/device_blocked_page.dart';
import '../ui/device_safety_style.dart';
import '../ui/device_safety_texts.dart';
import 'device_safety_guard.dart';

/// The blocked page's route, for a router whose redirect is
/// `withDeviceSafety`: it holds every location here once the device's checks
/// stopped the app, and nothing else opens it.
///
/// It goes among the router's own routes, outside any shell, so the page
/// covers the whole screen. [path] is what `withDeviceSafety` was given as
/// `blockedPath`, where the app changed it. The rest is what
/// [DeviceBlockedPage] takes.
GoRoute deviceBlockedRoute({
  required String appName,
  String path = deviceBlockedPath,
  Widget? logo,
  DeviceSafetyStyle? style,
  DeviceBlockedTextsOf? texts,
  Widget? footer,
  bool showClosing = true,
  bool showReason = true,
  DeviceBlockedBuilder? blockedBuilder,
}) => GoRoute(
  path: path,
  builder:
      (context, state) => DeviceBlockedPage(
        appName: appName,
        logo: logo,
        style: style,
        texts: texts,
        footer: footer,
        showClosing: showClosing,
        showReason: showReason,
        blockedBuilder: blockedBuilder,
      ),
);
