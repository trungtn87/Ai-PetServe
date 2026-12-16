import 'package:drift/native.dart';

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:sqlite3/sqlite3.dart';

const testKey =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'database_key': testKey});
  });

  test(
    'SQLCipher upgrade keeps pre-migration backup with the v1 outbox',
    () async {
      final folder = await Directory.systemTemp.createTemp('moneyflow-sync-');
      addTearDown(() => folder.delete(recursive: true));
      final path = '${folder.path}/moneyflow.db';
      final store = MoneyStore(
        NativeDatabase(
          File(path),
          setup: (db) {
            db.execute('PRAGMA key = "x\'$testKey\'"');
          },
        ),
      );
      await store.addBook('Sổ kiểm thử');
      final book = (await store.books()).single['id'] as String;
      final cash = await store.addAccount(
        book,
        'Tiền mặt',
        AccountKind.cash,
        initial: 500,
      );
      await store.record(Operation.expense, 70, cash);
      final original = await store.backupEvents();
      await store.write('DROP INDEX transactions_counterpart', []);
      await store.write('DROP INDEX transactions_effective_opening', []);
      await store.write('PRAGMA user_version=1', []);
      await store.close();

      final current = '${folder.path}/moneyflow.sqlite';
      final upgraded = MoneyStore.onDevice(databasePath: current);
      addTearDown(upgraded.close);
      expect(await upgraded.backupEvents(), original);
      expect(FinancialSummary(await upgraded.totals()).money, 430);

      final plain = sqlite3.open(current);
      expect(
        plain.select('SELECT count(*) AS n FROM outbox').single['n'],
        original.length,
      );
      plain.close();
      final backup = sqlite3.open(path);
      expect(
        () => backup.select('SELECT count(*) FROM outbox'),
        throwsA(isA<SqliteException>()),
      );
      backup.close();
      final encryptedBackup = sqlite3.open(path);
      addTearDown(encryptedBackup.close);
      encryptedBackup.execute('PRAGMA key = "x\'$testKey\'"');
      expect(
        encryptedBackup.select('PRAGMA user_version').single['user_version'],
        1,
      );
      expect(
        encryptedBackup.select('SELECT count(*) AS n FROM outbox').single['n'],
        original.length,
      );

      expect(await upgraded.backupEvents(), original);
    },
  );

  test('new device restores the complete debt ledger', () async {
    final source = MoneyStore.memory();
    addTearDown(source.close);
    await source.addBook('Sổ kiểm thử');
    final book = (await source.books()).single['id'] as String;
    final cash = await source.addAccount(
      book,
      'Tiền mặt',
      AccountKind.cash,
      initial: 500,
    );
    final debt = await source.addAccount(
      book,
      'Khoản vay',
      AccountKind.payable,
      initial: 180,
    );
    await source.record(Operation.repay, 40, cash, counterpart: debt);
    final target = MoneyStore.memory();
    addTearDown(target.close);
    final events = await source.backupEvents();
    await target.replaceFromDrive(events, []);
    expect(await target.totals(), await source.totals());
    expect(await target.debtBalance(debt), 140);
    expect(await target.backupEvents(), events);
  });
}
