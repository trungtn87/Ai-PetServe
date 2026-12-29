import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/storage/google_drive_storage.dart';
import '../google_drive/drive_api_client.dart';
import 'local.dart';
import 'notes_key.dart';

String fingerprint(Object? data) =>
    sha256.convert(utf8.encode(canonical(data))).toString();

const accountChanged = MemoryIssue('Tài khoản hoặc thư mục đã đổi. Đã dừng.');
const invalidArchive = MemoryIssue(
  'Bản Drive không hợp lệ. Đã giữ nguyên dữ liệu.',
);
const diverged = MemoryIssue(
  'Hai bản khác nhau. Xem bản Drive trước khi chép.',
);
const noDrive = MemoryIssue('Chưa kết nối Google Drive.');
const maxArchive = 16 * 1024 * 1024;

class MemoryCopy {
  MemoryCopy(this.group, this.fileId, this.document);
  final MemoryGroup group;
  final String fileId;
  final Payload document;
  String get revision => fingerprint(document);
  Payload get latest => document['latest'];
  Payload? get previous => document['previous'];

  static Future<Payload> snapshot(
    MemoryGroup group,
    Payload data,
    String owner,
    NotesKey? key,
  ) async {
    final body = group == MemoryGroup.notes
        ? await key!.seal(canonical(data), owner)
        : data;
    final row = {
      'saved': DateTime.now().toUtc().toIso8601String(),
      'body': body,
    };
    return {...row, 'digest': fingerprint(row)};
  }

  static MemoryCopy parse(
    MemoryGroup group,
    String owner,
    String fileId,
    String text,
  ) {
    if (utf8.encode(text).length > maxArchive) throw invalidArchive;
    final doc = jsonDecode(text) as Payload;
    if (doc['version'] != 1 ||
        doc['group'] != group.name ||
        doc['owner'] != owner ||
        doc['latest'] is! Payload) {
      throw invalidArchive;
    }
    for (final row in [doc['latest'], doc['previous']].nonNulls) {
      if (row is! Payload ||
          row['saved'] is! String ||
          DateTime.tryParse(row['saved']) == null ||
          row['body'] is! Payload ||
          row['digest'] !=
              fingerprint({'saved': row['saved'], 'body': row['body']})) {
        throw invalidArchive;
      }
      if (group == MemoryGroup.notes) {
        if (row['body']['salt'] is! String || row['body']['box'] is! String) {
          throw invalidArchive;
        }
      } else {
        group.count(row['body']);
      }
    }
    return MemoryCopy(group, fileId, doc);
  }

  Future<Payload> data(Payload row, NotesKey? key) async {
    final body = row['body'] as Payload;
    if (group != MemoryGroup.notes) return body;
    if (key == null) throw NotesKey.wrong;
    return key.open(body, document['owner']);
  }
}

/// Reuse the private workspace created by GoogleDriveBackend. A missing,
/// renamed or ambiguous folder must not cause creation of a second workspace.
class ZMemoryArchive {
  ZMemoryArchive(this.api, this.storage, this.account, this.active);
  final DriveApiClient api;
  final GoogleDriveStorage storage;
  final GoogleDriveAccount account;
  final bool Function() active;
  String get owner =>
      fingerprint([account.email, account.folderId, account.memoryId]);

  Future<void> check() async {
    final current = await storage.read();
    if (!active() ||
        current.email != account.email ||
        current.folderId != account.folderId ||
        current.memoryId != account.memoryId) {
      throw accountChanged;
    }
  }

  Future<void> verify() async {
    await check();
    if (await api.accountEmail() != account.email ||
        !await api.exists(account.folderId!)) {
      throw accountChanged;
    }
    final folders = (await api.children(
      account.folderId!,
      folders: true,
    )).where((f) => f.name == 'memory');
    if (folders.length != 1 || folders.single.id != account.memoryId) {
      throw accountChanged;
    }
    await check();
  }

  Future<MemoryCopy?> read(MemoryGroup group) async {
    await check();
    final files = (await api.children(
      account.memoryId!,
      folders: false,
    )).where((f) => f.name == group.filename);
    if (files.isEmpty) return null;
    if (files.length != 1 ||
        files.single.appProperties['zMemory'] != group.name) {
      throw invalidArchive;
    }
    final id = files.single.id;
    final body = await api.downloadText(id, strict: true);
    await check();
    return MemoryCopy.parse(group, owner, id, body);
  }

  Future<void> unchanged(MemoryGroup group, MemoryCopy? expected) async {
    final current = await read(group);
    if (current?.fileId != expected?.fileId ||
        current?.revision != expected?.revision) {
      throw stale;
    }
  }

  Future<MemoryCopy> write(
    MemoryGroup group,
    Payload data,
    MemoryCopy? old,
    NotesKey? key,
  ) async {
    final latest = await MemoryCopy.snapshot(group, data, owner, key);
    final text = canonical({
      'version': 1,
      'owner': owner,
      'group': group.name,
      'latest': latest,
      if (old != null) 'previous': old.latest,
    });
    if (utf8.encode(text).length > maxArchive) {
      throw const MemoryIssue('Bản lưu vượt 16 MiB. Dữ liệu vẫn ở trên máy.');
    }
    await verify();
    await unchanged(group, old);
    await check();
    final result = old == null
        ? await api.createText(
            group.filename,
            account.memoryId!,
            text,
            appProperties: {'zMemory': group.name},
            mimeType: 'application/json',
          )
        : await api.updateText(old.fileId, text, mimeType: 'application/json');
    await verify();
    final saved = await read(group);
    if (saved == null ||
        saved.fileId != result.id ||
        canonical(saved.document) != text) {
      throw invalidArchive;
    }
    return saved;
  }
}
