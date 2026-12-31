import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'model.dart';
import 'talk.dart';

/// Kho Điều Z nhớ trên máy, kèm mốc của lần khớp gần nhất.
class MemoryBook {
  const MemoryBook({
    this.items = const [],
    this.review = const [],
    this.space = '',
    this.syncedAt = 0,
    this.driveAt = 0,
    this.linkAt = 0,
    this.phoneFile = '',
    this.deskFile = '',
    this.written = '',
    this.legacyDone = false,
    this.talk,
    this.inbox,
    this.talkSeen,
  });

  factory MemoryBook.fromJson(Map<String, dynamic> json) => MemoryBook(
    items: parseMemoryItems(json['items']),
    review: parseMemoryItems(json['review']),
    space: json['space'] as String,
    syncedAt: json['syncedAt'] as int,
    driveAt: json['driveAt'] as int,
    linkAt: json['linkAt'] as int,
    phoneFile: json['phoneFile'] as String,
    deskFile: json['deskFile'] as String,
    written: json['written'] as String,
    legacyDone: json['legacyDone'] as bool,
    talk: Talk.parse(json['talk']),
    inbox: Talk.parse(json['inbox']),
    talkSeen: switch (json['talkSeen']) {
      {'id': final String id, 'at': final int at} => (id: id, at: at),
      _ => null,
    },
  );

  final List<MemoryItem> items, review;

  /// Mã kho: `g-…` theo tài khoản Google, `l-…` khi chưa đăng nhập Google.
  final String space;

  /// Lần gần nhất đọc được bản của PC, qua Drive hoặc Tailscale.
  final int syncedAt;
  final int driveAt, linkAt;

  /// Mã và giờ sửa của hai tệp Drive đã đọc, để không tải lại khi không đổi.
  final String phoneFile, deskFile;

  /// Dấu của nội dung đã ghi lên Drive.
  final String written;

  /// Đã xem lại các dòng cũ trong trang MemoryCore.
  final bool legacyDone;

  /// Chuyện gửi sang PC, giữ tối đa 12 giờ.
  final Talk? talk;

  /// Chuyện PC gửi sang, chờ người dùng bấm.
  final Talk? inbox;

  /// Chuyện gần nhất đã nhận hoặc bỏ qua, để tệp Drive cũ không đưa nó trở lại.
  final ({String id, int at})? talkSeen;

  String get stamp => memoryStamp(items, talk);

  /// Đặt lại chuyện gửi đi và chuyện đang chờ. Bỏ trống là xóa.
  MemoryBook withTalks({Talk? talk, Talk? inbox, ({String id, int at})? seen}) =>
      MemoryBook(
        items: items,
        review: review,
        space: space,
        syncedAt: syncedAt,
        driveAt: driveAt,
        linkAt: linkAt,
        phoneFile: phoneFile,
        deskFile: deskFile,
        written: written,
        legacyDone: legacyDone,
        talk: talk,
        inbox: inbox,
        talkSeen: seen ?? talkSeen,
      );

  /// Bỏ chuyện quá 12 giờ.
  MemoryBook expireTalks(int now) => withTalks(
    talk: talk?.aliveAt(now) == true ? talk : null,
    inbox: inbox?.aliveAt(now) == true ? inbox : null,
  );

  /// Nhận chuyện từ PC nếu mới hơn chuyện đã xem.
  MemoryBook receiveTalk(Talk? next, int now) =>
      next != null &&
          next.from == MemorySide.desk &&
          next.aliveAt(now) &&
          next.at > (talkSeen?.at ?? 0) &&
          next.at >= (inbox?.at ?? 0)
      ? withTalks(talk: talk, inbox: next)
      : this;

  Map<String, Object?> toJson() => {
    'v': 1,
    'items': [for (final i in items) i.toJson()],
    'review': [for (final i in review) i.toJson()],
    'space': space,
    'syncedAt': syncedAt,
    'driveAt': driveAt,
    'linkAt': linkAt,
    'phoneFile': phoneFile,
    'deskFile': deskFile,
    'written': written,
    'legacyDone': legacyDone,
    'talk': ?talk?.toJson(),
    'inbox': ?inbox?.toJson(),
    if (talkSeen case final seen?) 'talkSeen': {'id': seen.id, 'at': seen.at},
  };

  MemoryBook copyWith({
    List<MemoryItem>? items,
    List<MemoryItem>? review,
    String? space,
    int? syncedAt,
    int? driveAt,
    int? linkAt,
    String? phoneFile,
    String? deskFile,
    String? written,
    bool? legacyDone,
  }) => MemoryBook(
    items: items ?? this.items,
    review: review ?? this.review,
    space: space ?? this.space,
    syncedAt: syncedAt ?? this.syncedAt,
    driveAt: driveAt ?? this.driveAt,
    linkAt: linkAt ?? this.linkAt,
    phoneFile: phoneFile ?? this.phoneFile,
    deskFile: deskFile ?? this.deskFile,
    written: written ?? this.written,
    legacyDone: legacyDone ?? this.legacyDone,
    talk: talk,
    inbox: inbox,
    talkSeen: talkSeen,
  );

  /// Ghép bản của PC (hoặc bản cũ của chính máy này) vào kho.
  MemoryBook absorb(
    List<MemoryItem> theirs, {
    required int now,
    required int mySync,
    required int theirSync,
  }) {
    final merged = mergeMemories(
      mine: items,
      theirs: theirs,
      now: now,
      mySync: mySync,
      theirSync: theirSync,
    );
    final known = {for (final i in review) i.id};
    return copyWith(
      items: merged.items,
      review: [
        ...review,
        for (final i in merged.review)
          if (!known.contains(i.id)) i,
      ],
    );
  }
}

/// Dấu của phần được ghi lên Drive.
String memoryStamp(List<MemoryItem> items, [Talk? talk]) => sha256
    .convert(utf8.encode('${jsonEncode(items)}${talk == null ? '' : jsonEncode(talk)}'))
    .toString();

/// Tệp SQLite riêng, dùng chung cho app, Z nổi và việc nền. Không đụng bảng nào
/// đang có, nên cài lại bản cũ vẫn chạy như trước.
class SharedMemoryStore {
  SharedMemoryStore({this.path});
  final String? path;
  static const leaseTime = Duration(minutes: 2);
  Future<Database>? _database;

  Future<Database> _open() async => openDatabase(
    path ?? p.join(await getDatabasesPath(), 'z_shared_memory.db'),
    singleInstance: false,
    version: 1,
    onConfigure: (db) async {
      await db.rawQuery('PRAGMA busy_timeout=5000');
      await db.rawQuery('PRAGMA secure_delete=ON');
    },
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE IF NOT EXISTS book (id INTEGER PRIMARY KEY CHECK (id = 1), body TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE IF NOT EXISTS lease (id INTEGER PRIMARY KEY CHECK (id = 1), owner TEXT NOT NULL, expires INTEGER NOT NULL)',
      );
    },
  );

  Future<Database> get _db async {
    final opening = _database ??= _open();
    try {
      return await opening;
    } catch (_) {
      if (identical(_database, opening)) _database = null;
      rethrow;
    }
  }

  static MemoryBook _parse(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return const MemoryBook();
    try {
      final json = jsonDecode(rows.single['body'] as String);
      return MemoryBook.fromJson(json as Map<String, dynamic>);
    } catch (_) {
      // Không ghi bản trống đè lên kho hỏng.
      throw const SharedMemoryIssue(
        'Kho Điều Z nhớ trên máy không đọc được. Z đã ngừng ghép để giữ dữ liệu.',
      );
    }
  }

  Future<MemoryBook> read() async => _parse(await (await _db).query('book'));

  /// Đọc, sửa rồi ghi trong một giao dịch, để Z nổi và app không đè nhau.
  Future<MemoryBook> update(MemoryBook Function(MemoryBook) run) async {
    return (await _db).transaction((txn) async {
      final old = _parse(await txn.query('book'));
      final next = run(old);
      final body = jsonEncode(next);
      if (body != jsonEncode(old)) {
        await txn.insert('book', {
          'id': 1,
          'body': body,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      return next;
    }, exclusive: true);
  }

  /// Quyền đồng bộ. Trả về null khi app hoặc Z nổi đang làm.
  Future<String?> lease() async {
    final owner = '${Random.secure().nextInt(1 << 32)}-${identityHashCode(this)}';
    return (await _db).transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final rows = await txn.query('lease');
      if (rows.isNotEmpty && (rows.single['expires'] as int) > now) return null;
      await txn.insert('lease', {
        'id': 1,
        'owner': owner,
        'expires': now + leaseTime.inMilliseconds,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return owner;
    }, exclusive: true);
  }

  /// Gia hạn trước mỗi bước ghi ra ngoài. False nghĩa là máy khác đã nhận việc.
  Future<bool> renew(String owner) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return await (await _db).rawUpdate(
          'UPDATE lease SET expires = ? WHERE owner = ? AND expires > ?',
          [now + leaseTime.inMilliseconds, owner, now],
        ) ==
        1;
  }

  Future<void> release(String owner) async {
    await (await _db).delete('lease', where: 'owner = ?', whereArgs: [owner]);
  }

  Future<void> close() async {
    final opening = _database;
    _database = null;
    try {
      await (await opening)?.close();
    } catch (_) {
      // Chưa mở được thì không có gì để đóng.
    }
  }
}
