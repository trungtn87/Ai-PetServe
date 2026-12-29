import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/z_def.dart';

import '../../core/storage/google_drive_storage.dart';
import '../google_drive/drive_api_client.dart';
import '../google_drive/google_auth.dart';

/// Chỉ dùng quyền drive.file và tài khoản PetServe Z đã kết nối.
class ZDefArchive {
  ZDefArchive(this.storage, this.api, this.prefs, this.email, this.parent);
  final GoogleDriveStorage storage;
  final DriveApiClient api;
  final SharedPreferences prefs;
  final String email, parent;
  String? root, history;
  static const _owner = 'z_def.drive.owner';
  static const _root = 'z_def.drive.root';
  static const _history = 'z_def.drive.history';
  static const _tag = {'petserveZDef': '1'};
  static const _timeout = Duration(seconds: 120);

  static Future<ZDefArchive> connect({
    GoogleDriveStorage storage = const FlutterGoogleDriveStorage(),
    DriveApiClient? client,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final account = await storage.read();
    final email = account.email, parent = account.folderId;
    if (email == null || email.isEmpty || parent == null || parent.isEmpty) {
      if (prefs.containsKey(_owner)) throw const DriveChanged();
      throw StateError('Chưa kết nối Drive');
    }
    final api =
        client ??
        DriveApiClient(
          tokens: GoogleSignInTokenSource(),
          email: () async => email,
        );
    final drive = ZDefArchive(storage, api, prefs, email, parent);
    try {
      // Ghim cả thư mục gốc ngay cả khi lần đầu đang ngoại tuyến.
      await drive._bind(_owner, drive.owner);
      await drive.check();
      return drive;
    } catch (_) {
      api.dispose();
      rethrow;
    }
  }

  String get owner =>
      sha256.convert(utf8.encode(jsonEncode([email, parent]))).toString();

  Future<String?> _find(String name, String folder) async {
    final matches = (await api.children(
      folder,
      folders: true,
    )).where((f) => f.name == name);
    if (matches.length > 1) throw const DriveChanged();
    return matches.firstOrNull?.id;
  }

  bool Function()? cancelled;
  Future<void> check() async {
    final bound = prefs.getString(_owner);
    if ((bound != null && bound != owner) ||
        await api.accountEmail() != email ||
        !await api.exists(parent)) {
      throw const DriveChanged();
    }
    if (root != null && await _find('Z def', parent) != root) {
      throw const DriveChanged();
    }
    if (history != null && await _find('backups', root!) != history) {
      throw const DriveChanged();
    }
    final account = await storage.read();
    if (cancelled?.call() == true) throw StateError('Đã đặt lại tiến trình');
    if (account.email != email || account.folderId != parent) {
      throw const DriveChanged();
    }
  }

  Future<void> _bind(String key, String value) async {
    final old = prefs.getString(key);
    if (old != null && old != value) throw const DriveChanged();
    if (old == null && !await prefs.setString(key, value)) {
      throw StateError('Không lưu được liên kết');
    }
  }

  Future<bool> open({required bool write}) async {
    root = await _find('Z def', parent);
    if (prefs.containsKey(_root) && prefs.getString(_root) != root) {
      throw const DriveChanged();
    }
    if (root == null && !write) return false;
    await check();
    root ??= (await api.createFolder('Z def', parent)).id;
    await _bind(_root, root!);
    history = await _find('backups', root!);
    if (prefs.containsKey(_history) && prefs.getString(_history) != history) {
      throw const DriveChanged();
    }
    if (history == null && write) {
      await check();
      history = (await api.createFolder('backups', root!)).id;
    }
    if (history != null) await _bind(_history, history!);
    await check();
    return true;
  }

  Future<Map<String, DriveFile>> _files(String folder) async {
    final files = <String, DriveFile>{};
    for (final f in await api.children(folder, folders: false)) {
      if (f.appProperties['petserveZDef'] != '1') {
        if (folder == root && f.name == 'current.json') {
          throw const DriveChanged();
        }
        continue;
      }
      if (files.containsKey(f.name)) throw const DriveChanged();
      files[f.name] = f;
    }
    return files;
  }

  // A missing current.json can mean a lost file or an interrupted first
  // upload. Only resume when all surviving history matches this exact save.
  Future<bool> canResumeInitial(String raw) async {
    if (history == null) return true;
    final progress = jsonEncode(jsonDecode(raw));
    for (final file in (await _files(history!)).values) {
      final data = jsonDecode(
        await api.downloadText(file.id, timeout: _timeout, strict: true),
      ) as Map;
      if (data['version'] != 1 || jsonEncode(data['progress']) != progress) {
        return false;
      }
    }
    await check();
    return true;
  }

  Future<DriveCopy?> current() async {
    final file = (await _files(root!))['current.json'];
    if (file == null) return null;
    final data = jsonDecode(
      await api.downloadText(file.id, timeout: _timeout, strict: true),
    ) as Map;
    await check();
    if (data['version'] != 1 || data['progress'] is! Map) {
      throw const FormatException();
    }
    return DriveCopy(
      jsonEncode(data['progress']),
      DateTime.parse(data['savedAt'] as String),
    );
  }

  String _encode(String raw, DateTime now) => jsonEncode({
    'version': 1,
    'savedAt': now.toUtc().toIso8601String(),
    'progress': jsonDecode(raw),
  });

  Future<void> _put(
    String folder,
    Map<String, DriveFile> files,
    String name,
    String content,
  ) async {
    final old = files[name];
    await check();
    final file = old == null
        ? await api.createText(
            name,
            folder,
            content,
            mimeType: 'application/json',
            appProperties: _tag,
            timeout: _timeout,
          )
        : await api.updateText(
            old.id,
            content,
            mimeType: 'application/json',
            timeout: _timeout,
          );
    files[name] = file;
    if (await api.downloadText(file.id, timeout: _timeout, strict: true) !=
        content) {
      throw const FormatException('Bản sao không khớp');
    }
  }

  Future<void> safety(String raw, DateTime now) async {
    // Giữ nguyên cả chuỗi JSON hỏng trước khi khôi phục.
    final String text;
    try {
      text = _encode(raw, now);
    } on FormatException {
      await _put(history!, await _files(history!), 'before-restore.json', raw);
      return;
    }
    await _put(history!, await _files(history!), 'before-restore.json', text);
  }

  static String day(DateTime now) => now
      .toUtc()
      .add(const Duration(hours: 7))
      .toIso8601String()
      .substring(0, 10);

  Future<void> publish(String raw, DateTime now, {String? protectDay}) async {
    final files = await _files(history!);
    final date = day(now);
    final content = _encode(raw, now);
    if (date != protectDay || !files.containsKey('$date.json')) {
      await _put(history!, files, '$date.json', content);
    }
    await _put(history!, files, '${date.substring(0, 7)}.json', content);
    await _put(root!, await _files(root!), 'current.json', content);
    for (final (pattern, limit) in [
      (RegExp(r'^\d{4}-\d{2}-\d{2}\.json$'), 7),
      (RegExp(r'^\d{4}-\d{2}\.json$'), 12),
    ]) {
      final names = files.keys.where(pattern.hasMatch).toList()
        ..sort((a, b) => b.compareTo(a));
      for (final name in names.skip(limit)) {
        await check();
        await api.trash(files[name]!.id);
      }
    }
    await check();
  }
}
