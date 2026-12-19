import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late String path;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('moneyflow-plain-');
    path = '${folder.path}/moneyflow.sqlite';
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => folder.delete(recursive: true));

  test('two engines open, write and snapshot the same ledger', () async {
    final first = MoneyStore.onDevice(databasePath: path);
    final second = MoneyStore.onDevice(databasePath: path);
    addTearDown(first.close);
    addTearDown(second.close);
    await Future.wait([first.books(), second.books()]);
    for (final db in [first, second]) {
      expect((await db.rows('PRAGMA busy_timeout')).single.values.single, 5000);
      expect(
        (await db.rows('PRAGMA journal_mode')).single.values.single,
        'wal',
      );
    }

    late Future<List<DataRowMap>> snapshot;
    await first.transaction(() async {
      await first.addBook('A');
      snapshot = second.backupEvents();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    expect(await snapshot, hasLength(1));
    await Future.wait([first.addBook('B'), second.addBook('C')]);
    expect(await second.books(), hasLength(3));
    expect(await second.backupEvents(), await first.backupEvents());
  });

  test(
    'concurrent upgrades preserve the original pre-migration ledger',
    () async {
      final original = MoneyStore.onDevice(databasePath: path);
      await original.addBook('A');
      await original.write('DROP INDEX transactions_counterpart', []);
      await original.write('DROP INDEX transactions_effective_opening', []);
      await original.write('PRAGMA user_version=1', []);
      await original.close();

      final engines = List.generate(
        4,
        (_) => MoneyStore.onDevice(databasePath: path),
      );
      for (final db in engines) {
        addTearDown(db.close);
      }
      await Future.wait(engines.map((db) => db.books()));
      final backup = sqlite3.open(
        '$path.pre-v${engines.first.schemaVersion}',
        mode: OpenMode.readOnly,
      );
      addTearDown(backup.close);
      expect(backup.userVersion, 1);
      expect(backup.select('SELECT name FROM books').single['name'], 'A');
      expect(
        folder.listSync().where((file) => file.path.endsWith('.tmp')),
        isEmpty,
      );
    },
  );

  test(
    'A new ledger opens with standard SQLite and never creates a key',
    () async {
      final store = MoneyStore.onDevice(databasePath: path);
      await store.addBook('Sổ mẫu');
      await store.close();
      expect(await secureStorage.read(key: 'database_key'), isNull);
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      addTearDown(db.close);
      expect(db.select('SELECT name FROM books').single['name'], 'Sổ mẫu');
    },
  );

  test(
    'Missing legacy key cannot replace old data with an empty ledger',
    () async {
      final legacy = File('${folder.path}/moneyflow.db');
      await legacy.writeAsString('old ledger');
      final store = MoneyStore.onDevice(databasePath: path);
      await expectLater(store.books(), throwsStateError);
      expect(await File(path).exists(), isFalse);
      expect(await legacy.readAsString(), 'old ledger');
      await expectLater(store.close(), throwsStateError);
    },
  );
}
