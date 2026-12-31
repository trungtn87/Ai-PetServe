import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/storage/google_drive_storage.dart';
import '../google_drive/drive_api_client.dart';
import 'model.dart';
import 'store.dart';
import 'talk.dart';

const phoneMemoryFile = 'chung-dien-thoai.v1.json';
const deskMemoryFile = 'chung-may-tinh.v1.json';

/// Mã kho của một tài khoản Google. Không chứa email.
String accountSpace(String email) =>
    'g-${sha256.convert(utf8.encode('petserve-z-memory:${email.toLowerCase()}')).toString().substring(0, 24)}';

class MemorySnapshot {
  const MemorySnapshot({
    required this.space,
    required this.by,
    required this.savedAt,
    required this.syncedAt,
    required this.items,
    this.talk,
  });

  factory MemorySnapshot.parse(String raw, MemorySide side) {
    SharedMemoryIssue bad(String why) => SharedMemoryIssue(
      'Tệp bộ nhớ của ${side.label} trên Drive $why. Z giữ bản trên máy và ngừng ghép phần này.',
    );
    if (utf8.encode(raw).length > maxMemoryFileBytes) throw bad('quá lớn');
    final Object? json;
    try {
      json = jsonDecode(raw);
    } catch (_) {
      throw bad('bị hỏng');
    }
    if (json is! Map) throw bad('bị hỏng');
    if (json['v'] != 1) throw bad('do bản Z mới hơn ghi, hãy cập nhật app');
    final space = json['space'], saved = json['savedAt'];
    final synced = json['syncedAt'];
    if (json['by'] != side.name ||
        space is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{8,40}$').hasMatch(space) ||
        saved is! int ||
        synced is! int ||
        saved < 0 ||
        synced < 0) {
      throw bad('sai dạng');
    }
    try {
      return MemorySnapshot(
        space: space,
        by: side,
        savedAt: saved,
        syncedAt: synced,
        items: parseMemoryItems(json['items']),
        talk: Talk.parse(json['talk']),
      );
    } on SharedMemoryIssue {
      throw bad('có mục sai dạng');
    }
  }

  final String space;
  final MemorySide by;
  final int savedAt, syncedAt;
  final List<MemoryItem> items;

  /// Chuyện máy ghi tệp muốn nói tiếp ở máy kia. Bản cũ bỏ qua phần này.
  final Talk? talk;

  String encode() {
    final text = jsonEncode({
      'v': 1,
      'space': space,
      'by': by.name,
      'savedAt': savedAt,
      'syncedAt': syncedAt,
      'items': items,
      'talk': ?talk,
    });
    if (utf8.encode(text).length >= maxMemoryFileBytes) {
      throw const SharedMemoryIssue(
        'Bộ nhớ đã quá lớn để ghép qua Drive. Quên bớt điều cũ.',
      );
    }
    return '$text\n';
  }
}

/// Tài khoản Google đã đổi: giữ kho trên máy, không trộn hai bên.
class OtherMemorySpace extends SharedMemoryIssue {
  const OtherMemorySpace(super.message);
}

/// Ghép qua thư mục `PetServe Z/memory`. Mỗi tệp chỉ một máy ghi. App tạo cả hai
/// tệp, vì quyền drive.file chỉ cho app thấy tệp do chính nó tạo.
class MemoryDrive {
  MemoryDrive(this.api, this.storage);
  final DriveApiClient api;
  final GoogleDriveStorage storage;

  static String _mark(DriveFile f) =>
      '${f.id}@${f.modifiedTime?.millisecondsSinceEpoch ?? 0}';

  static DriveFile? _named(List<DriveFile> files, String name) =>
      files.where((f) => f.name == name).firstOrNull;

  Future<String?> space() async {
    final account = await storage.read();
    return account.signedIn ? accountSpace(account.email!) : null;
  }

  /// Trả về false khi chưa nối Google Drive. [allowed] kiểm tra quyền đồng bộ
  /// ngay trước mỗi lần ghi.
  Future<bool> sync(
    SharedMemoryStore store,
    int Function() now,
    Future<bool> Function() allowed,
  ) async {
    final account = await storage.read();
    final folder = account.memoryId;
    if (!account.signedIn || folder == null || folder.isEmpty) return false;
    final space = accountSpace(account.email!);
    if (!canJoinMemory((await store.read()).space, space)) {
      throw const OtherMemorySpace(
        'Tài khoản Google đã đổi. Z giữ điều đã nhớ trên máy và chưa ghép với tài khoản này.',
      );
    }
    await api.forChatAccount(account.email!, () async {
      final files = await api.children(folder, folders: false);
      var phone = _named(files, phoneMemoryFile);
      final desk = _named(files, deskMemoryFile);
      final before = await store.read();
      // Tệp của điện thoại có người khác sửa (cài lại app, máy Android khác).
      MemorySnapshot? own;
      if (phone != null && _mark(phone) != before.phoneFile) {
        own = MemorySnapshot.parse(
          await api.downloadText(phone.id, strict: true),
          MemorySide.phone,
        );
      }
      MemorySnapshot? theirs;
      SharedMemoryIssue? broken;
      if (desk != null && _mark(desk) != before.deskFile) {
        try {
          theirs = MemorySnapshot.parse(
            await api.downloadText(desk.id, strict: true),
            MemorySide.desk,
          );
        } on SharedMemoryIssue catch (e) {
          broken = e;
        } on FormatException {
          broken = const SharedMemoryIssue(
            'Tệp bộ nhớ của PC trên Drive bị hỏng. Z giữ bản trên máy và ngừng ghép phần này.',
          );
        }
      }
      for (final s in [own, theirs].nonNulls) {
        if (s.space != space) {
          throw const OtherMemorySpace(
            'Tệp bộ nhớ trên Drive thuộc tài khoản khác. Z giữ bản trên máy và chưa ghép.',
          );
        }
      }
      final at = now();
      var book = await store.update((b) {
        var next = b
            .copyWith(space: space, items: tidyMemories(b.items, at))
            .expireTalks(at);
        if (own != null) {
          next = next
              .absorb(own.items, now: at, mySync: 0, theirSync: 0)
              .copyWith(
                phoneFile: _mark(phone!),
                written: memoryStamp(own.items, own.talk),
              );
        }
        if (theirs != null) {
          next = next
              .absorb(
                theirs.items,
                now: at,
                mySync: next.syncedAt,
                theirSync: theirs.syncedAt,
              )
              .copyWith(deskFile: _mark(desk!), syncedAt: at)
              .receiveTalk(theirs.talk, at);
        }
        return next;
      });
      String encode(MemorySide side, List<MemoryItem> items, [Talk? talk]) =>
          MemorySnapshot(
        space: space,
        by: side,
        savedAt: at,
        syncedAt: book.syncedAt,
        items: items,
        talk: talk,
      ).encode();
      if (phone == null || book.written != book.stamp) {
        final stamp = book.stamp;
        final text = encode(MemorySide.phone, book.items, book.talk);
        if (!await allowed()) return;
        phone = phone == null
            ? await api.createText(
                phoneMemoryFile,
                folder,
                text,
                mimeType: 'application/json',
              )
            : await api.updateText(
                phone.id,
                text,
                mimeType: 'application/json',
              );
        final mark = _mark(phone);
        book = await store.update(
          (b) => b.copyWith(phoneFile: mark, written: stamp),
        );
      }
      if (desk == null) {
        // Chỉ tạo khung trống khi PC chưa có tệp. Từ đó chỉ PC ghi tệp này.
        final text = encode(MemorySide.desk, const []);
        if (!await allowed()) return;
        await api.createText(
          deskMemoryFile,
          folder,
          text,
          mimeType: 'application/json',
        );
      }
      if (broken != null) throw broken;
      // Tệp PC không đổi cũng là đã đọc bản mới nhất, nên máy này không tính là vắng.
      await store.update(
        (b) => b.copyWith(driveAt: at, syncedAt: desk == null ? null : at),
      );
    });
    return true;
  }
}

/// Kho chưa gắn tài khoản (`l-…`) ghép được với mọi kho. Hai tài khoản Google
/// khác nhau thì không.
bool canJoinMemory(String mine, String other) =>
    mine.isEmpty ||
    other.isEmpty ||
    mine == other ||
    mine.startsWith('l-') ||
    other.startsWith('l-');
