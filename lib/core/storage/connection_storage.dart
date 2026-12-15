import 'drive_hub_storage.dart';
import 'google_drive_storage.dart';

/// Kết nối dữ liệu đang dùng (G2).
///
/// Đã đăng nhập Google thì mọi việc đi thẳng tới Google Drive và Google Sheet.
/// Địa chỉ Apps Script cũ (nếu còn lưu) chỉ dùng để chuyển dữ liệu một lần,
/// hoặc khi bạn đăng xuất Google để quay lại cách cũ.
class PetServeConnectionStorage implements DriveHubStorage {
  const PetServeConnectionStorage({
    this.google = const FlutterGoogleDriveStorage(),
    this.legacy = const FlutterDriveHubStorage(),
  });

  final GoogleDriveStorage google;
  final DriveHubStorage legacy;

  @override
  Future<DriveHubConfig> readConfig() async {
    try {
      final scope = (await google.read()).cacheScope;
      if (scope != null) return DriveHubConfig.google(scope);
    } catch (_) {
      // Đọc tài khoản Google lỗi thì dùng kết nối cũ.
    }
    return legacy.readConfig();
  }

  @override
  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  }) => legacy.saveConfig(webhookUrl: webhookUrl, secretToken: secretToken);

  @override
  Future<void> deleteConfig() => legacy.deleteConfig();

  @override
  Future<bool> isConfigured() async => (await readConfig()).isConfigured;
}
