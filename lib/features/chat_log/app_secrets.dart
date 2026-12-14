import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/storage/drive_hub_storage.dart';
import '../../core/storage/secure_key_storage.dart';
import '../ai_brain/claude_fallback_store.dart';
import '../remote_desktop/remote_desktop_store.dart';

/// Các chuỗi bí mật app đang giữ, để che nếu chúng lọt vào nhật ký chat:
/// khóa Gemini, khóa Claude, token Hub, mã trạm và ID UltraViewer gần nhất.
Future<List<String>> loadAppSecrets() async {
  final values = <String?>[];
  Future<void> add(Future<String?> Function() read) async {
    try {
      values.add(await read());
    } catch (_) {}
  }

  await add(const FlutterSecureKeyStorage().readApiKey);
  await add(const FlutterClaudeKeyStorage().readClaudeKey);
  await add(
    () async => (await const FlutterDriveHubStorage().readConfig()).secretToken,
  );
  try {
    // Đọc thẳng, không tạo trạng thái mới nếu chưa từng ghép đôi máy tính.
    final raw = await const FlutterSecureStorage().read(key: 'remote_desktop_v1');
    final state = raw == null ? null : RemoteDesktopState.fromJson(jsonDecode(raw));
    values
      ..add(state?.lastRemoteId)
      ..add(state?.stationToken);
  } catch (_) {}
  return [
    for (final value in values)
      if (value != null && value.trim().length >= 4) value.trim(),
  ];
}
