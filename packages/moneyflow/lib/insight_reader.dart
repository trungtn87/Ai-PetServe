import 'dart:io';
import 'dart:isolate';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'store.dart';

/// A consistent, read-only snapshot using MoneyStore's existing query API.
/// MoneyStore.onDevice is intentionally reserved for normal app startup as
/// it can create a database, migrate a legacy book and write schema backups.
Future<T?> readExistingMoneyFlow<T>(
  Future<T> Function(MoneyStore store) read, {
  String? databasePath,
}) async {
  final path =
      databasePath ??
      p.join((await getApplicationSupportDirectory()).path, 'moneyflow.sqlite');
  return Isolate.run(() async {
    if (!File(path).existsSync()) return null;
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final store = MoneyStore(
        NativeDatabase.opened(
          db,
          closeUnderlyingOnClose: false,
          enableMigrations: false,
        ),
      );
      try {
        // Keep one read transaction until the connection closes. Concurrent
        // edits must not appear between loading budgets and postings.
        db.execute('BEGIN DEFERRED');
        if (db.userVersion != store.schemaVersion) {
          throw StateError('Mở MoneyFlow để kiểm tra phiên bản sổ.');
        }
        return await read(store);
      } finally {
        await store.close();
      }
    } finally {
      db.close();
    }
  });
}
