import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/google_auth.dart';
import 'package:petserve/features/google_drive/money_backup.dart';
import 'package:petserve/features/google_drive/money_backup_view.dart';

import 'fakes/fake_google.dart';

void main() {
  late MoneyStore store;
  late FakeDrive drive;
  late ZMoneyBackup z;
  late DateTime now;
  late String cash;

  ZMoneyBackup service(MoneyStore db, {http.Client? client}) => ZMoneyBackup(
    db,
    clock: () => now,
    connect: (_) async => MoneyArchive(
      DriveApiClient(
        tokens: FakeTokens(),
        email: () async => drive.email,
        httpClient: client ?? drive.client,
        clock: () => now,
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

  test(
    'a trashed PetServe Z root stops connection before any writes',
    () async {
      final root = drive.add('PetServe Z', 'root', folder: true)
        ..trashed = true;
      final storage = MemoryGoogleDriveStorage(
        GoogleDriveAccount(email: drive.email, folderId: root.id),
      );
      final client = DriveApiClient(
        tokens: FakeTokens(),
        email: () async => drive.email,
        httpClient: drive.client,
      );
      await expectLater(
        MoneyArchive.connect(store, storage: storage, client: client),
        throwsA(
          isA<BackupProblem>().having(
            (e) => e.message,
            'message',
            contains('thùng rác'),
          ),
        ),
      );
      expect(drive.requests, [
        'GET /drive/v3/about',
        'GET /drive/v3/files/${root.id}',
      ]);
      expect(drive.nodes, hasLength(1));
    },
  );

  test(
    'runBackupJob uses standard Android backoff for transport and 5xx only',
    () async {
      const channel = MethodChannel('petserve/money-job');
      final messenger =
          TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      final results = <bool>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'done');
        results.add(call.arguments as bool);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final (error, retry) in [
        (const BackupProblem('conflict'), false),
        (const GoogleAuthRequired(), false),
        (const FormatException(), false),
        (const DriveApiException(403, 'forbidden'), false),
        (StateError('local'), false),
        (const SocketException('offline'), true),
        (TimeoutException('timeout'), true),
        (http.ClientException('connection lost'), true),
        (const DriveApiException(503, 'unavailable'), true),
      ]) {
        await runBackupJob(
          service: ZMoneyBackup(store, connect: (_) async => throw error),
        );
        expect(results.single, retry, reason: error.toString());
        results.clear();
      }
      await runBackupJob(service: z);
      expect(results, [false]);
    },
  );

  Future<Object> runJob(ZMoneyBackup backup) async {
    const channel = MethodChannel('petserve/money-job');
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    final results = <Object>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'done');
      results.add(call.arguments!);
      return null;
    });
    try {
      await runBackupJob(service: backup);
      return results.single;
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
    }
  }

  test(
    '01G 429 then success, later 429 stops after three persisted retries',
    () async {
      final folder = await Directory.systemTemp.createTemp('retry-');
      addTearDown(() => folder.delete(recursive: true));
      final path = '${folder.path}/test.sqlite';
      var db = MoneyStore.onDevice(databasePath: path);
      addTearDown(() => db.close());
      await db.replaceFromDrive(await store.backupEvents(), []);
      drive.extra = (_) async => http.Response('hidden-data', 429);
      expect(await runJob(service(db)), 60000);
      expect(await db.setting('z_last_ok'), isNull);
      final calls = drive.requests.length;
      now = now.add(const Duration(seconds: 15));
      await db.close();
      db = MoneyStore.onDevice(databasePath: path);
      expect(await runJob(service(db)), 45000);
      expect(drive.requests, hasLength(calls));
      expect(await service(db).status(), contains('1/3'));
      drive.extra = null;
      now = now.add(const Duration(seconds: 45));
      expect(await runJob(service(db)), false);
      final confirmed = await db.setting('z_last_ok');
      expect(confirmed, now.millisecondsSinceEpoch.toString());
      expect(await db.setting('z_retry'), isEmpty);
      final before = drive
          .filesIn('finance')
          .singleWhere((f) => f.name == 'current.json')
          .content;

      await db.record(Operation.expense, 50, cash);
      now = now.add(const Duration(minutes: 2));
      drive.extra = (_) async => http.Response('hidden-data', 429);
      for (final minutes in [1, 2, 4]) {
        expect(await runJob(service(db)), minutes * 60000);
        now = now.add(Duration(minutes: minutes));
      }
      expect(await runJob(service(db)), false);
      final limit = drive.requests.length;
      await db.close();
      db = MoneyStore.onDevice(databasePath: path);
      expect(await runJob(service(db)), false);
      expect(drive.requests, hasLength(limit));
      expect(await db.setting('z_last_ok'), confirmed);
      expect(await db.setting('z_last_error'), isNot(contains('hidden-data')));
      expect(
        drive
            .filesIn('finance')
            .singleWhere((f) => f.name == 'current.json')
            .content,
        before,
      );
      final status = await service(db).status();
      expect(status, contains('3 lần thử lại'));
      expect(status, contains('Lỗi gần nhất'));
      expect(status, contains('2026-01-01'));
      drive.extra = null;
      now = now.add(const Duration(minutes: 1));
      await service(db).save();
      expect(await db.setting('z_retry'), isEmpty);
      expect(await service(db).status(), isNot(contains('Chưa sao lưu')));
      expect(FinancialSummary(await db.totals()).money, 450);
    },
  );

  test(
    '01G Retry-After supports HTTP date, seconds, invalid and short hints',
    () async {
      final headers = [
        '101',
        HttpDate.format(now.add(const Duration(seconds: 300))),
        'bad',
      ];
      drive.extra = (_) async =>
          http.Response('', 429, headers: {'Retry-After': headers.removeAt(0)});
      for (final seconds in [101, 199, 240]) {
        expect(await runJob(z), seconds * 1000);
        now = now.add(Duration(seconds: seconds));
      }
      drive.extra = null;
      expect(await runJob(z), false);
      await store.record(Operation.expense, 2, cash);
      drive.extra = (_) async =>
          http.Response('', 429, headers: {'retry-after': '3'});
      expect(await runJob(z), 60000);
    },
  );

  test('01G lost metadata response does not duplicate or rewrite a completed backup', () async {
    final loseAck = MockClient((req) async {
      final forwarded = http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes;
      final res = await http.Response.fromStream(
        await drive.client.send(forwarded),
      );
      if (req.method == 'POST' && req.body.contains('metadata.json')) {
        // The fake server has committed all four files. Only its reply is lost.
        throw const SocketException('lost response');
      }
      return res;
    });
    addTearDown(loseAck.close);
    expect(await runJob(service(store, client: loseAck)), true);
    expect(await store.setting('z_last_hash'), isNull);
    expect(drive.filesIn('finance'), hasLength(2));
    now = now.add(const Duration(minutes: 1));
    final offset = drive.requests.length;
    expect(await runJob(z), false);
    expect(
      drive.requests.skip(offset).every((r) => r.startsWith('GET')),
      isTrue,
    );
    expect(drive.filesIn('finance'), hasLength(2));
    expect(drive.filesIn('history'), hasLength(2));
    expect(await store.setting('z_retry'), isEmpty);
  });

  test(
    '01H disable, change account or lose permission during a wait',
    () async {
      final email = drive.email;
      drive.extra = (_) async => http.Response('', 429);
      expect(await runJob(z), 60000);
      final count = drive.requests.length;
      await store.setSetting('z_auto', 'off');
      now = now.add(const Duration(minutes: 1));
      expect(await runJob(z), false);
      await store.setSetting('z_auto', 'on');
      drive.email = 'other@example.invalid';
      expect(await runJob(z), false);
      expect(await store.setting('z_last_error'), contains('ACCOUNT'));
      expect(drive.requests, hasLength(count));
      drive.email = email;
      drive.extra = (_) async => http.Response('', 403);
      expect(await runJob(z), false);
      expect(await store.setting('z_last_error'), contains('403'));
      expect(drive.nodes, isEmpty);
      expect(await store.setting('z_last_ok'), isNull);
      expect(FinancialSummary(await store.totals()).money, 500);
    },
  );

  test(
    '01H conflict appearing during backoff preserves both ledgers',
    () async {
      await z.save();
      await store.record(Operation.expense, 10, cash);
      drive.extra = (_) async => http.Response('', 429);
      expect(await runJob(z), 60000);
      drive.extra = null;
      final other = MoneyStore.memory();
      addTearDown(other.close);
      await other.addBook('other');
      final changed = (await LedgerCopy.local(other)).text;
      final file = drive
          .filesIn('finance')
          .singleWhere((f) => f.name == 'current.json');
      file.content = changed;
      final offset = drive.requests.length;
      now = now.add(const Duration(minutes: 1));
      expect(await runJob(z), false);
      expect(await store.setting('z_last_error'), contains('CONFLICT'));
      expect(file.content, changed);
      expect(
        drive.requests.skip(offset).every((r) => r.startsWith('GET')),
        isTrue,
      );
      expect(FinancialSummary(await store.totals()).money, 490);
    },
  );

  test(
    'an oversized ledger can be checked and safely restored locally',
    () async {
      final folder = await Directory.systemTemp.createTemp('money-safety-');
      addTearDown(() => folder.delete(recursive: true));
      await z.save();
      final selected = await z.preview((await z.choices()).first);
      final db = MoneyStore.onDevice(
        databasePath: '${folder.path}/moneyflow.sqlite',
      );
      addTearDown(db.close);
      await db.replaceFromDrive(selected.copy.events, []);
      await db.record(Operation.expense, 70, cash);
      // Base64 alone expands 12 MiB of ASCII beyond the 15 MiB limit.
      await db.saveItem('goal', (await db.books()).single['id'] as String, {
        'name': 'a' * (12 * 1024 * 1024),
      });
      var writable = false;
      final backup = ZMoneyBackup(
        db,
        connect: z.connect,
        supportDirectory: () async =>
            writable ? folder : Directory('${folder.path}/missing'),
      );
      final status = await backup.status();
      expect(status, contains('15 MB'));
      expect(status, contains('Lần sao lưu gần nhất'));
      await expectLater(backup.save(), throwsA(isA<BackupProblem>()));
      await expectLater(
        backup.restore(selected),
        throwsA(
          isA<BackupProblem>().having(
            (error) => error.message,
            'message',
            contains('before-restore.json'),
          ),
        ),
      );
      expect(FinancialSummary(await db.totals()).money, 430);
      writable = true;
      expect(await backup.restore(selected), contains('before-restore.sqlite'));
      expect(FinancialSummary(await db.totals()).money, 500);
      expect(drive.filesIn('history'), hasLength(2));
      final path = '${folder.path}/before-restore.sqlite';
      expect(await File(path).exists(), isTrue);
      final safety = MoneyStore.onDevice(databasePath: path);
      addTearDown(safety.close);
      expect(FinancialSummary(await safety.totals()).money, 430);
      expect(
        (await safety.items('goal')).single['name'],
        hasLength(12 * 1024 * 1024),
      );
    },
  );

  testWidgets('slow ledger uploads, updates and verification outlast 20s', (
    tester,
  ) async {
    final copy = await tester.runAsync(() => LedgerCopy.local(store));
    final archive = await z.connect(store);
    final delayed = <String>[];
    drive.extra = (request) async {
      if (request.url.queryParameters['alt'] == 'media' ||
          request.url.path.startsWith('/upload/')) {
        delayed.add(request.method);
        await Future<void>.delayed(const Duration(seconds: 90));
      }
      return null;
    };
    for (final method in ['POST', 'PATCH']) {
      delayed.clear();
      final saving = archive.safety(copy!);
      await tester.pump();
      await tester.pump(const Duration(seconds: 90));
      await tester.pump(const Duration(seconds: 90));
      await saving;
      expect(delayed, [method, 'GET']);
    }
  });

  testWidgets('a slow restore keeps the 60s lease until the read ends', (
    tester,
  ) async {
    final selected = await tester.runAsync(() async {
      await z.save();
      return z.preview((await z.choices()).first);
    });
    final response = Completer<http.Response>();
    var reading = false;
    drive.extra = (request) async {
      if (request.url.queryParameters['alt'] != 'media') return null;
      reading = true;
      return response.future;
    };
    final restoring = expectLater(
      z.restore(selected!),
      throwsA(isA<BackupProblem>()),
    );
    await tester.pump();
    expect(reading, isTrue);
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 20));
    }
    expect(
      await store.setting('z_lease'),
      startsWith('${now.millisecondsSinceEpoch}:'),
    );
    response.complete(http.Response('changed', 200));
    await tester.pump();
    await restoring;
    expect(await store.setting('z_lease'), isNull);
  });

  test('01H disable during a Drive read stops the next write', () async {
    await z.save();
    final before = {
      for (final node in drive.nodes.values) node.id: node.content,
    };
    await store.record(Operation.expense, 1, cash);
    drive.extra = (req) async {
      if (req.url.queryParameters['alt'] == 'media') {
        await store.setSetting('z_auto', 'off');
      }
      return null;
    };
    expect(await runJob(z), false);
    expect(await store.setting('z_auto'), 'off');
    expect({
      for (final node in drive.nodes.values) node.id: node.content,
    }, before);
    expect(FinancialSummary(await store.totals()).money, 499);
  });

  test('publish reads back only current.json and rejects a mismatch', () async {
    final reads = <String>[];
    drive.extra = (req) async {
      if (req.url.queryParameters['alt'] == 'media') {
        reads.add(drive.nodes[req.url.pathSegments.last]!.name);
      }
      return null;
    };
    await z.save();
    expect(reads, ['current.json']);
    final last = await store.setting('z_last_hash');
    await store.record(Operation.expense, 1, cash);
    var updated = false;
    drive.extra = (req) async {
      if (req.method == 'PATCH') updated = true;
      if (updated && req.url.queryParameters['alt'] == 'media') {
        return http.Response('damaged', 200);
      }
      return null;
    };
    await expectLater(z.save(), throwsFormatException);
    expect(await store.setting('z_last_hash'), last);
  });

  test('a write during preflight prevents a stale upload', () async {
    drive.extra = (_) async {
      drive.extra = null;
      await store.record(Operation.expense, 1, cash);
      return null;
    };
    await expectLater(z.save(), throwsA(isA<BackupProblem>()));
    expect(drive.nodes, isEmpty);
  });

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
    expect(find.textContaining('Nếu sổ vượt 15 MB'), findsOneWidget);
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
