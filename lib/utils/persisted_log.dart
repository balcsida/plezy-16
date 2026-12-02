import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'app_logger.dart';

/// The log kept on disk across restarts (Tizen only).
///
/// A TV whose remote stopped answering is left with Home or a restart, and
/// either takes the in-memory log with the process. Every line is also
/// appended to a file that no start clears, so an upload made any time later
/// still holds the run that went wrong.
class PersistedLog {
  PersistedLog._();

  /// Past this the file starts over, the part before kept beside it: at most
  /// twice this on disk, and the upload sends the newest megabyte of it.
  static const int maxBytes = 1024 * 1024;

  static RandomAccessFile? _sink;
  static File? _file;
  static int _written = 0;

  /// Opens the file and writes to it what this run logged before it, then
  /// every line as it is logged. [directory] is for tests.
  static Future<void> start({Directory? directory}) async {
    final dir = Directory('${(directory ?? await getApplicationSupportDirectory()).path}/logs');
    await dir.create(recursive: true);
    _stop();
    _file = File('${dir.path}/plezy.log');
    _open();
    _append('=== Run started ${DateTime.now().toIso8601String()} ===\n');
    for (final entry in MemoryLogOutput.getLogs().reversed) {
      _write(entry);
    }
    MemoryLogOutput.onAdd = _write;
  }

  /// Everything the file holds, oldest first: earlier runs and this one so
  /// far. Null when the file is not being written.
  static String? read() {
    final file = _file;
    if (file == null || _sink == null) return null;
    try {
      return [
        for (final part in [_older(file), file])
          // Writes cut off by a kill can end mid-character.
          if (part.existsSync()) utf8.decode(part.readAsBytesSync(), allowMalformed: true),
      ].join();
    } on FileSystemException {
      return null;
    }
  }

  /// Drops everything the file holds.
  static void clear() {
    final file = _file;
    if (file == null || _sink == null) return;
    try {
      _sink!
        ..truncateSync(0)
        ..setPositionSync(0);
      _written = 0;
      if (_older(file).existsSync()) _older(file).deleteSync();
    } on FileSystemException {
      _stop();
    }
  }

  static File _older(File file) => File('${file.path}.1');

  static void _open() {
    final sink = _sink = _file!.openSync(mode: FileMode.append);
    _written = sink.lengthSync();
  }

  static void _write(LogEntry entry) => _append('${formatLogEntry(entry)}\n');

  // Synchronous, so a line written is in the file when the TV kills the app.
  static void _append(String text) {
    final sink = _sink;
    if (sink == null) return;
    try {
      final bytes = utf8.encode(text);
      sink.writeFromSync(bytes);
      _written += bytes.length;
      if (_written > maxBytes) {
        sink.closeSync();
        _file!.renameSync(_older(_file!).path);
        _open();
      }
    } on FileSystemException {
      // A full disk stops the file, never the logging.
      _stop();
    }
  }

  static void _stop() {
    try {
      _sink?.closeSync();
    } on FileSystemException {
      // Already unusable.
    }
    _sink = null;
    MemoryLogOutput.onAdd = null;
  }
}
