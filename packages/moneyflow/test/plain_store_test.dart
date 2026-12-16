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
