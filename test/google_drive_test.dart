// G1: điện thoại gọi thẳng Google Drive API. Chỉ dùng Drive giả và dữ liệu giả.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/chat_log/chat_log_sync.dart';
import 'package:petserve/features/chat_log/chat_log_store.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/google_drive_backend.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/memory/sqlite_memory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('ChatLogSync app + overlay', () {
    late _Setup s;
    late SqliteMemoryRepository repo;
    late ChatLogSync app;
    late ChatLogSync overlay;

    setUp(() async {
      s = _Setup();
      await s.backend.signIn();
      final dir = await Directory.systemTemp.createTemp('chat-sync-');
      repo = SqliteMemoryRepository(customPath: '${dir.path}/petserve.db');
      ChatLogSync sync(GoogleDriveBackend backend) => ChatLogSync(
        store: repo,
        hub: DriveHubService(
          configLoader: () async => const DriveHubConfig(),
          google: backend,
        ),
      );
      app = sync(s.backend);
      overlay = sync(
        GoogleDriveBackend(
          storage: s.storage,
          api: DriveApiClient(
            tokens: FakeTokens(),
            email: () async => (await s.storage.read()).email,
            httpClient: s.drive.client,
          ),
        ),
      );
      addTearDown(() async {
        app.dispose();
        overlay.dispose();
        await repo.close();
        await dir.delete(recursive: true);
      });
    });

    Future<void> insert(int i) async {
      await repo.insertMessage(
        ChatMessage(
          role: ChatRole.user,
          content: 'tin $i',
          createdAt: DateTime(2026, 12, 15, 8).millisecondsSinceEpoch + i,
        ),
      );
    }

    test('Hai engine và đổi tài khoản chỉ đẩy phần thường của phiên', () async {
      Future<void> addPrivate(int i) async {
        await repo.insertMessage(
          ChatMessage(
            role: ChatRole.model,
            content: 'riêng $i',
            private: true,
            sentNote: 'số giả',
            createdAt: DateTime(2026, 12, 15, 8).millisecondsSinceEpoch + i,
          ),
        );
      }

      final requests = s.drive.requests.length;
      await addPrivate(0);
      await app.syncNow();
      await repo.deleteSession((await repo.sessions()).single.id);
      await overlay.syncNow();
      expect(s.drive.requests, hasLength(requests));

      await insert(1);
      await addPrivate(2);
      await repo.close();
      await s.backend.signOut();
      s.drive.email = 'other@example.com';
      await s.backend.signIn();
      await overlay.syncNow();
      await addPrivate(3);
      await insert(4);
      await app.syncNow();
      await overlay.syncNow();
      final file = s.drive.nodes.values.singleWhere(
        (node) => node.name.endsWith('.jsonl'),
      );
      expect(_lines(file.content).map((line) => line['text']), ['tin 1', 'tin 4']);
      expect(file.content, isNot(contains('số giả')));
      final session = (await repo.sessions()).single;
      expect(session.count, 4);
      expect(session.pending, 0);
      await repo.deleteSession(session.id);
      await overlay.syncNow();
      expect(file.trashed, isTrue);
      expect(await repo.countMessages(), 0);
    });

    test('01D/01I only the original account can claim sessions bound before the first upload', () async {
      final first = await s.storage.read();
      final second = first.copyWith(email: 'second@example.invalid');
      final db = SqliteMemoryRepository(
        customPath: repo.customPath,
        destination: () async => chatDestination(
          DriveHubConfig.google((await s.storage.read()).cacheScope!),
        ),
      );
      addTearDown(db.close);
      await db.insertMessage(
        ChatMessage.now(role: ChatRole.user, content: 'first'),
      );
      await db.insertMessage(
        ChatMessage.now(
          role: ChatRole.user,
          content: 'local only',
          private: true,
        ),
      );
      final pending = (await db.pendingEntries()).single;
      await db.close();
      await s.storage.save(second);
      await db.insertMessage(
        ChatMessage.now(role: ChatRole.user, content: 'second'),
      );
      await app.syncNow();
      expect((await repo.pendingEntries()).single.uid, pending.uid);
      expect((await repo.entries(pending.session)).last.private, isTrue);
      final files = s.drive.nodes.values.where(
        (n) => n.name.endsWith('.jsonl'),
      );
      expect(_lines(files.single.content).single['text'], 'second');
      await s.storage.save(first);
      await overlay.syncNow();
      expect((await repo.counts()).pending, 0);
      expect(
        files.expand((f) => _lines(f.content)).map((e) => e['text']),
        unorderedEquals(['first', 'second']),
      );
    });

    // Hold a specific HTTP request until the other engine has run. A fixed
    // sleep alone would not guarantee that we hit the intended race.
    Future<void> overlap(
      bool Function(http.Request) matches,
      Future<void> Function() change,
    ) async {
      final started = Completer<void>();
      final resume = Completer<void>();
      s.drive.extra = (request) async {
        if (!started.isCompleted && matches(request)) {
          started.complete();
          await resume.future;
        }
        return null;
      };
      final pushing = app.syncNow();
      try {
        await started.future.timeout(const Duration(seconds: 5));
        await change();
        final requests = s.drive.requests.length;
        await overlay.syncNow();
        expect(s.drive.requests, hasLength(requests));
        expect(overlay.status.value.error, isNull);
      } finally {
        resume.complete();
        await pushing;
      }
      expect(app.status.value.error, isNull);
      expect((await repo.counts()).pending, 0);
      expect((await repo.counts()).deletes, 0);
    }

    for (final success in [true, false]) {
      test(
        'dispose during HTTP upload (success: $success) releases the lease',
        () async {
          await insert(0);
          final started = Completer<void>();
          final resume = Completer<void>();
          s.drive.extra = (request) async {
            if (request.url.path == '/upload/drive/v3/files') {
              started.complete();
              await resume.future;
              if (!success) return http.Response('offline', 503);
            }
            return null;
          };
          final pushing = app.syncNow();
          await started.future.timeout(const Duration(seconds: 5));
          final status = app.status.value;
          expect(app.syncNow(), same(pushing));
          app.dispose();
          resume.complete();
          await expectLater(pushing, completes);
          expect(app.status.value, same(status));
          expect((await repo.counts()).pending, success ? 0 : 1);
          final lease = await repo.tryAcquireSyncLease();
          expect(lease, isNotNull);
          await lease!.release();
        },
      );
    }

    test('01A/B invalid middle line preserves copies, 50 waiting rows do not block a healthy session', () async {
      for (var i = 0; i < 50; i++) {
        await insert(i);
      }
      final id = (await repo.sessions()).single.id;
      final month = s.drive.add(
        '2026-12',
        (await s.storage.read()).chatsId!,
        folder: true,
      );
      final first = jsonEncode(_entry('old1', session: id)..remove('day'));
      final last = jsonEncode(_entry('old2', session: id));
      final original = '$first\n\n{"invalid":"PRIVATE-EXAMPLE"\n$last\n';
      final file = s.drive.add('$id.jsonl', month.id, content: original)
        ..appProperties['petserveSession'] = id;
      final copy = s.drive.add('$id.jsonl', month.id, content: last);
      await repo.clearHistory();
      await insert(51);
      await app.syncNow().timeout(const Duration(seconds: 5));
      expect(app.status.value.error, contains('dòng 3'));
      expect(app.status.value.error, isNot(contains('PRIVATE-EXAMPLE')));
      expect(file.content, original);
      expect(copy.content, last);
      expect([file.trashed, copy.trashed], [false, false]);
      expect((await repo.counts()).pending, 50);
      expect((await repo.sessions()).first.pending, 0);
      file.content = '$first\n$last\n';
      await overlay.syncNow();
      expect((await repo.counts()).pending, 0);
      expect(
        _lines(file.content).map((row) => row['id']).toSet(),
        hasLength(52),
      );
      expect(_lines(file.content), hasLength(52));
      expect(copy.trashed, isTrue);
    });

    test('01D account switch during a 401 never redirects a pending upload or delete', () async {
      await insert(1);
      final original = await s.storage.read();
      final other = original.copyWith(email: 'another@example.com');
      var switched = false;
      s.drive.extra = (request) async {
        if (request.method == 'POST' && !switched) {
          switched = true;
          await s.storage.save(other);
          return http.Response('{}', 401);
        }
        return null;
      };
      await app.syncNow();
      expect(switched, isTrue);
      expect((await repo.counts()).pending, 1);
      await repo.close();
      await overlay.syncNow();
      expect((await repo.counts()).pending, 1);
      expect(
        s.drive.nodes.values.where((n) => n.name.endsWith('.jsonl')),
        isEmpty,
      );
      await s.storage.save(original);
      await app.syncNow();
      final file = s.drive.nodes.values.singleWhere(
        (n) => n.name.endsWith('.jsonl'),
      );
      await repo.deleteSession((await repo.sessions()).single.id);
      await s.storage.save(other);
      await overlay.syncNow();
      expect(file.trashed, isFalse);
      expect((await repo.counts()).deletes, 1);
      await s.storage.save(original);
      await overlay.syncNow();
      expect(file.trashed, isTrue);
      expect((await repo.counts()).deletes, 0);
    });

    test('parallel pushes preserve every id with one month and file', () async {
      await insert(0);
      await overlap(
        (r) => r.method == 'POST' && r.url.path == '/drive/v3/files',
        () async {
          for (var i = 1; i <= 52; i++) {
            await insert(i);
          }
        },
      );
      await insert(53);
      await overlap(
        (r) => r.url.queryParameters['alt'] == 'media',
        () => insert(54),
      );
      final session = (await repo.sessions()).single.id;
      final nodes = s.drive.nodes.values;
      final month = nodes.singleWhere((n) => n.isFolder && n.name == '2026-12');
      final file = nodes.singleWhere((n) => n.name == '$session.jsonl');
      expect(s.drive.filesIn(month.id), [file]);
      expect(
        _lines(file.content).map((line) => line['id']),
        (await repo.entries(session)).map((e) => e.uid),
      );
      expect(_lines(file.content), hasLength(55));
    });

    test('deletion during folder creation prevents the upload', () async {
      await insert(0);
      final session = (await repo.sessions()).single.id;
      await overlap(
        (r) => r.method == 'POST' && r.url.path == '/drive/v3/files',
        () async {
          await repo.deleteSession(session);
        },
      );
      expect(
        s.drive.nodes.values.where((n) => n.name == '$session.jsonl'),
        isEmpty,
      );
      expect(await repo.sessions(), isEmpty);
    });

    test(
      'deletion during download skips PATCH and trashes the old file',
      () async {
        await insert(0);
        await overlay.syncNow();
        final session = (await repo.sessions()).single.id;
        await insert(1);
        await overlap((r) => r.url.queryParameters['alt'] == 'media', () async {
          await repo.deleteSession(session);
        });
        final file = s.drive.nodes.values.singleWhere(
          (n) => n.name == '$session.jsonl',
        );
        expect(file.trashed, isTrue);
        expect(_lines(file.content), hasLength(1));
        expect(await repo.entries(session), isEmpty);
      },
    );

    test(
      'deletion during POST works even before Drive lists the new file',
      () async {
        await insert(0);
        final session = (await repo.sessions()).single.id;
        await overlap(
          (r) => r.method == 'POST' && r.url.path == '/upload/drive/v3/files',
          () async {
            await repo.deleteSession(session);
            s.drive.extra = (request) async {
              final q = request.url.queryParameters['q'] ?? '';
              if (q.contains(session)) {
                return http.Response('{"files":[]}', 200);
              }
              return null;
            };
            await insert(1);
          },
        );
        final files = s.drive.nodes.values.where(
          (n) => n.name.endsWith('.jsonl'),
        );
        expect(
          files.singleWhere((n) => n.name == '$session.jsonl').trashed,
          isTrue,
        );
        final kept = files.singleWhere((n) => !n.trashed);
        expect(_lines(kept.content).single['text'], 'tin 1');
        expect(await repo.entries(session), isEmpty);
      },
    );
  });

  test(
    'duplicate months and files are reused, merging overlapping IDs once',
    () async {
      final s = _Setup();
      final chats = (await s.backend.signIn()).chatsId!;
      final a = s.drive.add('2026-12', chats, folder: true);
      final b = s.drive.add('2026-12', chats, folder: true);
      final copy = s.drive.add(
        's1.jsonl',
        a.id,
        content: jsonEncode(_entry('a')),
      );
      final tagged = s.drive.add(
        's1.jsonl',
        b.id,
        content: [
          jsonEncode(_entry('a')),
          jsonEncode(_entry('b', at: 2)),
        ].join('\n'),
      )..appProperties['petserveSession'] = 's1';
      final orphan = s.drive.add(
        's2.jsonl',
        b.id,
        content: jsonEncode(_entry('x', session: 's2')),
      );
      final before = s.drive.nodes.length;
      await s.backend.appendChat([
        _entry('c', at: 3),
        _entry('y', session: 's2', at: 2),
      ]);
      expect(s.drive.nodes, hasLength(before));
      expect(copy.trashed, isTrue);
      expect(tagged.trashed, isFalse);
      expect(_lines(tagged.content).map((line) => line['id']), ['a', 'b', 'c']);
      expect(_lines(orphan.content).map((line) => line['id']), ['x', 'y']);
      await s.backend.deleteChatSession('s2', days: ['2026-12-15']);
      expect(orphan.trashed, isTrue);
    },
  );

  test(
    'a name collision with unrelated data does not overwrite or trash it',
    () async {
      final s = _Setup();
      final chats = (await s.backend.signIn()).chatsId!;
      final month = s.drive.add('2026-12', chats, folder: true);
      final original = jsonEncode(_entry('x', session: 'other'));
      final file = s.drive.add('s1.jsonl', month.id, content: original);
      await expectLater(
        s.backend.appendChat([_entry('a')]),
        throwsFormatException,
      );
      await expectLater(
        s.backend.deleteChatSession('s1', days: ['2026-12-15']),
        throwsFormatException,
      );
      expect(s.drive.filesIn(month.id), [file]);
      expect(file.content, original);
    },
  );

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

  test(
    'a chat upload replaces a trashed chats folder without signing in again',
    () async {
      final s = _Setup();
      final old = await s.backend.signIn();
      await s.api.trash(old.chatsId!);
      await s.backend.appendChat([_entry('one')]);
      final chats = s.drive.folder(['PetServe Z', 'chats'])!;
      expect(chats.id, isNot(old.chatsId));
      expect(s.storage.account.chatsId, chats.id);
      expect(s.storage.account.sheetId, old.sheetId);
      final month = s.drive.folder(['PetServe Z', 'chats', '2026-12'])!;
      expect(s.drive.filesIn(month.id).single.name, 's1.jsonl');
    },
  );

  test(
    'ensureWorkspace replaces missing rules and keeps the existing sheet',
    () async {
      final s = _Setup();
      final old = await s.backend.signIn();
      s.drive.nodes.remove(old.rulesId);
      final current = await s.backend.ensureWorkspace();
      expect(current.rulesId, isNot(old.rulesId));
      expect(current.sheetId, old.sheetId);
      expect(current.chatsId, old.chatsId);
      expect((await s.backend.readRules()).error, isNull);
    },
  );

  test('workspace repair does not undo a sign-out during HTTP', () async {
    final s = _Setup();
    final old = await s.backend.signIn();
    await s.api.trash(old.chatsId!);
    final handle = s.drive.extra!;
    s.drive.extra = (request) async {
      if (request.url.path.endsWith('/values:batchGet')) {
        await s.backend.signOut();
      }
      return handle(request);
    };
    await expectLater(s.backend.ensureWorkspace(), throwsStateError);
    expect(await s.backend.isSignedIn(), isFalse);
  });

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

  test('01A tagged rows must match the session and the complete content for each ID', () async {
    final s = _Setup();
    await s.backend.signIn();
    await s.backend.appendChat([_entry('a')]);
    final file = s.drive.nodes.values.singleWhere((n) => n.name == 's1.jsonl');
    for (final row in [
      _entry('a')..['text'] = 'changed',
      _entry('b')..['at'] = 'later',
      _entry('c')..['role'] = 'invalid',
      _entry('d', session: 'other'),
      _entry('e')..['day'] = '2026-02-31',
      _entry('f')..remove('text'),
      _entry('g')..remove('id'),
    ]) {
      final original = file.content = jsonEncode(row);
      await expectLater(
        s.backend.appendChat([_entry('a')]),
        throwsA(isA<ChatFileProblem>()),
      );
      expect(file.content, original);
      expect(file.trashed, isFalse);
    }
  });

  test('01A never replace invalid UTF-8 with a replacement character during merge', () async {
    final s = _Setup();
    await s.backend.signIn();
    await s.backend.appendChat([_entry('a')]);
    final file = s.drive.nodes.values.singleWhere((n) => n.name == 's1.jsonl');
    final bytes = utf8.encode(file.content);
    s.drive.extra = (req) async => req.url.queryParameters['alt'] == 'media'
        ? http.Response.bytes([...bytes, 0xff, 10], 200)
        : null;
    await expectLater(
      s.backend.appendChat([_entry('b')]),
      throwsA(isA<ChatFileProblem>().having((e) => e.message, 'line', contains('dòng 2'))),
    );
    expect(utf8.encode(file.content), bytes);
    expect(file.trashed, isFalse);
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

  test('401 still retries with a fresh token when invalidate throws', () async {
    final s = _Setup();
    s.tokens.failInvalidate = true;
    s.drive.expireNext = 1;
    expect(await s.api.accountEmail(), s.drive.email);
    expect(s.tokens.invalidated, ['tok1']);
    expect(s.tokens.issued, 2);
    expect(s.drive.requests, ['GET /drive/v3/about', 'GET /drive/v3/about']);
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
