// G1: điện thoại gọi thẳng Google Drive API. Chỉ dùng Drive giả và dữ liệu giả.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/google_drive_backend.dart';

import 'fakes/fake_google.dart';

class _Setup {
  _Setup() {
    sheets;
    api = DriveApiClient(
      tokens: tokens,
      email: () async => (await storage.read()).email,
      httpClient: drive.client,
    );
    backend = GoogleDriveBackend(storage: storage, api: api);
  }

  final drive = FakeDrive();
  late final sheets = FakeSheets(drive);
  final tokens = FakeTokens();
  final storage = MemoryGoogleDriveStorage();
  late final DriveApiClient api;
  late final GoogleDriveBackend backend;
}

Map<String, dynamic> _entry(String id, {String session = 's1', int at = 1}) =>
    <String, dynamic>{
      'id': id,
      'session': session,
      'role': 'user',
      'day': '2026-12-15',
      'text': 'tin $id',
      'at': at,
    };

List<Map<String, dynamic>> _lines(String content) => const LineSplitter()
    .convert(content)
    .map((line) => jsonDecode(line) as Map<String, dynamic>)
    .toList();

void main() {
  test('sign in creates the PetServe Z tree and rule templates once', () async {
    final s = _Setup();
    final account = await s.backend.signIn();
    expect(s.tokens.interactiveUsed, isTrue);
    expect(account.email, 'owner@example.com');
    final root = s.drive.folder(['PetServe Z'])!;
    expect(account.folderId, root.id);
    for (final name in GoogleDriveBackend.subfolders) {
      expect(s.drive.folder(['PetServe Z', name]), isNotNull, reason: name);
    }
    final rules = s.drive.filesIn(account.rulesId!).map((f) => f.name).toList()
      ..sort();
    expect(rules, ['core.md', 'desk.md', 'memory.md', 'phone.md']);

    await s.storage.save(account.copyWith(folderId: 'gone'));
    await s.backend.ensureWorkspace();
    expect(
      s.drive.nodes.values.where((n) => n.isFolder && n.name == 'PetServe Z'),
      hasLength(1),
    );
    expect(s.drive.filesIn(account.rulesId!), hasLength(4));
    expect((await s.storage.read()).folderId, root.id);
  });

  test(
    'rules come from Drive and a missing core.md keeps the cached copy',
    () async {
      final s = _Setup();
      final account = await s.backend.signIn();
      final core = s.drive
          .filesIn(account.rulesId!)
          .firstWhere((f) => f.name == 'core.md');
      core.content = '- Xưng mình.';
      final read = await s.backend.readRules();
      expect(read.error, isNull);
      expect(
        read.rules!.firstWhere((r) => r.name == 'core.md').text,
        '- Xưng mình.',
      );

      core.trashed = true;
      final missing = await s.backend.readRules();
      expect(missing.rules, isNull);
      expect(missing.error, contains('core.md'));
    },
  );

  test('chat goes to one file per session and resending is safe', () async {
    final s = _Setup();
    final account = await s.backend.signIn();
    final first = await s.backend.appendChat([
      _entry('b', at: 2),
      _entry('a', at: 1),
      _entry('x', session: 's2'),
    ]);
    expect(first.stored, 3);
    final month = s.drive.folder(['PetServe Z', 'chats', '2026-12'])!;
    final files = s.drive.filesIn(month.id)
      ..sort((a, b) => a.name.compareTo(b.name));
    expect(files.map((f) => f.name), ['s1.jsonl', 's2.jsonl']);
    expect(_lines(files.first.content).map((l) => l['id']), ['a', 'b']);

    final again = await s.backend.appendChat([_entry('a'), _entry('c', at: 3)]);
    expect((again.stored, again.skipped), (1, 1));
    expect(_lines(files.first.content).map((l) => l['id']), ['a', 'b', 'c']);
    expect(s.drive.filesIn(month.id), hasLength(2));

    expect(await s.backend.deleteChatSession('s1'), 1);
    expect(files.first.trashed, isTrue);
    expect(files.last.trashed, isFalse);
    expect(account.chatsId, isNotNull);
  });

  test('bad chat entries are refused before anything is written', () async {
    final s = _Setup();
    await s.backend.signIn();
    final before = s.drive.requests.length;
    expect(
      () => s.backend.appendChat([_entry('ok'), _entry('bad id!')]),
      throwsFormatException,
    );
    expect(s.drive.requests.length, before);
  });

  test('an expired token is dropped and the call retried once', () async {
    final s = _Setup();
    await s.backend.signIn();
    s.drive.expireNext = 1;
    final read = await s.backend.readRules();
    expect(read.error, isNull);
    expect(s.tokens.invalidated, hasLength(1));

    s.drive.expireNext = 2;
    final failed = await s.backend.readRules();
    expect(failed.rules, isNull);
    expect(failed.error, contains('expired'));
  });

  test('Apps Script export is copied once without overwriting edited rules', () async {
    final s = _Setup();
    final account = await s.backend.signIn();
    final phone = s.drive
        .filesIn(account.rulesId!)
        .firstWhere((f) => f.name == 'phone.md');
    phone.content = '- Sửa trên thư mục mới.';
    final export = <String, dynamic>{
      'ok': true,
      'rules': [
        {'name': 'core.md', 'text': '- Quy tắc cũ.', 'updatedAt': 5},
        {'name': 'phone.md', 'text': '- Bản cũ.', 'updatedAt': 5},
      ],
      'chats': [
        {
          'name': '2026-11/phone-2026-11-30.jsonl',
          'text':
              '${jsonEncode({'id': 'o1', 'session': 'old', 'role': 'user', 'text': 'cũ', 'at': 10})}\n'
              '${jsonEncode({'id': 'o2', 'session': 'old', 'role': 'model', 'text': 'đáp', 'model': 'gemini', 'at': 11})}\n'
              'không phải json\n',
        },
      ],
    };
    final copied = await s.backend.importAppsScript(export);
    expect((copied.rules, copied.chats, copied.sessions), (1, 2, 1));
    final core = s.drive
        .filesIn(account.rulesId!)
        .firstWhere((f) => f.name == 'core.md');
    expect(core.content, '- Quy tắc cũ.');
    expect(phone.content, '- Sửa trên thư mục mới.');
    final month = s.drive.folder(['PetServe Z', 'chats', '2026-11'])!;
    final file = s.drive.filesIn(month.id).single;
    expect(file.name, 'old.jsonl');
    expect(_lines(file.content).map((l) => l['day']), [
      '2026-11-30',
      '2026-11-30',
    ]);
    expect((await s.storage.read()).migratedAt, isNotNull);

    final rerun = await s.backend.importAppsScript(export);
    expect((rerun.rules, rerun.chats), (0, 0));
    expect(_lines(file.content), hasLength(2));
  });

  test(
    'Drive Hub service routes chat and rules to Google when signed in',
    () async {
      final s = _Setup();
      await s.backend.signIn();
      var hubCalls = 0;
      final service = DriveHubService(
        configLoader: () async => const DriveHubConfig(),
        httpClient: MockClient((_) async {
          hubCalls++;
          return http.Response('{}', 500);
        }),
        google: s.backend,
      );
      expect(await service.isConfigured(), isTrue);
      final pushed = await service.appendChat(entries: [_entry('a')]);
      expect(pushed.ok, isTrue, reason: pushed.error);
      final config = await service.fetchConfig();
      expect(config.ok, isTrue);
      expect(config.rulesSupported, isTrue);
      expect(config.rules!.map((r) => r.name), contains('core.md'));
      final deleted = await service.deleteChatSession(
        session: 's1',
        days: ['2026-12-15'],
      );
      expect(deleted.ok, isTrue);
      expect(hubCalls, 0);

      s.tokens.denySilent = true;
      s.api.forgetToken();
      final queued = await service.appendChat(entries: [_entry('b')]);
      expect(queued.ok, isFalse);
      expect(queued.error, contains('đăng nhập Google'));
    },
  );

  test('signing out forgets the account but keeps Drive files', () async {
    final s = _Setup();
    await s.backend.signIn();
    await s.backend.appendChat([_entry('a')]);
    await s.backend.signOut();
    expect(await s.backend.isSignedIn(), isFalse);
    expect(s.drive.nodes.values.where((n) => n.trashed), isEmpty);
  });
}
