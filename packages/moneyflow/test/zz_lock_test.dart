import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('stress', () async {
    FlutterSecureStorage.setMockInitialValues({});
    print('LOCK lib ${sqlite3.version} '
        '${sqlite3.openInMemory().select('PRAGMA compile_options').map((r) => r.values.first).join(' ')}');
    final end = Stopwatch()..start();
    var n = 0, slow = 0, bad = 0, worst = 0;
    while (end.elapsed < const Duration(seconds: 75)) {
      final folder = await Directory.systemTemp.createTemp('lock-');
      final path = '${folder.path}/moneyflow.sqlite';
      if (n.isOdd) {
        final original = MoneyStore.onDevice(databasePath: path);
        await original.addBook('A');
        await original.write('DROP INDEX transactions_counterpart', []);
        await original.write('DROP INDEX transactions_effective_opening', []);
        await original.write('PRAGMA user_version=1', []);
        await original.close();
      }
      final all = List.generate(
        n.isOdd ? 4 : 2,
        (_) => MoneyStore.onDevice(databasePath: path),
      );
      await Future.wait(
        all.map((db) async {
          final t = Stopwatch()..start();
          try {
            await db.books();
          } catch (e, s) {
            bad++;
            print('LOCK bad n=$n after ${t.elapsedMilliseconds} ms: '
                '${e.toString().split('\n').take(3).join(' | ')} :: '
                '${s.toString().split('\n').where((l) => l.contains('store.dart')).take(2).join(' ')}');
          }
          if (t.elapsedMilliseconds > worst) worst = t.elapsedMilliseconds;
          if (t.elapsedMilliseconds > 1000) slow++;
        }),
      );
      for (final db in all) {
        try {
          await db.close();
        } catch (_) {}
      }
      await folder.delete(recursive: true);
      n++;
    }
    print('LOCK n=$n bad=$bad slow=$slow worst=$worst');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
