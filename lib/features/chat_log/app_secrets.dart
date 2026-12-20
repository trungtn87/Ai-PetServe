import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _storage = FlutterSecureStorage();
const _plainKeys = [
  'gemini_api_key',
  'claude_api_key',
  'drive_hub_webhook_url',
  'drive_hub_secret_token',
  'database_key',
];
const _drive = 'drive_connection_v2';
const _remote = 'remote_desktop_v1';

/// Đọc một lượt, không tạo khóa hay ghép cặp nếu máy chưa có cấu hình.
/// Không bỏ qua lỗi đọc kho rồi ghi nhật ký với danh sách rỗng.
Future<List<String>> loadAppSecrets() async {
  final stored = await _storage.readAll();
  final values = <String>{};
  void add(Object? value) {
    if (value is String && value.trim().length >= 4) values.add(value.trim());
  }

  for (final key in _plainKeys) {
    add(stored[key]);
  }
  final drive = stored[_drive];
  if (drive != null) {
    final config = jsonDecode(drive) as Map;
    add(config['url']);
    add(config['token']);
  }
  final remote = stored[_remote];
  if (remote != null) {
    final state = jsonDecode(remote) as Map;
    for (final key in [
      'lastRemoteId',
      'stationToken',
      'signSeed',
      'agreeSeed',
    ]) {
      add(state[key]);
    }
    for (final peer in [state['desk'], state['station']]) {
      if (peer is Map) {
        add(peer['host']);
        add(peer['wakeMac']);
      }
    }
  }
  return values.toList();
}

/// Một bộ lắng nghe cho cả isolate. Không giữ tham chiếu đến từng AppLog.
int _revision = 0;
bool _listening = false;

int get appSecretsRevision {
  if (!_listening) {
    for (final key in [..._plainKeys, _drive, _remote]) {
      _storage.registerListener(key: key, listener: (_) => _revision++);
    }
    _listening = true;
  }
  return _revision;
}
