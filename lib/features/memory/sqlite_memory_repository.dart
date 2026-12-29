import 'dart:convert';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/storage/google_drive_storage.dart';
import '../../core/storage/drive_hub_storage.dart';
import '../chat_log/chat_log_store.dart';
import '../chat_log/vietnamese_fold.dart';
import 'memory_repository.dart';
import 'interpreter_mode.dart';
import 'models/chat_message.dart';

/// 2-Isolate-safe SQLite [ChatMemoryRepository] using WAL mode and short transactions.
class SqliteMemoryRepository implements ChatMemoryRepository, ChatLogStore {
  SqliteMemoryRepository({this.customPath, this.destination});

  factory SqliteMemoryRepository.onDevice() => SqliteMemoryRepository(
    destination: () async {
      final scope = (await const FlutterGoogleDriveStorage().read()).cacheScope;
      return chatDestination(
        scope == null
            ? await const FlutterDriveHubStorage().readConfig()
            : DriveHubConfig.google(scope),
      );
    },
  );

  final Future<String?> Function()? destination;

  Future<String?> _target() async {
    try {
      return await destination?.call();
    } catch (_) {
      // Keep local chat available. An existing session keeps its original
      // binding. Unbound/offline sessions are claimed at the first sync.
      return null;
    }
  }

  static const String databaseName = 'petserve.db';
  static const String tableName = 'chat_messages';
  static const int _databaseVersion = 5;
  static const String logTable = 'chat_log';
  static const String logOpsTable = 'chat_log_ops';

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
        // Switching to WAL can itself need a lock held by the other engine.
        await db.rawQuery('PRAGMA busy_timeout = 3000;');
        await db.rawQuery('PRAGMA journal_mode = WAL;');
      },
      onOpen: (db) async {
        // Also covers existing v4 installations without rewriting chat data.
        await db.execute('''
          CREATE TABLE IF NOT EXISTS chat_log_lease (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            owner TEXT NOT NULL,
            expires INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE TABLE IF NOT EXISTS chat_log_target (session TEXT PRIMARY KEY, destination TEXT NOT NULL)',
        );
        // Existing v5 rows predate account bindings. Pin them once, including
        // previously confirmed sessions that might later be deleted.
        final target = await _target();
        if (target != null) {
          await db.rawInsert(
            'INSERT OR IGNORE INTO chat_log_target (session,destination) '
            'SELECT session, ? FROM chat_log WHERE private=0 '
            'UNION SELECT session, ? FROM chat_log_ops',
            [target, target],
          );
        }
        // Separate, local-only scratch space. Never enqueue a chat-log entry.
        await db.execute(
          'CREATE TABLE IF NOT EXISTS action_slot (id INTEGER PRIMARY KEY, enabled INTEGER NOT NULL, body TEXT, expires INTEGER)',
        );
        await db.execute(
          'INSERT OR IGNORE INTO action_slot(id,enabled) VALUES (1,1)',
        );
        await db.execute(
          'CREATE TRIGGER IF NOT EXISTS clear_actions AFTER UPDATE OF session ON conversation_state WHEN NEW.session != OLD.session BEGIN UPDATE action_slot SET body=NULL,expires=NULL; END',
        );
        await db.deleteExpiredActions();
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createSession(db);
        } else if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE conversation_state ADD COLUMN interpreter TEXT',
          );
        }
        if (oldVersion < 4) {
          await _createChatLog(db);
        }
        if (oldVersion < 5) await _addPrivacy(db);
        if (oldVersion < 4) await _backfillChatLog(db);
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
        await _createChatLog(db);
        await _addPrivacy(db);
      },
    );
  }

  Future<(bool, String?)> actionSlot() async {
    final db = await _getDb();
    final row = (await db.query('action_slot')).single;
    if (row['expires'] != null &&
        (row['expires'] as int) <= DateTime.now().millisecondsSinceEpoch) {
      await db.deleteExpiredActions();
      return (row['enabled'] == 1, null);
    }
    return (row['enabled'] == 1, row['body'] as String?);
  }

  Future<void> enableActions(bool value) async {
    final db = await _getDb();
    await db.update('action_slot', {
      'enabled': value ? 1 : 0,
      if (!value) 'body': null,
      if (!value) 'expires': null,
    });
  }

  Future<bool> exchangeActions(
    int session,
    String? before,
    String? after,
    int? deadline,
  ) async {
    final db = await _getDb();
    return await db.rawUpdate(
          '''
      UPDATE action_slot SET body=?, expires=?
      WHERE id=1 AND enabled=1 AND body IS ? AND (expires IS NULL OR expires>?)
      AND (SELECT session FROM conversation_state WHERE id=1)=?
    ''',
          [
            after,
            deadline,
            before,
            DateTime.now().millisecondsSinceEpoch,
            session,
          ],
        ) ==
        1;
  }

  static Future<void> _addPrivacy(DatabaseExecutor db) async {
    for (final table in [tableName, logTable]) {
      await db.execute(
        'ALTER TABLE $table ADD COLUMN private INTEGER NOT NULL DEFAULT 0',
      );
    }
    await db.execute('ALTER TABLE $tableName ADD COLUMN sent_note TEXT');
  }

  static Future<void> _createChatLog(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE $tableName ADD COLUMN log_uid TEXT');
    for (final column in [
      'log_session TEXT',
      'log_last_at INTEGER',
      'log_conv INTEGER',
    ]) {
      await db.execute('ALTER TABLE conversation_state ADD COLUMN $column');
    }
    await db.execute('''
      CREATE TABLE $logTable (
        uid TEXT PRIMARY KEY,
        session TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        plain TEXT NOT NULL,
        model_used TEXT,
        created_at INTEGER NOT NULL,
        day TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_chat_log_session ON $logTable (session, created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_chat_log_synced ON $logTable (synced, created_at)',
    );
    await db.execute('''
      CREATE TABLE $logOpsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session TEXT NOT NULL,
        days TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
  }

  /// Đưa tin cũ (trước M2) vào nhật ký, chia phiên theo khoảng nghỉ 30 phút.
  static Future<void> _backfillChatLog(DatabaseExecutor db) async {
    final rows = await db.query(tableName, orderBy: 'created_at ASC, id ASC');
    String? session;
    int? lastAt;
    for (final row in rows) {
      final message = ChatMessage.fromMap(row);
      if (session == null ||
          lastAt == null ||
          message.createdAt - lastAt > chatLogSessionGap.inMilliseconds) {
        session = newLogSessionId(message.createdAt);
      }
      lastAt = message.createdAt;
      final uid = newLogUid();
      await db.update(
        tableName,
        {'log_uid': uid},
        where: 'id = ?',
        whereArgs: [message.id],
      );
      await db.insert(logTable, _logRow(uid, session, message));
    }
    if (session != null) {
      await db.rawUpdate(
        'UPDATE conversation_state SET log_session = ?, log_last_at = ?, log_conv = session WHERE id = 1',
        [session, lastAt],
      );
    }
  }

  static final Random _random = Random.secure();

  static String _hex(int bytes) => List.generate(
    bytes,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static String newLogUid() => _hex(12);

  /// Mã phiên dễ đọc: p20261215-0830-ab12 (giờ máy lúc bắt đầu).
  static String newLogSessionId(int createdAtMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(createdAtMs);
    String two(int v) => v.toString().padLeft(2, '0');
    return 'p${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}-${_hex(2)}';
  }

  static String logDay(int createdAtMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(createdAtMs);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}';
  }

  static Map<String, Object?> _logRow(
    String uid,
    String session,
    ChatMessage message,
  ) => {
    'uid': uid,
    'session': session,
    'role': message.role.name,
    'content': message.content,
    'plain': foldVietnamese(message.content),
    'model_used': message.modelUsed,
    'created_at': message.createdAt,
    'day': logDay(message.createdAt),
    'synced': 0,
    'private': message.private ? 1 : 0,
  };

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
  Future<ConversationSnapshot> forReply() => _snapshot(10, forReply: true);

  @override
  Future<ConversationSnapshot> readConversation({int limit = 50}) =>
      _snapshot(limit);

  Future<ConversationSnapshot> _snapshot(
    int limit, {
    bool forReply = false,
  }) async {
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
      final messages = rows.reversed.map(ChatMessage.fromMap).toList();
      final ordinary = forReply && messages.any((m) => m.private)
          ? (await _ordinary(txn, limit)).reversed
          : messages;
      return ConversationSnapshot(
        version['session'] as int,
        messages,
        version['last_id'] as int? ?? 0,
        version['interpreter'] as String?,
        forReply ? ordinary.map((m) => m.toContextMemory()).toList() : const [],
      );
    });
  }

  @override
  Future<ChatMessage?> insertMessageIfSession(
    ChatMessage message,
    int session,
  ) async {
    final db = await _getDb();
    final target = message.private ? null : await _target();
    return db.transaction((txn) async {
      final state = (await txn.query(
        'conversation_state',
        where: 'id = 1',
      )).single;
      if (state['session'] != session) return null;
      return _insert(txn, message, state, target);
    });
  }

  Future<ChatMessage> _insert(
    Transaction txn,
    ChatMessage message,
    Map<String, Object?> state,
    String? target,
  ) async {
    final current = state['interpreter'] as String?;
    if (message.role == ChatRole.user) {
      final next = InterpreterMode.after(current, message.content);
      if (next != current) {
        await txn.update('conversation_state', {
          'interpreter': next,
        }, where: 'id = 1');
      }
    }
    final conversation = state['session'] as int;
    var logSession = state['log_session'] as String?;
    final lastAt = state['log_last_at'] as int?;
    if (logSession == null ||
        lastAt == null ||
        state['log_conv'] != conversation ||
        message.createdAt - lastAt > chatLogSessionGap.inMilliseconds) {
      logSession = newLogSessionId(message.createdAt);
    }
    if (target != null) {
      if (!await _claimTarget(txn, logSession, target)) {
        logSession = newLogSessionId(message.createdAt);
        await txn.insert('chat_log_target', {
          'session': logSession,
          'destination': target,
        });
      }
    }
    final uid = newLogUid();
    final id = await txn.insert(tableName, {
      ...message.toMap(),
      'log_uid': uid,
    });
    await txn.insert(logTable, _logRow(uid, logSession, message));
    await txn.update('conversation_state', {
      'log_session': logSession,
      'log_last_at': message.createdAt,
      'log_conv': conversation,
    }, where: 'id = 1');
    return message.copyWith(id: id);
  }

  @override
  Future<ChatMessage> insertMessage(ChatMessage message) async {
    final db = await _getDb();
    final target = message.private ? null : await _target();
    return db.transaction((txn) async {
      final state = (await txn.query(
        'conversation_state',
        where: 'id = 1',
      )).single;
      return _insert(txn, message, state, target);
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

  Future<List<ChatMessage>> _ordinary(DatabaseExecutor db, int limit) async {
    final rows = await db.query(
      tableName,
      where: 'private = 0',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(ChatMessage.fromMap).toList();
  }

  @override
  Future<List<MemoryEntry>> getRecent({int limit = 10}) async {
    if (limit <= 0) return const [];
    final db = await _getDb();
    return (await _ordinary(db, limit))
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

  // ---------------------------------------------------------------------------
  // ChatLogStore (M2)
  // ---------------------------------------------------------------------------

  @override
  Future<List<ChatLogEntry>> pendingEntries({
    int limit = 50,
    ChatLogEntry? after,
  }) async {
    final db = await _getDb();
    final rows = await db.query(
      logTable,
      where: after == null ? 'private = 0 AND synced = 0' : 'private = 0 AND synced = 0 AND (created_at > ? OR (created_at = ? AND uid > ?))',
      whereArgs: after == null
          ? null
          : [after.createdAt, after.createdAt, after.uid],
      orderBy: 'created_at ASC, uid ASC',
      limit: limit,
    );
    return rows.map(ChatLogEntry.fromRow).toList(growable: false);
  }

  @override
  Future<ChatLogLease?> tryAcquireSyncLease() async {
    final db = await _getDb();
    // sqflite uses BEGIN IMMEDIATE for exclusive: false. Never hold the
    // transaction across a network call or block local chat/deletion.
    return db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final rows = await txn.query('chat_log_lease');
      if (rows.isNotEmpty && (rows.single['expires'] as int) > now) return null;
      final owner = _hex(16);
      await txn.insert('chat_log_lease', {
        'id': 1,
        'owner': owner,
        'expires': now + ChatLogLease.lifetime.inMilliseconds,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return _SqliteChatLogLease(db, owner);
    }, exclusive: false);
  }

  @override
  Future<List<ChatLogDelete>> pendingDeletes() async {
    final db = await _getDb();
    final rows = await db.query(logOpsTable, orderBy: 'id ASC');
    return rows
        .map(
          (row) => ChatLogDelete(
            id: row['id'] as int,
            session: row['session'] as String,
            days: (jsonDecode(row['days'] as String) as List)
                .map((d) => d.toString())
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<ChatLogCounts> counts() async {
    final db = await _getDb();
    final row = (await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM $logTable WHERE private = 0 AND synced = 0) AS pending, '
      '(SELECT COUNT(*) FROM $logOpsTable) AS deletes',
    )).single;
    return ChatLogCounts(
      pending: row['pending'] as int? ?? 0,
      deletes: row['deletes'] as int? ?? 0,
    );
  }

  @override
  Future<List<ChatLogSession>> sessions({
    String query = '',
    int limit = 200,
  }) async {
    final db = await _getDb();
    final folded = foldVietnamese(query.trim());
    final like =
        '%${folded.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final filter = folded.isEmpty
        ? ''
        : "WHERE session IN (SELECT session FROM $logTable WHERE plain LIKE ? ESCAPE '\\')";
    final rows = await db.rawQuery(
      'SELECT session, MIN(created_at) AS started, MAX(created_at) AS ended, '
      'MIN(private) AS only_private, COUNT(*) AS n, SUM(CASE WHEN private = 0 AND synced = 0 THEN 1 ELSE 0 END) AS pending '
      'FROM $logTable $filter GROUP BY session ORDER BY ended DESC LIMIT ?',
      [if (folded.isNotEmpty) like, limit],
    );
    final result = <ChatLogSession>[];
    for (final row in rows) {
      final id = row['session'] as String;
      final previewRows = await db.query(
        logTable,
        columns: ['content', 'private'],
        where: folded.isEmpty
            ? "session = ? AND role = 'user'"
            : "session = ? AND plain LIKE ? ESCAPE '\\'",
        whereArgs: [id, if (folded.isNotEmpty) like],
        orderBy: 'created_at ASC, uid ASC',
        limit: 1,
      );
      final fallback = previewRows.isEmpty
          ? await db.query(
              logTable,
              columns: ['content', 'private'],
              where: 'session = ?',
              whereArgs: [id],
              orderBy: 'created_at ASC',
              limit: 1,
            )
          : previewRows;
      result.add(
        ChatLogSession(
          id: id,
          startedAt: row['started'] as int,
          endedAt: row['ended'] as int,
          count: row['n'] as int,
          privatePreview: fallback.isNotEmpty && fallback.first['private'] == 1,
          onlyPrivate: row['only_private'] == 1,
          pending: row['pending'] as int? ?? 0,
          preview: fallback.isEmpty
              ? ''
              : (fallback.first['content'] as String? ?? ''),
        ),
      );
    }
    return result;
  }

  @override
  Future<List<ChatLogEntry>> entries(String session) async {
    final db = await _getDb();
    final rows = await db.query(
      logTable,
      where: 'session = ?',
      whereArgs: [session],
      orderBy: 'created_at ASC, uid ASC',
    );
    return rows.map(ChatLogEntry.fromRow).toList(growable: false);
  }

  @override
  Future<bool> deleteSession(String session) async {
    final db = await _getDb();
    return db.transaction((txn) async {
      final days = (await txn.rawQuery(
        'SELECT DISTINCT day FROM $logTable WHERE session = ? AND private = 0 ORDER BY day',
        [session],
      )).map((row) => row['day'] as String).toList();
      final removedFromChat = await txn.rawDelete(
        'DELETE FROM $tableName WHERE log_uid IN (SELECT uid FROM $logTable WHERE session = ?)',
        [session],
      );
      await txn.delete(logTable, where: 'session = ?', whereArgs: [session]);
      if (days.isNotEmpty) {
        await txn.insert(logOpsTable, {
          'session': session,
          'days': jsonEncode(days),
          'created_at': DateTime.now().millisecondsSinceEpoch,
        });
      }
      if (removedFromChat > 0) {
        await txn.rawUpdate(
          'UPDATE conversation_state SET session = session + 1 WHERE id = 1',
        );
      }
      return removedFromChat > 0;
    });
  }

  Future<void> close() async {
    final dbFuture = _dbFuture;
    _dbFuture = null;
    if (dbFuture != null) {
      final db = await dbFuture;
      await db.close();
    }
  }
}

Future<bool> _claimTarget(
  Transaction txn,
  String session,
  String destination,
) async {
  await txn.rawInsert(
    'INSERT OR IGNORE INTO chat_log_target (session,destination) VALUES (?,?)',
    [session, destination],
  );
  return (await txn.rawQuery(
    'SELECT 1 FROM chat_log_target WHERE session=? AND destination=?',
    [session, destination],
  )).isNotEmpty;
}

class _SqliteChatLogLease implements ChatLogLease {
  _SqliteChatLogLease(this.db, this.owner);

  final Database db;
  final String owner;

  Future<T> _guarded<T>(Future<T> Function(Transaction) action) {
    return db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final changed = await txn.rawUpdate(
        'UPDATE chat_log_lease SET expires = ? WHERE owner = ? AND expires > ?',
        [now + ChatLogLease.lifetime.inMilliseconds, owner, now],
      );
      if (changed != 1) throw StateError('Lượt đồng bộ chat đã hết hạn.');
      return action(txn);
    }, exclusive: false);
  }

  @override
  Future<void> renew() => _guarded((_) async {});

  @override
  Future<bool> claimSession(String session, String destination) =>
      _guarded((txn) => _claimTarget(txn, session, destination));

  @override
  Future<bool> canWrite(String session) => _guarded((txn) async {
    final rows = await txn.rawQuery(
      'SELECT 1 FROM chat_log WHERE private = 0 AND session = ? '
      'AND NOT EXISTS (SELECT 1 FROM chat_log_ops WHERE session = ?) LIMIT 1',
      [session, session],
    );
    return rows.isNotEmpty;
  });

  @override
  Future<void> markSynced(Iterable<String> uids) => _guarded((txn) async {
    // Recheck the surviving rows and deletion queue atomically with the ACK.
    final ids = uids.toList();
    await txn.rawUpdate(
      'UPDATE chat_log SET synced = 1 '
      'WHERE private = 0 AND uid IN (${List.filled(ids.length, '?').join(',')}) '
      'AND NOT EXISTS (SELECT 1 FROM chat_log_ops WHERE session = chat_log.session)',
      ids,
    );
  });

  @override
  Future<void> completeDelete(int id) => _guarded((txn) async {
    await txn.rawDelete(
      'DELETE FROM chat_log_target WHERE session IN (SELECT session FROM chat_log_ops WHERE id=?)',
      [id],
    );
    await txn.delete('chat_log_ops', where: 'id = ?', whereArgs: [id]);
  });

  @override
  Future<void> release() async {
    await db.delete('chat_log_lease', where: 'owner = ?', whereArgs: [owner]);
  }
}

extension on Database {
  Future<void> deleteExpiredActions() async {
    await rawUpdate(
      'UPDATE action_slot SET body=NULL,expires=NULL WHERE expires<=?',
      [DateTime.now().millisecondsSinceEpoch],
    );
  }
}
