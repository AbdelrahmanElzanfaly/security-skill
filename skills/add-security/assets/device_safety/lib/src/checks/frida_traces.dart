import 'dart:convert';
import 'dart:io';

/// What Frida leaves in the process it is attached to, as Android shows an
/// app about itself under `/proc/self`: the threads Frida runs there, and
/// its library among the files mapped into the process.
///
/// It looks for Frida by its own names, so a Frida built under other names
/// is not seen here: freeRASP, which looks in other ways, stays the check
/// for that one.
class FridaTraces {
  const FridaTraces({this.process = ownProcess});

  /// The folder Android describes the app's own process in.
  static const String ownProcess = '/proc/self';

  /// The folder the process looked at is described in.
  final String process;

  /// How Frida's threads are named: `gum-js-loop`, `pool-frida`,
  /// `frida-agent-…`, cut by Android at 15 characters. Whole beginnings, so
  /// that a thread of the app's own (`friday-sync`) is never taken for one.
  static const List<String> _threads = ['gum-js-', 'pool-frida', 'frida-'];

  /// How its library is named: `frida-agent-64.so` or `frida-gadget.so`,
  /// often in a folder named `re.frida.server`.
  static const List<String> _files = ['frida-', 're.frida.'];

  /// Whether Frida is in the process now. False as well where the process
  /// cannot be read.
  bool get areThere => _hasThread || _hasFile;

  bool get _hasThread {
    try {
      return Directory('$process/task').listSync().any(_isFridaThread);
    } on FileSystemException {
      return false;
    }
  }

  static bool _isFridaThread(FileSystemEntity thread) {
    try {
      final name = _textOf('${thread.path}/comm');
      return _threads.any(name.startsWith);
    } on FileSystemException {
      // The thread ended between the listing and the look.
      return false;
    }
  }

  bool get _hasFile {
    try {
      final maps = _textOf('$process/maps');
      return _files.any(maps.contains);
    } on FileSystemException {
      return false;
    }
  }

  /// Read as bytes, one character each: a path or a name in there may be in
  /// any encoding.
  static String _textOf(String path) =>
      latin1.decode(File(path).readAsBytesSync());
}
