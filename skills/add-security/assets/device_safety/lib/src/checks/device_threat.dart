/// What the device's checks can find wrong with this run of the app.
///
/// What the app does about each is the build's to say
/// (`DeviceSafetySettings.stopsFor`).
enum DeviceThreat {
  /// A tool is changing the app while it runs, as Frida or Xposed do.
  hooked,

  /// The app is not the one that was published: repackaged, signed by
  /// someone else, or under another identifier.
  modified,

  /// A debugger is attached to the app.
  debugged,

  /// The phone is rooted or jailbroken.
  rooted,

  /// The app runs on an emulator or a simulator, not on a phone.
  emulator,

  /// The app's data came from another phone: it was restored or copied
  /// here, and what it holds (the session, the device's name to the server)
  /// belongs to that phone.
  copied,

  /// The app was installed from somewhere other than a store: a file
  /// passed on, a phone-to-phone copy, a build put on the phone from a
  /// computer.
  sideloaded,

  /// The Android build was not obfuscated, as every published
  /// build is: it is not a build meant for a customer.
  unobfuscated,

  /// The checks did not finish their first round in time, or could not
  /// start at all: the app cannot tell whether this phone, and this copy
  /// of the app, are safe.
  unchecked;

  /// How long the blocked screen shows before the app closes itself
  /// (`AppExit`): 2 seconds when someone is working on this very run (a
  /// hooking tool, a modified copy, a debugger), so the process ends with
  /// what is attached to it; 10 seconds for the rest, which the customer
  /// should have time to read.
  Duration get closesAppAfter => switch (this) {
    hooked || modified || debugged => const Duration(seconds: 2),
    rooted ||
    emulator ||
    copied ||
    sideloaded ||
    unobfuscated ||
    unchecked => const Duration(seconds: 10),
  };

  /// What aegis calls the check that finds this, in the line an audit build
  /// writes for it (`AegisProbe: <name> blocked`); null where it has none.
  String? get auditName => switch (this) {
    hooked => 'hooking',
    modified => 'repackage',
    debugged => 'debugger',
    rooted => 'root',
    emulator || copied || sideloaded || unobfuscated || unchecked => null,
  };
}
