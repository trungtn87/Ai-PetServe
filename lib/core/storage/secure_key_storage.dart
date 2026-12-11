import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Contract for securely storing and retrieving the Gemini API key.
abstract interface class SecureKeyStorage {
  Future<String?> readApiKey();

  Future<void> saveApiKey(String apiKey);

  Future<void> deleteApiKey();

  Future<bool> hasApiKey();
}

/// [SecureKeyStorage] backed by `flutter_secure_storage` (Android Keystore).
class FlutterSecureKeyStorage implements SecureKeyStorage {
  const FlutterSecureKeyStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _geminiApiKeyName = 'gemini_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readApiKey() async {
    final value = await _storage.read(key: _geminiApiKeyName);
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  @override
  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteApiKey();
      return;
    }
    await _storage.write(key: _geminiApiKeyName, value: trimmed);
  }

  @override
  Future<void> deleteApiKey() async {
    await _storage.delete(key: _geminiApiKeyName);
  }

  @override
  Future<bool> hasApiKey() async {
    final key = await readApiKey();
    return key != null && key.isNotEmpty;
  }

  /// Masks an API key for safe display in the Control Panel UI.
  static String maskApiKey(String key) {
    final trimmed = key.trim();
    if (trimmed.length >= 8) {
      final start = trimmed.substring(0, 4);
      final end = trimmed.substring(trimmed.length - 4);
      return '$start••••••••$end';
    }
    return '••••••••';
  }
}
