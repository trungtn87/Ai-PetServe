import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Immutable Google Drive Hub webhook configuration.
class DriveHubConfig {
  const DriveHubConfig({this.webhookUrl, this.secretToken});

  final String? webhookUrl;
  final String? secretToken;

  bool get isConfigured {
    final url = webhookUrl?.trim();
    final token = secretToken?.trim();
    return url != null && url.isNotEmpty && token != null && token.isNotEmpty;
  }
}

/// Contract for securely storing and retrieving Drive Hub Webhook credentials.
abstract interface class DriveHubStorage {
  Future<DriveHubConfig> readConfig();

  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  });

  Future<void> deleteConfig();

  Future<bool> isConfigured();
}

/// [DriveHubStorage] backed by `flutter_secure_storage` (Android Keystore).
class FlutterDriveHubStorage implements DriveHubStorage {
  const FlutterDriveHubStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _webhookUrlKey = 'drive_hub_webhook_url';
  static const String _secretTokenKey = 'drive_hub_secret_token';

  final FlutterSecureStorage _storage;

  @override
  Future<DriveHubConfig> readConfig() async {
    final rawUrl = await _storage.read(key: _webhookUrlKey);
    final rawToken = await _storage.read(key: _secretTokenKey);
    final url = rawUrl?.trim();
    final token = rawToken?.trim();

    return DriveHubConfig(
      webhookUrl: (url == null || url.isEmpty) ? null : url,
      secretToken: (token == null || token.isEmpty) ? null : token,
    );
  }

  @override
  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  }) async {
    final trimmedUrl = webhookUrl.trim();
    final trimmedToken = secretToken.trim();

    if (trimmedUrl.isEmpty) {
      await _storage.delete(key: _webhookUrlKey);
    } else {
      await _storage.write(key: _webhookUrlKey, value: trimmedUrl);
    }

    if (trimmedToken.isEmpty) {
      await _storage.delete(key: _secretTokenKey);
    } else {
      await _storage.write(key: _secretTokenKey, value: trimmedToken);
    }
  }

  @override
  Future<void> deleteConfig() async {
    await _storage.delete(key: _webhookUrlKey);
    await _storage.delete(key: _secretTokenKey);
  }

  @override
  Future<bool> isConfigured() async {
    final config = await readConfig();
    return config.isConfigured;
  }

  /// Masks a secret token for safe display in the UI.
  static String maskToken(String token) {
    final trimmed = token.trim();
    if (trimmed.length >= 8) {
      return '${trimmed.substring(0, 4)}••••••••${trimmed.substring(trimmed.length - 4)}';
    }
    return '••••••••';
  }

  /// Masks long Apps Script URLs for compact status display.
  static String maskUrl(String url) {
    final trimmed = url.trim();
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.host.isNotEmpty) {
      final tail = trimmed.length > 10
          ? trimmed.substring(trimmed.length - 10)
          : trimmed;
      return '${parsed.scheme}://${parsed.host}/...$tail';
    }
    if (trimmed.length > 24) {
      return '${trimmed.substring(0, 14)}...${trimmed.substring(trimmed.length - 8)}';
    }
    return trimmed;
  }
}
