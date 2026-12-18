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

  test('a version-2 chat opens in v1.2 with a durable interpreter shared by both engines', () async {
    final dir = await Directory.systemTemp.createTemp('voice-upgrade-');
    final path = '${dir.path}/chat.db';
    final old = await openDatabase(
      path,
      version: 2,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE chat_messages (id INTEGER PRIMARY KEY AUTOINCREMENT, role TEXT NOT NULL, content TEXT NOT NULL, model_used TEXT, is_fallback INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE conversation_state (id INTEGER PRIMARY KEY, session INTEGER NOT NULL)',
        );
        await db.insert('conversation_state', {'id': 1, 'session': 7});
        await db.insert('chat_messages', message('tin cũ').toMap());
      },
    );
    await old.close();
    final repo = SqliteMemoryRepository(customPath: path);
    try {
      expect((await repo.readConversation()).messages.single.content, 'tin cũ');
      await repo.insertMessageIfSession(
        message('Z, làm phiên dịch Việt–Anh'),
        7,
      );
      for (var i = 0; i < 12; i++) {
        await repo.insertMessageIfSession(message('Hello $i'), 7);
      }
      final other = SqliteMemoryRepository(customPath: path);
      expect(
        (await other.readConversation(limit: 1)).interpreter,
        contains('Việt–Anh'),
      );
      await other.insertMessageIfSession(message('Dừng phiên dịch'), 7);
      expect((await repo.readConversation()).interpreter, isNull);
      await other.insertMessageIfSession(
        message('Làm phiên dịch Việt–Nhật'),
        7,
      );
      await repo.clearHistory();
      expect((await other.readConversation()).interpreter, isNull);
      expect(
        await other.insertMessageIfSession(
          message('Làm phiên dịch Việt–Anh'),
          7,
        ),
        isNull,
      );
    } finally {
      await repo.close();
      await dir.delete(recursive: true);
    }
  });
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

  test(
    'chat sync lease excludes another isolate and fences stale owners',
    () async {
      final dir = await Directory.systemTemp.createTemp('chat-lease-');
      final path = '${dir.path}/petserve.db';
      final repo = SqliteMemoryRepository(customPath: path);
      try {
        await repo.insertMessage(message('A'));
        final entry = (await repo.pendingEntries()).single;
        final first = (await repo.tryAcquireSyncLease())!;
        expect(
          await Isolate.run(() async {
            sqfliteFfiInit();
            databaseFactory = databaseFactoryFfi;
            final other = SqliteMemoryRepository(customPath: path);
            try {
              return await other.tryAcquireSyncLease() == null;
            } finally {
              await other.close();
            }
          }),
          isTrue,
        );
        // Simulate a crash and expiry without a 90-second sleep.
        final db = await openDatabase(path);
        await db.rawUpdate('UPDATE chat_log_lease SET expires = 0');
        await expectLater(first.renew(), throwsStateError);
        final next = (await repo.tryAcquireSyncLease())!;
        await expectLater(first.canWrite(entry.session), throwsStateError);
        await expectLater(first.markSynced([entry.uid]), throwsStateError);
        await first.release();
        expect(await repo.tryAcquireSyncLease(), isNull);
        expect(await next.canWrite(entry.session), isTrue);
        expect((await repo.counts()).pending, 1);
        await repo.deleteSession(entry.session);
        expect(await next.canWrite(entry.session), isFalse);
        final op = (await repo.pendingDeletes()).single;
        await expectLater(first.completeDelete(op.id), throwsStateError);
        expect((await repo.counts()).deletes, 1);
        await next.release();
      } finally {
        await repo.close();
        await dir.delete(recursive: true);
      }
    },
  );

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
