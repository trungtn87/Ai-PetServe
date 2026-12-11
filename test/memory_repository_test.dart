import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/memory/sqlite_memory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

ChatMessage message(String text) =>
    ChatMessage.now(role: ChatRole.user, content: text);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  for (final sqlite in [false, true]) {
    test(
      '${sqlite ? 'SQLite' : 'RAM'} counts 51, displays 50 and clears to zero',
      () async {
        final dir = await Directory.systemTemp.createTemp('petserve-count-');
        final ChatMemoryRepository repo = sqlite
            ? SqliteMemoryRepository(customPath: '${dir.path}/test.db')
            : InMemoryChatRepository();
        try {
          for (var i = 0; i < 51; i++) {
            await repo.insertMessage(message('$i'));
          }
          expect(await repo.countMessages(), 51);
          expect((await repo.getAllMessages()).length, 50);
          expect((await repo.getAllMessages()).first.content, '1');
          await repo.clearHistory();
          expect(await repo.countMessages(), 0);
          expect(await repo.getAllMessages(), isEmpty);
        } finally {
          if (repo is SqliteMemoryRepository) await repo.close();
          await dir.delete(recursive: true);
        }
      },
    );
  }

  test('v1 migration preserves installed history', () async {
    final dir = await Directory.systemTemp.createTemp('petserve-migration-');
    final path = '${dir.path}/test.db';
    final old = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE chat_messages (id INTEGER PRIMARY KEY AUTOINCREMENT, role TEXT NOT NULL, content TEXT NOT NULL, model_used TEXT, is_fallback INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)',
        );
      },
    );
    await old.insert('chat_messages', message('installed history').toMap());
    await old.close();
    final repo = SqliteMemoryRepository(customPath: path);
    try {
      final snapshot = await repo.readConversation();
      expect(snapshot.session, 0);
      expect(snapshot.messages.single.content, 'installed history');
      await repo.clearHistory();
      expect((await repo.readConversation()).session, 1);
    } finally {
      await repo.close();
      await dir.delete(recursive: true);
    }
  });

  test('SQLite cross-isolate clear rejects late A after B', () async {
    final dir = await Directory.systemTemp.createTemp('petserve-isolates-');
    final path = '${dir.path}/test.db';
    final mainRepo = SqliteMemoryRepository(customPath: path);
    final aSession = (await mainRepo.readConversation()).session;
    await mainRepo.insertMessageIfSession(message('A'), aSession);
    await Isolate.run(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final appRepo = SqliteMemoryRepository(customPath: path);
      await appRepo.clearHistory();
      final bSession = (await appRepo.readConversation()).session;
      await appRepo.insertMessageIfSession(message('B'), bSession);
      await appRepo.close();
    });
    expect(
      await mainRepo.insertMessageIfSession(message('late A'), aSession),
      isNull,
    );
    expect((await mainRepo.getAllMessages()).map((m) => m.content), ['B']);
    await mainRepo.close();
    await dir.delete(recursive: true);
  });
}
