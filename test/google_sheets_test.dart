// G2: việc, ghi nhớ và cấu hình AI nằm trong Google Sheet do app tạo.
// Chỉ dùng Drive và Sheets giả, dữ liệu giả.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/connection_storage.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/control_panel/widgets/google_drive_card.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/google_drive_backend.dart';
import 'package:petserve/features/google_drive/google_sheets_store.dart';

import 'fakes/fake_google.dart';

class _LegacyStorage implements DriveHubStorage {
  DriveHubConfig config = const DriveHubConfig(
    webhookUrl: 'https://script.example.com/exec',
    secretToken: 'fake-token-123',
    revision: 'old',
  );
  @override
  Future<DriveHubConfig> readConfig() async => config;
  @override
  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  }) async {}
  @override
  Future<void> deleteConfig() async {}
  @override
  Future<bool> isConfigured() async => config.isConfigured;
}

class _Setup {
  _Setup() {
    sheets;
    api = DriveApiClient(
      tokens: tokens,
      email: () async => (await storage.read()).email,
      httpClient: drive.client,
    );
    backend = GoogleDriveBackend(
      storage: storage,
      api: api,
      // 01:00 UTC = 08:00 ngày 15/12/2026 giờ Việt Nam.
      sheets: GoogleSheetsStore(
        api,
        clock: () => DateTime.utc(2026, 12, 15, 1),
      ),
    );
    connection = PetServeConnectionStorage(google: storage, legacy: legacy);
    service = DriveHubService(
      configLoader: connection.readConfig,
      httpClient: MockClient((_) async {
        hubCalls++;
        return http.Response('{}', 500);
      }),
      google: backend,
      onTaskAdded: (title, ai, id, scope) async =>
          added.add('$title|$ai|$scope'),
    );
  }

  final drive = FakeDrive();
  late final sheets = FakeSheets(drive);
  final tokens = FakeTokens();
  final storage = MemoryGoogleDriveStorage();
  final legacy = _LegacyStorage();
  final added = <String>[];
  int hubCalls = 0;
  late final DriveApiClient api;
  late final GoogleDriveBackend backend;
  late final PetServeConnectionStorage connection;
  late final DriveHubService service;

  List<List<Object?>> tab(String name) =>
      sheets.rows(storage.account.sheetId!, name);
}

void main() {
  test('sign in creates the data sheet with three tabs and defaults', () async {
    final s = _Setup();
    final account = await s.backend.signIn();
    expect(account.sheetId, isNotNull);
    final file = s.drive.nodes[account.sheetId]!;
    expect(file.name, 'PetServe Z dữ liệu');
    expect(file.parents, [account.folderId]);
    expect(s.sheets.books[account.sheetId]!.keys.toSet(), {
      'TaskQueue',
      'MemoryCore',
      'AiConfig',
    });
    expect(s.tab('TaskQueue').first, GoogleSheetsStore.headers['TaskQueue']);
    expect(s.tab('AiConfig').map((r) => r.first), [
      'Key',
      'primaryModel',
      'fallbackModel',
      'systemPrompt',
      'quickChips',
    ]);

    // Máy đã dùng G1 (chưa có bảng) được thêm bảng, không tạo bảng thứ hai.
    await s.storage.save(
      GoogleDriveAccount(
        email: account.email,
        folderId: account.folderId,
        rulesId: account.rulesId,
        chatsId: account.chatsId,
        memoryId: account.memoryId,
        summariesId: account.summariesId,
      ),
    );
    final again = await s.backend.ensureWorkspace();
    expect(again.sheetId, account.sheetId);
    expect(
      s.drive.nodes.values.where((n) => n.name == 'PetServe Z dữ liệu'),
      hasLength(1),
    );
  });

  test('a trashed sheet is replaced even with a same-name text file', () async {
    final s = _Setup();
    final old = await s.backend.signIn();
    await s.api.trash(old.sheetId!);
    final text = s.drive.add(GoogleSheetsStore.title, old.folderId!);
    final handle = s.drive.extra!;
    final orders = <String?>[];
    s.drive.extra = (request) async {
      if (request.url.queryParameters.containsKey('q')) {
        orders.add(request.url.queryParameters['orderBy']);
      }
      return handle(request);
    };

    final config = await s.backend.readSheetConfig();
    final id = s.storage.account.sheetId!;
    expect(id, isNot(old.sheetId));
    expect(s.drive.nodes[id]!.mimeType, DriveApiClient.sheetMime);
    expect(s.sheets.books.containsKey(text.id), isFalse);
    expect(orders, isNotEmpty);
    expect(orders, everyElement('createdTime'));
    expect(config.config, GoogleSheetsStore.configDefaults);
    expect((await s.backend.ensureWorkspace()).sheetId, id);
  });

  test('repairing a blank AiConfig header preserves rows 2 to 5', () async {
    final s = _Setup();
    await s.backend.signIn();
    final rows = s.tab('AiConfig');
    rows.first.clear();
    rows[1][1] = 'model-A';
    rows[4][1] = 'A, B';
    final before = [
      for (final row in rows.skip(1)) [...row],
    ];
    await s.backend.ensureWorkspace();
    expect(rows.first, ['Key', 'Value']);
    expect(rows.skip(1), before);
  });

  test('AiConfig uses trimmed header names after moving columns', () async {
    final s = _Setup();
    await s.backend.signIn();
    s.tab('AiConfig')
      ..clear()
      ..add([' VALUE ', 'Note', 'key'])
      ..add(['model-A', 'ignored', 'primary_model']);
    final config = await s.backend.readSheetConfig();
    expect(config.config, {'primaryModel': 'model-A'});
  });

  for (final hasWorkspace in [true, false]) {
    final state = hasWorkspace ? 'G1 without a sheet' : 'no workspace';
    test('fetchConfig uses one folder and one sheet from $state', () async {
      final s = _Setup();
      var account = GoogleDriveAccount(email: s.drive.email);
      if (hasWorkspace) {
        final root = s.drive.add('PetServe Z', 'root', folder: true);
        final rules = s.drive.add('rules', root.id, folder: true);
        s.drive.add('core.md', rules.id, content: 'Quy tắc G1');
        account = account.copyWith(
          folderId: root.id,
          rulesId: rules.id,
          chatsId: s.drive.add('chats', root.id, folder: true).id,
          memoryId: s.drive.add('memory', root.id, folder: true).id,
          summariesId: s.drive.add('summaries', root.id, folder: true).id,
        );
      }
      await s.storage.save(account);
      expect(account.hasWorkspace, hasWorkspace);
      expect(account.sheetId, isNull);

      final result = await s.service.fetchConfig();

      final nodes = s.drive.nodes.values;
      final roots = nodes.where((n) => n.isFolder && n.name == 'PetServe Z');
      final sheets = nodes.where((n) => n.name == 'PetServe Z dữ liệu');
      expect(roots, hasLength(1));
      expect(sheets, hasLength(1));
      expect(sheets.single.parents, [roots.single.id]);
      expect(s.storage.account.sheetId, sheets.single.id);
      expect(result.ok, isTrue, reason: result.error);
      expect(result.rules!.map((r) => r.name), contains('core.md'));
      expect(
        result.primaryModel,
        GoogleSheetsStore.configDefaults['primaryModel'],
      );
      expect(s.hubCalls, 0);
    });
  }

  test('a queued write can initialize a missing workspace', () async {
    final s = _Setup();
    await s.storage.save(GoogleDriveAccount(email: s.drive.email));
    await s.backend.addMemory(content: 'Ghi nhớ', requestId: 'first');
    expect(s.tab('MemoryCore')[1][1], 'Ghi nhớ');
  });

  test(
    'connection follows the Google account, else the old Apps Script',
    () async {
      final s = _Setup();
      expect((await s.connection.readConfig()).google, isFalse);
      expect((await s.connection.readConfig()).cacheScope, 'old');
      await s.backend.signIn();
      final google = await s.connection.readConfig();
      expect(google.google, isTrue);
      expect(google.isConfigured, isTrue);
      expect(google.cacheScope, 'g:owner@example.com');
      await s.backend.signOut();
      expect((await s.connection.readConfig()).google, isFalse);
    },
  );

  test('tasks and memories go to the sheet once per request id', () async {
    final s = _Setup();
    await s.backend.signIn();
    final task = await s.service.addTask(
      content: 'Mua thức ăn cho mèo',
      ai: 'claude',
      requestId: 'req1',
    );
    expect(task.ok, isTrue, reason: task.error);
    final again = await s.service.addTask(
      content: 'Mua thức ăn cho mèo',
      ai: 'claude',
      requestId: 'req1',
    );
    expect(again.ok, isTrue);
    final clash = await s.service.addTask(
      content: 'Việc khác',
      requestId: 'req1',
    );
    expect(clash.ok, isFalse);
    expect(clash.error, contains('nội dung khác'));
    final rows = s.tab('TaskQueue');
    expect(rows, hasLength(2));
    final head = rows.first;
    final row = rows[1];
    expect(row[head.indexOf('Content')], 'Mua thức ăn cho mèo');
    expect(row[head.indexOf('Target AI')], '@claude');
    expect(row[head.indexOf('Status')], 'PENDING');
    expect(row[head.indexOf('requestId')], 'req1');
    expect(row[head.indexOf('Timestamp')], '2026-12-15T08:00:00+07:00');
    expect(s.added.first, 'Mua thức ăn cho mèo|@claude|g:owner@example.com');

    final memory = await s.service.addMemory(
      content: 'Thích trà sữa ít đường',
      requestId: 'mem1',
    );
    expect(memory.ok, isTrue, reason: memory.error);
    final memRows = s.tab('MemoryCore');
    expect(memRows[1][1], 'Thích trà sữa ít đường');
    expect(memRows[1][2], true);
    expect(s.hubCalls, 0);
  });

  test('config and active memories are read from the sheet', () async {
    final s = _Setup();
    await s.backend.signIn();
    s.tab('AiConfig')[1][1] = 'gemini-fake-pro';
    s.tab('AiConfig').add(['quick_chips', 'Một, Hai']);
    s.tab('MemoryCore')
      ..add(['', 'Nhớ A', true])
      ..add(['', 'Nhớ B', 'FALSE'])
      ..add(['', 'Nhớ C', '']);
    final result = await s.service.fetchConfig();
    expect(result.ok, isTrue, reason: result.error);
    expect(result.primaryModel, 'gemini-fake-pro');
    expect(result.quickChips, ['Một', 'Hai']);
    expect(result.memoryCore, 'Nhớ A\nNhớ C');
    expect(result.rules!.map((r) => r.name), contains('core.md'));
    expect(s.hubCalls, 0);
  });

  test(
    'morning tasks: today only, not done, by priority, ids filled',
    () async {
      final s = _Setup();
      await s.backend.signIn();
      final serial = DateTime.utc(
        2026,
        12,
        15,
      ).difference(DateTime.utc(1899, 12, 30)).inDays;
      // Timestamp, Target AI, Content, Status, Result, Due Date, Priority, requestId
      s.tab('TaskQueue').addAll([
        [
          '2026-12-15T07:00:00+07:00',
          '@gemini',
          'Việc A',
          'PENDING',
          '',
          '',
          2,
          'a',
        ],
        [
          '2026-12-14T07:00:00+07:00',
          '@gemini',
          'Việc hôm qua',
          '',
          '',
          '',
          1,
          'b',
        ],
        [
          '2026-12-14T07:00:00+07:00',
          '@claude',
          'Hạn hôm nay',
          '',
          '',
          serial,
          1,
          '',
        ],
        [
          '2026-12-15T07:00:00+07:00',
          '@gemini',
          'Đã xong',
          'done',
          '',
          '',
          1,
          'd',
        ],
        [
          '2026-12-15T07:00:00+07:00',
          '@gemini',
          'Không ưu tiên',
          '',
          '',
          '',
          '',
          'e',
        ],
      ]);
      final tasks = await s.service.fetchPriorityTasks();
      expect(tasks.map((t) => t['title']), [
        'Hạn hôm nay',
        'Việc A',
        'Không ưu tiên',
      ]);
      expect(tasks.first['date'], '2026-12-15');
      expect(tasks.last['priority'], 3);
      final filled = s.tab('TaskQueue')[3][7];
      expect(filled, isNotEmpty);
      expect(tasks.first['id'], filled);
    },
  );

  test('zoned Due Date is read as a Vietnam calendar day', () async {
    final s = _Setup();
    await s.backend.signIn();
    s.tab('TaskQueue').addAll([
      ['', '', 'UTC', '', '', '2026-12-14T17:00:00.000Z'],
      ['', '', 'Offset', '', '', '2026-12-14T18:00:00+01:00'],
      ['', '', 'Hôm sau', '', '', '2026-12-15T16:00:00-02:00'],
    ]);
    final tasks = await s.service.fetchPriorityTasks();
    expect(tasks.map((t) => t['title']), ['UTC', 'Offset']);
    expect(tasks.map((t) => t['date']), everyElement('2026-12-15'));
  });

  test(
    'migration merges populated tabs and skips duplicates on retry',
    () async {
      final s = _Setup();
      await s.backend.signIn();
      const at = '2026-12-15T00:00:00+07:00';
      final tasks = s.tab('TaskQueue')
        ..add([at, '', 'Việc đã sửa', 'DONE', '', '', '', 't1']);
      final memories = s.tab('MemoryCore')
        ..add(['2026-12-14T17:00:00.000Z', 'Đã có', false, 'm1']);
      final export = {
        'sheets': {
          'taskQueue': [
            ['Content', 'Timestamp', 'requestId'],
            ['Việc ban đầu', at, 't1'],
            ['Việc cũ', at, 't2'],
            ['Việc cũ', at, 't2'],
            ['Chưa có mã', at, ''],
          ],
          'memoryCore': [
            ['Timestamp', 'Content', 'Active'],
            [at, 'Đã có', true],
            [at, 'Ghi nhớ cũ', false],
            [at, 'Ghi nhớ cũ', false],
            ['2026-12-16', 'Ghi nhớ cũ', true],
          ],
        },
      };
      final first = await s.backend.importAppsScript(export);
      expect((first.tasks, first.memories), (2, 2));
      // Reading today's tasks assigns an ID to the row imported without one.
      await s.service.fetchPriorityTasks();
      expect(tasks.last[7], isNotEmpty);
      final second = await s.backend.importAppsScript(export);
      expect((second.tasks, second.memories), (0, 0));
      expect(tasks.skip(1).map((r) => r[2]), [
        'Việc đã sửa',
        'Việc cũ',
        'Chưa có mã',
      ]);
      expect(tasks[1][3], 'DONE');
      expect(memories.skip(1).map((r) => r[1]), [
        'Đã có',
        'Ghi nhớ cũ',
        'Ghi nhớ cũ',
      ]);
      expect(memories.skip(1).map((r) => r[2]), [false, false, true]);
    },
  );

  test(
    'Apps Script sheet rows are copied once; edited config is kept',
    () async {
      final s = _Setup();
      await s.backend.signIn();
      s.tab('AiConfig')[3][1] = 'Lời dặn tự sửa';
      final export = <String, dynamic>{
        'ok': true,
        'rules': [],
        'chats': [],
        'sheets': {
          'taskQueue': [
            ['Timestamp', 'Target AI', 'Content', 'Status', 'Result', 'Nhãn'],
            [
              '2026-12-01T00:00:00.000Z',
              '@gemini',
              'Việc cũ',
              'DONE',
              'ok',
              'nhà',
            ],
            ['', '', '', '', '', ''],
          ],
          'memoryCore': [
            ['Timestamp', 'Content', 'Active'],
            ['2026-12-01T00:00:00.000Z', 'Ghi nhớ cũ', false],
          ],
          'aiConfig': [
            ['Key', 'Value'],
            ['primary_model', 'gemini-old'],
            ['systemPrompt', 'Lời dặn cũ'],
            ['extraKey', 'x'],
          ],
        },
      };
      final copied = await s.backend.importAppsScript(export);
      expect((copied.tasks, copied.memories), (1, 1));
      final tasks = s.tab('TaskQueue');
      expect(tasks.first.last, 'Nhãn');
      expect(tasks[1][tasks.first.indexOf('Content')], 'Việc cũ');
      expect(tasks[1].last, 'nhà');
      expect(s.tab('MemoryCore')[1][2], false);
      final config = {
        for (final row in s.tab('AiConfig').skip(1)) row[0]: row[1],
      };
      expect(config['primaryModel'], 'gemini-old');
      expect(config['systemPrompt'], 'Lời dặn tự sửa');
      expect(config['extraKey'], 'x');

      final rerun = await s.backend.importAppsScript(export);
      expect((rerun.tasks, rerun.memories), (0, 0));
      expect(s.tab('TaskQueue'), hasLength(2));
    },
  );

  test('a lost Google sign-in never falls back to Apps Script', () async {
    final s = _Setup();
    await s.backend.signIn();
    s.tokens.denySilent = true;
    await s.api.forgetToken();
    final result = await s.service.addTask(content: 'Việc', requestId: 'r9');
    expect(result.ok, isFalse);
    expect(result.error, contains('đăng nhập Google'));
    expect(s.hubCalls, 0);
  });

  test('migration reads the old Apps Script only through export_all', () async {
    final s = _Setup();
    final bodies = <String>[];
    final service = DriveHubService(
      configLoader: s.connection.readConfig,
      httpClient: MockClient((request) async {
        bodies.add(request.body);
        return http.Response('{"ok":true,"rules":[],"chats":[]}', 200);
      }),
      google: s.backend,
    );
    await s.backend.signIn();
    final exported = await service.exportAppsScript(s.legacy.config);
    expect(exported.data, isNotNull, reason: exported.error);
    expect(bodies.single, contains('export_all'));
    final refused = await service.exportAppsScript(
      const DriveHubConfig.google('g:x'),
    );
    expect(refused.data, isNull);
  });

  testWidgets('Google Drive card shows account, sheet and sync button', (
    tester,
  ) async {
    final s = _Setup();
    s.storage.account = const GoogleDriveAccount(
      email: 'owner@example.com',
      folderId: 'f',
      rulesId: 'r',
      chatsId: 'c',
      sheetId: 'sh',
    );
    var synced = 0;
    await tester.binding.setSurfaceSize(const Size(375, 667));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: GoogleDriveCard(
              backend: s.backend,
              driveHubService: s.service,
              legacyStorage: s.legacy,
              onChanged: () async {},
              onLog: (_) {},
              onSyncNow: () async {
                synced++;
                return (ok: true, message: 'Đã đồng bộ.');
              },
              lastSyncedAt: DateTime(2026, 12, 15, 8, 5).millisecondsSinceEpoch,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('owner@example.com'), findsOneWidget);
    expect(find.textContaining('PetServe Z dữ liệu'), findsOneWidget);
    expect(find.text('Đồng bộ gần nhất: 15/12 08:05'), findsOneWidget);
    await tester.tap(find.text('Đồng bộ ngay'));
    await tester.pump();
    expect(synced, 1);
    expect(find.text('Đã đồng bộ.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
