import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../chat_log/vietnamese_fold.dart';

enum NoteKind {
  note('Ghi chú'),
  link('Đường dẫn'),
  place('Vị trí đồ vật'),
  asset('Tài sản'),
  warranty('Bảo hành'),
  maintenance('Bảo dưỡng');

  const NoteKind(this.label);
  final String label;
}

enum NoteSource {
  typed('Nhập tay'),
  chat('Bản nháp riêng'),
  share('Chia sẻ'),
  image('Chữ từ ảnh');

  const NoteSource(this.label);
  final String label;
}

String _key(String s) =>
    foldVietnamese(s).trim().replaceAll(RegExp(r'\s+'), ' ');

class NoteFields {
  const NoteFields({
    required this.title,
    required this.body,
    this.kind = NoteKind.note,
    this.tags = '',
    this.day,
    this.expiry,
    this.odometer,
  });
  final String title, body, tags;
  final NoteKind kind;
  final String? day, expiry; // Local calendar dates, yyyy-MM-dd.
  final int? odometer;

  Map<String, Object?> get row => {
    'title': title,
    'body': body,
    'tags': tags,
    'kind': kind.name,
    'title_key': _key(title),
    'body_key': _key(body),
    'tags_key': _key(tags),
    'day': day,
    'expiry': expiry,
    'odometer': odometer,
  };
}

class PersonalNote {
  PersonalNote._(Map<String, Object?> r)
    : id = r['id'] as String,
      revision = r['revision'] as int,
      created = DateTime.fromMillisecondsSinceEpoch(r['created'] as int),
      modified = DateTime.fromMillisecondsSinceEpoch(r['modified'] as int),
      source = NoteSource.values.byName(r['source'] as String),
      fields = NoteFields(
        title: r['title'] as String,
        body: r['body'] as String,
        kind: NoteKind.values.byName(r['kind'] as String),
        tags: r['tags'] as String,
        day: r['day'] as String?,
        expiry: r['expiry'] as String?,
        odometer: r['odometer'] as int?,
      );
  final String id;
  final int revision;
  final DateTime created, modified;
  final NoteSource source;
  final NoteFields fields;
}

class NoteChanged implements Exception {
  const NoteChanged();
}

class DuplicateNote implements Exception {
  DuplicateNote(this.matches);
  final List<PersonalNote> matches;
}

/// A separate file and connection per reader. No chat history or upload queue.
class NoteStore {
  NoteStore({this.path, this.now = DateTime.now});
  final String? path;
  final DateTime Function() now;
  Future<Database>? _database;

  Future<Database> _open() async {
    return openDatabase(
      path ?? p.join(await getDatabasesPath(), 'z_private_notes.db'),
      singleInstance: false,
      version: 1,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA busy_timeout=5000');
        await db.rawQuery('PRAGMA secure_delete=ON');
      },
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE IF NOT EXISTS notes (
            id TEXT PRIMARY KEY NOT NULL, revision INTEGER NOT NULL,
            created INTEGER NOT NULL, modified INTEGER NOT NULL,
            title TEXT NOT NULL, body TEXT NOT NULL, tags TEXT NOT NULL,
            title_key TEXT NOT NULL, body_key TEXT NOT NULL, tags_key TEXT NOT NULL,
            kind TEXT NOT NULL, source TEXT NOT NULL,
            day TEXT, expiry TEXT, odometer INTEGER
          )''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS notes_recent ON notes(modified DESC)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS notes_kind ON notes(kind,modified DESC)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS notes_duplicate ON notes(substr(body_key,1,64))',
        );
      },
    );
  }

  Future<Database> get _db async {
    final opening = _database ??= _open();
    try {
      return await opening;
    } catch (_) {
      // Allow retry even when the platform fails before the first await.
      if (identical(_database, opening)) _database = null;
      rethrow;
    }
  }

  Future<void> close() async {
    final opening = _database;
    _database = null;
    if (opening == null) return;
    final Database db;
    try {
      db = await opening;
    } catch (_) {
      // The caller reports failed opens. No connection to release.
      return;
    }
    await db.close();
  }

  // The encrypted archive omits redundant search keys. Rebuild them on import.
  Future<List<Map<String, Object?>>> archiveRows() async => (await _db).query(
    'notes',
    columns: const [
      'id',
      'revision',
      'created',
      'modified',
      'title',
      'body',
      'tags',
      'kind',
      'source',
      'day',
      'expiry',
      'odometer',
    ],
    orderBy: 'id',
  );

  Future<void> restoreEmpty(List<dynamic> rows) async {
    await (await _db).transaction((txn) async {
      if ((await txn.query('notes', limit: 1)).isNotEmpty) {
        throw const NoteChanged();
      }
      for (final row in rows) {
        final note = PersonalNote._(Map<String, Object?>.from(row as Map));
        final fields = note.fields;
        if (note.id.isEmpty ||
            note.revision < 1 ||
            fields.title.trim().isEmpty ||
            fields.title.length > 200 ||
            fields.body.trim().isEmpty ||
            fields.body.length > 50000 ||
            fields.tags.length > 300 ||
            (fields.odometer ?? 0) < 0 ||
            [
              fields.day,
              fields.expiry,
            ].nonNulls.any((d) => DateTime.tryParse(d) == null)) {
          throw const FormatException();
        }
        await txn.insert('notes', {
          ...fields.row,
          'id': note.id,
          'source': note.source.name,
          'created': note.created.millisecondsSinceEpoch,
          'modified': note.modified.millisecondsSinceEpoch,
          'revision': note.revision,
        });
      }
    });
  }

  Future<int> dataVersion() async =>
      Sqflite.firstIntValue(await (await _db).rawQuery('PRAGMA data_version'))!;

  Future<PersonalNote?> get(String id) async {
    final rows = await (await _db).query(
      'notes',
      where: 'id=?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : PersonalNote._(rows.single);
  }

  Future<List<PersonalNote>> search(String query, {NoteKind? kind}) async {
    final words = _key(query).split(' ').where((s) => s.isNotEmpty).toSet();
    if (words.length > 60) {
      throw const FormatException('Hãy rút ngắn từ tìm.');
    }
    final args = <Object?>[];
    // Bind terms as data. In particular, %, _ and quotes are literal characters.
    final scores = <String>[];
    final filters = <String>[];
    for (final word in words) {
      scores.add('''CASE WHEN instr(title_key,?)>0 THEN 10000
        WHEN instr(tags_key,?)>0 THEN 100 ELSE 1 END''');
      args.addAll([word, word]);
      filters.add(
        '(instr(title_key,?)>0 OR instr(tags_key,?)>0 OR instr(body_key,?)>0)',
      );
    }
    for (final word in words) {
      args.addAll([word, word, word]);
    }
    if (kind != null) {
      filters.add('kind=?');
      args.add(kind.name);
    }
    final score = scores.isEmpty ? '0' : scores.join('+');
    final where = filters.isEmpty ? '' : 'WHERE ${filters.join(" AND ")}';
    final rows = await (await _db).rawQuery('''
      SELECT id,revision,created,modified,title,body,tags,kind,source,day,expiry,odometer,
        ($score) AS score FROM notes $where ORDER BY score DESC, modified DESC, id
    ''', args);
    return rows.map(PersonalNote._).toList();
  }

  /// Keep this ID across retries of one create gesture, including from a share.
  static String newId() => const Uuid().v4();

  Future<PersonalNote> save(
    NoteFields fields, {
    required String id,
    required NoteSource source,
    int? expectedRevision,
    bool allowDuplicate = false,
  }) async {
    final row = fields.row;
    final key = row['body_key'] as String;
    if (key.isEmpty ||
        fields.title.trim().isEmpty ||
        fields.title.length > 200 ||
        fields.body.length > 50000 ||
        fields.tags.length > 300 ||
        (fields.odometer ?? 0) < 0) {
      throw const FormatException('Kiểm tra lại nội dung ghi chú.');
    }
    return (await _db).transaction((txn) async {
      final prior = (await txn.query(
        'notes',
        where: 'id=?',
        whereArgs: [id],
      )).firstOrNull;
      if (expectedRevision == null && prior != null) {
        if (prior['revision'] == 1 &&
            prior['source'] == source.name &&
            row.entries.every((e) => prior[e.key] == e.value)) {
          return PersonalNote._(prior);
        }
        throw const NoteChanged();
      }
      if (expectedRevision != null && prior?['revision'] != expectedRevision) {
        throw const NoteChanged();
      }
      if (!allowDuplicate && prior?['body_key'] != key) {
        final matches = await txn.query(
          'notes',
          where:
              'substr(body_key,1,64)=substr(?,1,64) AND body_key=? AND id<>?',
          whereArgs: [key, key, id],
          orderBy: 'modified DESC,id',
        );
        if (matches.isNotEmpty) {
          throw DuplicateNote(matches.map(PersonalNote._).toList());
        }
      }
      final time = now().millisecondsSinceEpoch;
      row.addAll({'revision': (expectedRevision ?? 0) + 1, 'modified': time});
      if (expectedRevision == null) {
        await txn.insert('notes', {
          ...row,
          'id': id,
          'source': source.name,
          'created': time,
        });
      } else {
        final count = await txn.update(
          'notes',
          row,
          where: 'id=? AND revision=?',
          whereArgs: [id, expectedRevision],
        );
        if (count != 1) throw const NoteChanged();
      }
      return PersonalNote._(
        (await txn.query('notes', where: 'id=?', whereArgs: [id])).single,
      );
    });
  }

  Future<void> delete(PersonalNote note) async {
    final count = await (await _db).delete(
      'notes',
      where: 'id=? AND revision=?',
      whereArgs: [note.id, note.revision],
    );
    if (count != 1) throw const NoteChanged();
  }
}
