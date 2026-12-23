import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';

import '../checks/device_safety_gate.dart';

/// Where the blocked page is, unless the app gives it another path: the
/// same one to [withDeviceSafety] and to the page's route.
const deviceBlockedPath = '/device-blocked';

/// The router's outermost redirect: once the device's checks stopped the
/// app ([DeviceSafetyGate.isStopped]), every location, a link into the app
/// included, is the blocked page, signed in or not, for the rest of this
/// run. Nothing else opens that page: asked for while the app runs, it is
/// [splash], the path of the app's first screen. Everything else is
/// [guard]'s to decide; without one, every location opens as asked.
///
/// The router listens to the gate for it (`refreshListenable`), and has the
/// blocked page's route among its own.
GoRouterRedirect withDeviceSafety({
  required String splash,
  GoRouterRedirect? guard,
  String blockedPath = deviceBlockedPath,
}) => (context, state) {
  final isBlockedPage = state.uri.path == blockedPath;
  if (GetIt.instance<DeviceSafetyGate>().isStopped) {
    return isBlockedPage ? null : blockedPath;
  }
  if (isBlockedPage) return splash;
  return guard?.call(context, state);
};

/// The router's redirect while the device's checks have not had their say
/// yet ([DeviceSafetyGate.isSettled]): every location is [splash], which
/// waits for them ([DeviceSafetyGate.settled]) and then sends the launch
/// on. A launch by a link opens its screen without the splash, so without
/// this one sign-in or the app would show before the checks. Once they
/// have, everything is [guard]'s to decide.
///
/// Apart from [withDeviceSafety], so that an app can put between the two a
/// guard that may show its own screen meanwhile, such as one for a build
/// too old to use, or one that keeps the link for later.
GoRouterRedirect withDeviceChecks({
  required String splash,
  GoRouterRedirect? guard,
}) => (context, state) {
  if (!GetIt.instance<DeviceSafetyGate>().isSettled) {
    return state.uri.path == splash ? null : splash;
  }
  return guard?.call(context, state);
};
