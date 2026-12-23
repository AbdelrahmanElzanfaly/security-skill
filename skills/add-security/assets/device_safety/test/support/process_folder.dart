import 'dart:convert';
import 'dart:io';

/// A folder that describes a process as Android's `/proc/self` does, with
/// the threads and mapped files of an app nobody works on.
class ProcessFolder {
  ProcessFolder._(this._folder);

  factory ProcessFolder.create() {
    final process = ProcessFolder._(
      Directory.systemTemp.createTempSync('process_folder'),
    );
    for (final thread in const ['some.bank', '1.ui', '1.raster', 'binder:1']) {
      process.addThread(thread);
    }
    return process
      ..addFile('/data/app/some.bank/lib/arm64/libapp.so')
      ..addFile('/system/lib64/libc.so');
  }

  final Directory _folder;
  int _threads = 0;

  String get path => _folder.path;

  void addThread(String name) {
    final thread = Directory('$path/task/${++_threads}')
      ..createSync(recursive: true);
    File('${thread.path}/comm').writeAsStringSync('$name\n');
  }

  void addFile(String name) => File('$path/maps').writeAsBytesSync(
    latin1.encode('7b2c400000-7b2c5ff000 r-xp 00000000 00:05 12 $name\n'),
    mode: FileMode.append,
  );

  void delete() => _folder.deleteSync(recursive: true);
}
