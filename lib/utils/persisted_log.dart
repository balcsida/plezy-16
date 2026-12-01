import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'app_logger.dart';

/// The log kept on disk, so the next run can upload it (Tizen only).
///
/// A TV whose remote stopped answering is left with Home or a restart, and
/// either takes the in-memory log with the process: every upload so far held
/// only the fresh run after it. Each line is also written to a file, and the
/// next run hands that file to Settings > Logs.
class PersistedLog {
  PersistedLog._();

  /// Past this a run's file starts over, the older part kept beside it.
  static const int maxBytes = 1024 * 1024;

  static RandomAccessFile? _sink;
  static File? _file;
  static int _written = 0;

  /// What the previous run logged, oldest line first; null if it logged nothing.
  static String? previousRun;

  /// Takes up the previous run's file and starts this run's, with what this run
  /// logged before it. [directory] is for tests.
  static Future<void> start({Directory? directory}) async {
    final dir = Directory('${(directory ?? await getApplicationSupportDirectory()).path}/logs');
    await dir.create(recursive: true);
    final file = File('${dir.path}/plezy.log');
    final parts = <String>[];
    for (final part in [_older(file), file]) {
      if (!await part.exists()) continue;
      // Sync writes cut off by a kill can end mid-character.
      parts.add(utf8.decode(await part.readAsBytes(), allowMalformed: true));
      await part.delete();
    }
    previousRun = parts.isEmpty ? null : parts.join();
    _file = file;
    _open();
    _append('=== Run started ${DateTime.now().toIso8601String()} ===\n');
    for (final entry in MemoryLogOutput.getLogs().reversed) {
      _write(entry);
    }
    MemoryLogOutput.onAdd = _write;
  }

  /// Drops the previous run's log and what this run wrote so far.
  static void clear() {
    previousRun = null;
    try {
      _sink?.truncateSync(0);
      _sink?.setPositionSync(0);
      _written = 0;
      final file = _file;
      if (file != null && _older(file).existsSync()) _older(file).deleteSync();
    } on FileSystemException {
      _stop();
    }
  }

  static File _older(File file) => File('${file.path}.1');

  static void _open() {
    _sink = _file!.openSync(mode: FileMode.append);
    _written = 0;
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
