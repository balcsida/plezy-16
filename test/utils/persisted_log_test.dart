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

  test('the next run gets what this run logged, the part before the file opened too', () async {
    MemoryLogOutput.add(entry('before the file'));
    await PersistedLog.start(directory: root);
    expect(PersistedLog.previousRun, isNull, reason: 'a first run has nothing before it');
    MemoryLogOutput.add(entry('remote went dead'));

    // The app is killed and starts again.
    MemoryLogOutput.onAdd = null;
    MemoryLogOutput.clearLogs();
    await PersistedLog.start(directory: root);

    final previous = PersistedLog.previousRun!;
    expect(previous, startsWith('=== Run started '));
    expect(previous, contains('[22:51:05.000] [INFO] before the file\n'));
    expect(previous, endsWith('[22:51:05.000] [INFO] remote went dead\n'));
  });

  test('a long run starts its file over and keeps the part before it', () async {
    await PersistedLog.start(directory: root);
    final line = 'x' * 1000;
    for (var i = 0; i < PersistedLog.maxBytes ~/ 1000 + 10; i++) {
      MemoryLogOutput.add(entry('$i $line'));
    }
    MemoryLogOutput.add(entry('last'));

    MemoryLogOutput.onAdd = null;
    await PersistedLog.start(directory: root);

    final previous = PersistedLog.previousRun!;
    expect(previous, endsWith('[INFO] last\n'));
    expect(previous.length, lessThan(2 * PersistedLog.maxBytes + 4096), reason: 'two files at most');
    expect(previous, contains('[INFO] 0 x'), reason: 'the older file comes first');
  });

  test('clearing the logs drops the previous run', () async {
    await PersistedLog.start(directory: root);
    MemoryLogOutput.add(entry('old'));
    MemoryLogOutput.onAdd = null;
    await PersistedLog.start(directory: root);
    expect(PersistedLog.previousRun, isNotNull);

    PersistedLog.clear();
    MemoryLogOutput.add(entry('after the clear'));
    MemoryLogOutput.onAdd = null;
    await PersistedLog.start(directory: root);

    expect(PersistedLog.previousRun, isNot(contains('old')));
    expect(PersistedLog.previousRun, contains('after the clear'));
  });
}
