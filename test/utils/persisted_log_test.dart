import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:plezy/utils/app_logger.dart';
import 'package:plezy/utils/persisted_log.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('persisted_log_test_');
    MemoryLogOutput.clearLogs();
  });

  tearDown(() async {
    PersistedLog.clear();
    MemoryLogOutput.onAdd = null;
    MemoryLogOutput.clearLogs();
    await root.delete(recursive: true);
  });

  LogEntry entry(String message) =>
      LogEntry(timestamp: DateTime(2026, 12, 1, 22, 51, 5), level: Level.info, message: message);

  // The app is killed, and starts again with an empty memory.
  Future<void> restart() async {
    MemoryLogOutput.onAdd = null;
    MemoryLogOutput.clearLogs();
    await PersistedLog.start(directory: root);
  }

  test('restarts keep every run, the part logged before the file opened too', () async {
    MemoryLogOutput.add(entry('before the file'));
    await PersistedLog.start(directory: root);
    MemoryLogOutput.add(entry('remote went dead'));
    await restart();
    await restart();
    MemoryLogOutput.add(entry('uploading'));

    final kept = PersistedLog.read()!;
    expect('=== Run started '.allMatches(kept), hasLength(3));
    expect(kept, contains('[22:51:05.000] [INFO] before the file\n[22:51:05.000] [INFO] remote went dead\n'));
    expect(kept, endsWith('[22:51:05.000] [INFO] uploading\n'));
  });

  test('a long log starts its file over and keeps the part before it', () async {
    await PersistedLog.start(directory: root);
    final line = 'x' * 1000;
    for (var i = 0; i < PersistedLog.maxBytes ~/ 1000 + 10; i++) {
      MemoryLogOutput.add(entry('$i $line'));
    }
    await restart();
    MemoryLogOutput.add(entry('last'));

    final kept = PersistedLog.read()!;
    expect(kept, endsWith('[INFO] last\n'));
    expect(kept.length, lessThan(2 * PersistedLog.maxBytes + 4096), reason: 'two files at most');
    expect(kept, contains('[INFO] 0 x'), reason: 'the older file comes first');
  });

  test('clearing the logs drops every run', () async {
    await PersistedLog.start(directory: root);
    MemoryLogOutput.add(entry('old'));
    await restart();

    PersistedLog.clear();
    MemoryLogOutput.add(entry('after the clear'));
    await restart();

    expect(PersistedLog.read(), isNot(contains('old')));
    expect(PersistedLog.read(), contains('after the clear'));
  });
}
