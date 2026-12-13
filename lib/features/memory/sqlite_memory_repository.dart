import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'memory_repository.dart';
import 'interpreter_mode.dart';
import 'models/chat_message.dart';

/// 2-Isolate-safe SQLite [ChatMemoryRepository] using WAL mode and short transactions.
class SqliteMemoryRepository implements ChatMemoryRepository {
  SqliteMemoryRepository({this.customPath});

  static const String databaseName = 'petserve.db';
  static const String tableName = 'chat_messages';
  static const int _databaseVersion = 3;

  /// Optional path override (useful for isolated tests).
  final String? customPath;

  Future<Database>? _dbFuture;

  Future<Database> _getDb() {
    final existing = _dbFuture;
    if (existing != null) {
      return existing;
    }
    final created = _openDb().catchError((Object error, StackTrace stackTrace) {
      _dbFuture = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    _dbFuture = created;
    return created;
  }

  Future<Database> _openDb() async {
    final path = customPath ?? p.join(await getDatabasesPath(), databaseName);
    return openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        // Use rawQuery on Android because PRAGMA statements returning rows
        // throw in db.execute().
        await db.rawQuery('PRAGMA journal_mode = WAL;');
        await db.rawQuery('PRAGMA busy_timeout = 3000;');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createSession(db);
        } else if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE conversation_state ADD COLUMN interpreter TEXT',
          );
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            role TEXT NOT NULL,
            content TEXT NOT NULL,
            model_used TEXT,
            is_fallback INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )
        ''');
        await _createSession(db);
        await db.execute('''
          CREATE INDEX idx_chat_messages_created_at
          ON $tableName (created_at DESC, id DESC)
        ''');
      },
    );
  }

  static Future<void> _createSession(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE conversation_state (id INTEGER PRIMARY KEY, session INTEGER NOT NULL, interpreter TEXT)',
    );
    await db.insert('conversation_state', {'id': 1, 'session': 0});
  }

  @override
  Future<(int, int)> revision() async {
    final db = await _getDb();
    final row = (await db.rawQuery(
      'SELECT session, (SELECT MAX(id) FROM chat_messages) AS last_id FROM conversation_state WHERE id = 1',
    )).single;
    return (row['session'] as int, row['last_id'] as int? ?? 0);
  }

  @override
  Future<int> countMessages() async {
    final db = await _getDb();
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM $tableName'),
        ) ??
        0;
  }

  @override
  Future<ConversationSnapshot> readConversation({int limit = 50}) async {
    final db = await _getDb();
    return db.transaction((txn) async {
      final version = (await txn.rawQuery(
        'SELECT session, interpreter, (SELECT MAX(id) FROM chat_messages) AS last_id FROM conversation_state WHERE id = 1',
      )).single;
      final rows = await txn.query(
        tableName,
        orderBy: 'created_at DESC, id DESC',
        limit: limit,
      );
      return ConversationSnapshot(
        version['session'] as int,
        rows.reversed.map(ChatMessage.fromMap).toList(),
        version['last_id'] as int? ?? 0,
        version['interpreter'] as String?,
      );
    });
  }

  @override
  Future<ChatMessage?> insertMessageIfSession(
    ChatMessage message,
    int session,
  ) async {
    final db = await _getDb();
    return db.transaction((txn) async {
      final state = (await txn.query(
        'conversation_state',
        where: 'id = 1',
      )).single;
      if (state['session'] != session) return null;
      return _insert(txn, message, state['interpreter'] as String?);
    });
  }

  Future<ChatMessage> _insert(
    Transaction txn,
    ChatMessage message,
    String? current,
  ) async {
    if (message.role == ChatRole.user) {
      final next = InterpreterMode.after(current, message.content);
      if (next != current) {
        await txn.update('conversation_state', {
          'interpreter': next,
        }, where: 'id = 1');
      }
    }
    final id = await txn.insert(tableName, message.toMap());
    return message.copyWith(id: id);
  }

  @override
  Future<ChatMessage> insertMessage(ChatMessage message) async {
    final db = await _getDb();
    return db.transaction((txn) async {
      final state = (await txn.query(
        'conversation_state',
        where: 'id = 1',
      )).single;
      return _insert(txn, message, state['interpreter'] as String?);
    });
  }

  @override
  Future<List<ChatMessage>> getRecentMessages({int limit = 10}) async {
    if (limit <= 0) return const <ChatMessage>[];
    final db = await _getDb();
    final rows = await db.query(
      tableName,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.reversed.map(ChatMessage.fromMap).toList(growable: false);
  }

  @override
  Future<List<ChatMessage>> getAllMessages({int limit = 50}) async {
    return getRecentMessages(limit: limit);
  }

  @override
  Future<void> clearHistory() async {
    final db = await _getDb();
    await db.transaction((txn) async {
      await txn.delete(tableName);
      await txn.rawUpdate(
        'UPDATE conversation_state SET session = session + 1, interpreter = NULL WHERE id = 1',
      );
    });
  }

  @override
  Future<void> save(MemoryEntry entry) async {
    await insertMessage(
      ChatMessage(
        role: ChatRole.user,
        content: entry.content,
        createdAt: entry.createdAt.toUtc().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Future<List<MemoryEntry>> getRecent({int limit = 10}) async {
    final recent = await getRecentMessages(limit: limit);
    return recent.reversed
        .map(
          (m) => MemoryEntry(
            id: '${m.id ?? 0}',
            content: m.toContextMemory(),
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              m.createdAt,
              isUtc: true,
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> clear() => clearHistory();

  Future<void> close() async {
    final dbFuture = _dbFuture;
    _dbFuture = null;
    if (dbFuture != null) {
      final db = await dbFuture;
      await db.close();
    }
  }
}
