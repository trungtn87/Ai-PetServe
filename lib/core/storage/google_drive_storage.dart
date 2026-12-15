import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tài khoản Google và mã các thư mục PetServe Z mà app đã tạo (G1).
///
/// Chỉ lưu email và mã thư mục. Mã truy cập Google chỉ nằm trong bộ nhớ và do
/// Google Play Services cấp lại, không ghi vào máy.
class GoogleDriveAccount {
  const GoogleDriveAccount({
    this.email,
    this.folderId,
    this.rulesId,
    this.chatsId,
    this.memoryId,
    this.summariesId,
    this.sheetId,
    this.migratedAt,
  });

  factory GoogleDriveAccount.fromJson(Map data) => GoogleDriveAccount(
    email: data['email'] as String?,
    folderId: data['folder'] as String?,
    rulesId: data['rules'] as String?,
    chatsId: data['chats'] as String?,
    memoryId: data['memory'] as String?,
    summariesId: data['summaries'] as String?,
    sheetId: data['sheet'] as String?,
    migratedAt: (data['migratedAt'] as num?)?.toInt(),
  );

  final String? email;
  final String? folderId;
  final String? rulesId;
  final String? chatsId;
  final String? memoryId;
  final String? summariesId;

  /// Google Sheet "PetServe Z dữ liệu" (G2).
  final String? sheetId;

  /// Lần chuyển dữ liệu từ Apps Script gần nhất (mili giây).
  final int? migratedAt;

  bool get signedIn => email != null && email!.isNotEmpty;
  bool get hasWorkspace =>
      folderId != null && rulesId != null && chatsId != null;

  /// Phạm vi bộ đệm cấu hình khi Google là nguồn chính.
  String? get cacheScope => folderId == null ? null : 'g:$folderId';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'email': email,
    'folder': folderId,
    'rules': rulesId,
    'chats': chatsId,
    'memory': memoryId,
    'summaries': summariesId,
    'sheet': sheetId,
    'migratedAt': migratedAt,
  }..removeWhere((_, value) => value == null);

  GoogleDriveAccount copyWith({
    String? email,
    String? folderId,
    String? rulesId,
    String? chatsId,
    String? memoryId,
    String? summariesId,
    String? sheetId,
    int? migratedAt,
  }) => GoogleDriveAccount(
    email: email ?? this.email,
    folderId: folderId ?? this.folderId,
    rulesId: rulesId ?? this.rulesId,
    chatsId: chatsId ?? this.chatsId,
    memoryId: memoryId ?? this.memoryId,
    summariesId: summariesId ?? this.summariesId,
    sheetId: sheetId ?? this.sheetId,
    migratedAt: migratedAt ?? this.migratedAt,
  );
}

abstract interface class GoogleDriveStorage {
  Future<GoogleDriveAccount> read();
  Future<void> save(GoogleDriveAccount account);
  Future<void> clear();
}

/// [GoogleDriveStorage] dùng `flutter_secure_storage`, đọc được ở cả app chính
/// và bong bóng chat.
class FlutterGoogleDriveStorage implements GoogleDriveStorage {
  const FlutterGoogleDriveStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'google_drive_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<GoogleDriveAccount> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return const GoogleDriveAccount();
    try {
      final data = jsonDecode(raw);
      return data is Map
          ? GoogleDriveAccount.fromJson(data)
          : const GoogleDriveAccount();
    } catch (_) {
      return const GoogleDriveAccount();
    }
  }

  @override
  Future<void> save(GoogleDriveAccount account) =>
      _storage.write(key: _key, value: jsonEncode(account.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Bản lưu trong bộ nhớ, dùng cho bài thử.
class MemoryGoogleDriveStorage implements GoogleDriveStorage {
  MemoryGoogleDriveStorage([this.account = const GoogleDriveAccount()]);

  GoogleDriveAccount account;

  @override
  Future<GoogleDriveAccount> read() async => account;

  @override
  Future<void> save(GoogleDriveAccount value) async => account = value;

  @override
  Future<void> clear() async => account = const GoogleDriveAccount();
}
