import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/money_backup.dart';
import 'package:petserve/features/google_drive/money_backup_view.dart';

import 'fakes/fake_google.dart';

void main() {
  late MoneyStore store;
  late FakeDrive drive;
  late ZMoneyBackup z;
  late DateTime now;
  late String cash;

  ZMoneyBackup service(MoneyStore db) => ZMoneyBackup(
    db,
    clock: () => now,
    connect: (_) async => MoneyArchive(
      DriveApiClient(
        tokens: FakeTokens(),
        email: () async => drive.email,
        httpClient: drive.client,
      ),
      'finance',
      'history',
      () async {},
      clock: () => now,
    ),
  );

  setUp(() async {
    drive = FakeDrive();
    now = DateTime.utc(2026, 1, 1, 10);
    store = MoneyStore.memory();
    await store.addBook('Sổ giả');
    cash = await store.addAccount(
      (await store.books()).single['id'] as String,
      'Ví',
      AccountKind.cash,
      initial: 500,
    );
    z = service(store);
  });
  tearDown(() => store.close());

  test('a second engine can record during a Drive upload', () async {
    final folder = await Directory.systemTemp.createTemp('money-drive-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/moneyflow.sqlite';
    final app = MoneyStore.onDevice(databasePath: path);
    final job = MoneyStore.onDevice(databasePath: path);
    addTearDown(app.close);
    addTearDown(job.close);
    await app.replaceFromDrive(await store.backupEvents(), []);
    final backup = service(job);
    final started = now;
    drive.extra = (request) async {
      now = now.add(const Duration(seconds: 16));
      if (request.method == 'POST') {
        drive.extra = null;
        // The upload has outlived the initial lease, but is still progressing.
        expect(now.difference(started).inSeconds, greaterThan(60));
        await expectLater(service(app).save(), throwsA(isA<BackupProblem>()));
        await app.record(Operation.expense, 70, cash);
      }
      return null;
    };
    await backup.save(automatic: true);
    expect(FinancialSummary(await job.totals()).money, 430);
    expect(await backup.status(), contains('khác'));
    await backup.save(automatic: true);
    expect(await backup.status(), contains('khớp'));
    expect((await backup.preview((await backup.choices()).first)).balance, 430);
  });

  test(
    'reads bypass an active writer and a stopped job expires in 60s',
    () async {
      await z.save();
      final lease = '${now.millisecondsSinceEpoch}:${ids.v4()}';
      await store.writeSetting('z_lease', lease);
      expect(await z.status(), contains('khớp'));
      final files = await z.choices();
      final preview = await z.preview(files.first);
      expect(preview.balance, 500);
      await expectLater(z.restore(preview), throwsA(isA<BackupProblem>()));
      expect(await store.setting('z_lease'), lease);
      now = now.add(const Duration(seconds: 59));
      await expectLater(z.save(), throwsA(isA<BackupProblem>()));
      expect(await store.setting('z_lease'), lease);
      now = now.add(const Duration(seconds: 1));
      await z.save();
      expect(await store.setting('z_lease'), isNull);
      await store.writeSetting('z_lease', lease.split(':').first);
      await z.save();
      expect(await store.setting('z_lease'), isNull);
    },
  );

  test('a resumed job cannot publish or release a newer lease', () async {
    final next = '${now.millisecondsSinceEpoch}:${ids.v4()}';
    final job = ZMoneyBackup(
      store,
      clock: () => now,
      connect: (db) async {
        final lease = await db.setting('z_lease');
        expect(lease, startsWith('${now.millisecondsSinceEpoch}:'));
        expect(lease, isNot(next));
        await expectLater(z.save(), throwsA(isA<BackupProblem>()));
        await db.writeSetting('z_lease', next);
        return z.connect(db);
      },
    );
    await expectLater(job.save(), throwsA(isA<BackupProblem>()));
    expect(await store.setting('z_lease'), next);
    expect(drive.requests, isEmpty);
  });

  test('Z handles backup requests locally', () {
    for (final e in {
      'Sao lưu tài chính đi': 'z-save',
      'Khôi phục tài chính': 'z-restore',
      'Z, khôi phục toàn bộ dữ liệu tài chính cho anh.': 'z-restore',
      'Lấy lại dữ liệu hôm qua': 'z-yesterday',
      'Lần cuối sao lưu khi nào?': 'z-status',
      'Kiểm tra dữ liệu tài chính': 'z-status',
      'Bật tự động sao lưu': 'z-on',
      'Tắt tự động sao lưu': 'z-off',
    }.entries) {
      expect(MoneyCommand.parse(e.key)?.action, e.value, reason: e.key);
    }
  });

  test(
    'No duplicate, disabled uploads, offline retries and safe restore',
    () async {
      await z.save();
      final count = drive.requests.length;
      await z.save(automatic: true);
      expect(drive.requests, hasLength(count));
      await z.save();
      expect(drive.filesIn('finance'), hasLength(2));
      expect(drive.filesIn('history'), hasLength(2));
      now = now.add(const Duration(days: 1));
      await store.record(Operation.expense, 70, cash);
      await store.setSetting('z_auto', 'off');
      await z.save(automatic: true);
      expect(drive.filesIn('history'), hasLength(2));
      await store.setSetting('z_auto', 'on');
      drive.extra = (_) async => http.Response('', 503);
      await expectLater(
        z.save(automatic: true),
        throwsA(isA<DriveApiException>()),
      );
      drive.extra = null;
      await z.save(automatic: true);
      final yesterday = (await z.choices(yesterday: true)).single;
      final old = await z.preview(yesterday);
      expect(old.balance, 500);
      expect(FinancialSummary(await store.totals()).money, 430);
      drive.extra = (req) async =>
          req.method == 'POST' ? http.Response('', 503) : null;
      await expectLater(z.restore(old), throwsA(isA<DriveApiException>()));
      expect(FinancialSummary(await store.totals()).money, 430);
      drive.extra = null;
      await z.restore(old);
      expect(FinancialSummary(await store.totals()).money, 500);
      final safety = (await z.choices()).singleWhere(
        (f) => f.name == 'before-restore.json',
      );
      expect((await z.preview(safety)).balance, 430);
      await z.save(automatic: true);
      expect(await z.status(), contains('khớp'));
    },
  );

  test('Fresh device cannot overwrite current, can restore once', () async {
    await z.save();
    final other = MoneyStore.memory();
    addTearDown(other.close);
    final next = service(other);
    await next.save(automatic: true);
    await other.addBook('Sổ khác');
    await expectLater(
      next.save(automatic: true),
      throwsA(isA<BackupProblem>()),
    );
    final preview = await next.preview((await next.choices()).first);
    await next.restore(preview);
    expect(await other.totals(), await store.totals());
    await next.restore(preview);
    expect(await other.backupEvents(), await store.backupEvents());
  });

  test('Only tagged daily and monthly slots rotate', () async {
    final mine = drive.add('2001-01-01.json', 'history');
    for (var i = 1; i <= 14; i++) {
      now = DateTime.utc(2025, i, 1);
      await store.record(Operation.expense, 1, cash);
      await z.save();
    }
    final names = drive
        .filesIn('history')
        .where((n) => n != mine)
        .map((f) => f.name);
    expect(names.where((n) => n.length == 15), hasLength(7));
    expect(names.where((n) => n.length == 12), hasLength(12));
    expect(mine.trashed, isFalse);
  });

  test('Damaged file and interrupted replay preserve current ledger', () async {
    await z.save();
    final before = await store.backupEvents();
    final current = (await z.choices()).first;
    final preview = await z.preview(current);
    drive.nodes[current.id]!.content = '{}';
    await expectLater(z.restore(preview), throwsA(anything));
    await expectLater(
      store.replaceFromDrive([
        ...before,
        {'id': 'bad'},
      ], before),
      throwsA(anything),
    );
    expect(await store.backupEvents(), before);
    await store.record(Operation.expense, 20, cash);
    await expectLater(store.replaceFromDrive(before, before), throwsStateError);
    expect(FinancialSummary(await store.totals()).money, 480);
  });

  test('A revised Drive slot requires a fresh confirmation', () async {
    await z.save();
    final selected = await z.preview((await z.choices()).first);
    await store.record(Operation.expense, 20, cash);
    await z.save();
    await expectLater(z.restore(selected), throwsA(isA<BackupProblem>()));
    expect(FinancialSummary(await store.totals()).money, 480);
    expect(
      drive.filesIn('history').any((f) => f.name == 'before-restore.json'),
      isFalse,
    );
  });

  testWidgets('Cancel does not restore or create a safety file', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await z.save();
      await store.record(Operation.expense, 70, cash);
    });
    await tester.pumpWidget(
      MaterialApp(home: ZBackupView('z-restore', store, service: z)),
    );
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.tap(find.text('Mới nhất'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã hủy'), findsOneWidget);
    expect(drive.filesIn('history'), hasLength(2));
    expect(
      await tester.runAsync(
        () async => FinancialSummary(await store.totals()).money,
      ),
      430,
    );
  });
}
