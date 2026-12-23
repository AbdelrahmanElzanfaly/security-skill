/// Stand-ins for the parts of `device_safety` that reach the phone, for an
/// app's own tests. Not for the app: nothing in `lib/` imports it.
library;

export 'src/testing/device_safety_fakes.dart';
