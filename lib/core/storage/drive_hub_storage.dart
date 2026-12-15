import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Kết nối dữ liệu của app: Google Drive gọi thẳng (G1 + G2) hoặc Apps Script cũ.
class DriveHubConfig {
  const DriveHubConfig({
    this.webhookUrl,
    this.secretToken,
    this.revision,
    this.google = false,
  });

  /// Google Drive gọi thẳng. Khi đó [webhookUrl] và [secretToken] để trống.
  const DriveHubConfig.google(String this.revision)
    : webhookUrl = null,
      secretToken = null,
      google = true;

  final String? revision;
  final bool google;
  String get cacheScope => revision ?? (isConfigured ? 'legacy' : 'offline');
  bool matches(DriveHubConfig other) =>
      google == other.google &&
      revision == other.revision &&
      webhookUrl == other.webhookUrl &&
      secretToken == other.secretToken;
  static String newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  final String? webhookUrl;
  final String? secretToken;

  bool get isConfigured {
    if (google) return true;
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
    final record = await _storage.read(key: 'drive_connection_v2');
    if (record != null) {
      final data = jsonDecode(record) as Map;
      return DriveHubConfig(
        webhookUrl: data['url'] as String?,
        secretToken: data['token'] as String?,
        revision: data['revision'] as String,
      );
    }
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

    final previous = await readConfig();
    if (previous.webhookUrl == trimmedUrl &&
        previous.secretToken == trimmedToken) {
      return;
    }
    await _storage.write(
      key: 'drive_connection_v2',
      value: jsonEncode({
        'url': trimmedUrl,
        'token': trimmedToken,
        'revision': DriveHubConfig.newId(),
      }),
    );
    await _removeLegacy();
  }

  Future<void> _removeLegacy() async {
    await _storage.delete(key: _webhookUrlKey);
    await _storage.delete(key: _secretTokenKey);
  }

  @override
  Future<void> deleteConfig() async {
    // Keep a disconnected generation so a failed legacy cleanup cannot reconnect.
    await _storage.write(
      key: 'drive_connection_v2',
      value: jsonEncode({'revision': DriveHubConfig.newId()}),
    );
    await _removeLegacy();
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
