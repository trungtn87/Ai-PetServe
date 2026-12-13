import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Separate database so chat and overlay migrations remain independent.
class AlarmStorage {
  AlarmStorage({this.path});
  final String? path;
  Future<Database>? _db;
  Future<Database> get database => _db ??= _open();
  Future<Database> _open() async => openDatabase(
    path ?? p.join(await getDatabasesPath(), 'z_alarm.db'),
    version: 2,
    onUpgrade: (db, old, next) async {
      if (old < 2) await _createScopedCache(db);
    },
    onConfigure: (db) async {
      await db.rawQuery('PRAGMA journal_mode=WAL');
      await db.rawQuery('PRAGMA busy_timeout=3000');
    },
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE vocab_progress (vocab_id TEXT PRIMARY KEY, used_count INTEGER NOT NULL DEFAULT 0, last_seen_at INTEGER, last_sentence TEXT, last_corrected TEXT)',
      );
      await db.execute(
        'CREATE TABLE alarm_sessions (session_id TEXT PRIMARY KEY, active_vocab_id TEXT NOT NULL, completed INTEGER NOT NULL DEFAULT 0, sentence TEXT, corrected TEXT)',
      );
      await _createScopedCache(db);
      await db.execute(
        'CREATE TABLE briefing_cache (id INTEGER PRIMARY KEY, payload TEXT NOT NULL, updated_at INTEGER NOT NULL)',
      );
    },
  );
  static Future<void> _createScopedCache(Database db) => db.execute(
    'CREATE TABLE hub_briefing (scope TEXT PRIMARY KEY, payload TEXT NOT NULL, updated_at INTEGER NOT NULL)',
  );
  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await (await db).close();
  }
}
