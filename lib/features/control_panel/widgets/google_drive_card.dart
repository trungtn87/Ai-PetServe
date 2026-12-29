import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/storage/drive_hub_storage.dart';
import '../../../core/storage/google_drive_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../drive_hub/drive_hub_service.dart';
import '../../google_drive/google_auth.dart';
import '../../google_drive/google_drive_backend.dart';
import '../../google_drive/google_sheets_store.dart';

/// Thẻ "Google Drive" (G1 + G2): đăng nhập Google, xem tài khoản, thư mục và
/// Google Sheet, chép dữ liệu cũ từ Apps Script một lần, đăng xuất.
class GoogleDriveCard extends StatefulWidget {
  const GoogleDriveCard({
    super.key,
    required this.backend,
    required this.driveHubService,
    required this.onChanged,
    required this.onLog,
    this.legacyStorage = const FlutterDriveHubStorage(),
    this.onSyncNow,
    this.lastSyncedAt,
    this.isAutoSyncing = false,
  });

  final GoogleDriveBackend backend;

  /// Địa chỉ Apps Script cũ đã lưu (nếu có), chỉ dùng để chép dữ liệu.
  final DriveHubStorage legacyStorage;

  /// Tải lại quy tắc, cấu hình AI và ghi nhớ từ Drive ngay.
  final Future<({bool ok, String message})> Function()? onSyncNow;
  final int? lastSyncedAt;
  final bool isAutoSyncing;
  final DriveHubService driveHubService;

  /// Gọi sau khi đăng nhập, đăng xuất hoặc chép xong dữ liệu để tải lại quy tắc.
  final Future<void> Function() onChanged;
  final void Function(String message) onLog;

  @override
  State<GoogleDriveCard> createState() => _GoogleDriveCardState();
}

class _GoogleDriveCardState extends State<GoogleDriveCard> {
  GoogleDriveAccount _account = const GoogleDriveAccount();
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final account = await widget.backend.storage.read();
      if (mounted) setState(() => _account = account);
    } catch (e) {
      widget.onLog('Lỗi đọc tài khoản Google: $e');
    }
  }

  Future<void> _run(
    Future<String> Function() action, {
    bool reload = true,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    String message;
    var error = false;
    try {
      message = await action();
    } on GoogleAuthRequired catch (e) {
      message = e.message;
      error = true;
    } on StateError catch (e) {
      message = e.message;
      error = true;
    } catch (e) {
      message = '$e';
      error = true;
    }
    await _load();
    if (reload && !error) {
      try {
        await widget.onChanged();
      } catch (_) {}
    }
    widget.onLog('Google Drive: $message');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = message;
      _statusIsError = error;
    });
  }

  Future<String> _signIn() async {
    final account = await widget.backend.signIn();
    return 'Đã đăng nhập ${account.email}. Thư mục "${GoogleDriveBackend.folderName}" đã sẵn sàng.';
  }

  Future<String> _signOut() async {
    await widget.backend.signOut();
    return 'Đã đăng xuất Google trên máy. Tệp trên Drive giữ nguyên.';
  }

  Future<String> _syncNow() async {
    final outcome = await widget.onSyncNow!();
    if (!outcome.ok) throw StateError(outcome.message);
    return outcome.message;
  }

  static String _syncTime(int epochMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _startMigration() async {
    var legacy = await widget.legacyStorage.readConfig();
    if (legacy.google || !legacy.isConfigured) {
      final typed = await _askLegacy();
      if (typed == null) return;
      legacy = typed;
    }
    await _run(() => _migrate(legacy));
  }

  /// Hỏi địa chỉ và mã bí mật Apps Script cũ cho lần chép này. Không lưu lại.
  Future<DriveHubConfig?> _askLegacy() async {
    final url = TextEditingController();
    final token = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Apps Script cũ'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                'App không còn lưu địa chỉ Apps Script. Dán Web App URL và '
                'Secret Token của bản cũ để chép dữ liệu một lần.',
              ),
              const SizedBox(height: PetServeSpace.md),
              TextField(
                controller: url,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Web App URL'),
              ),
              TextField(
                controller: token,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Secret Token'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Chép dữ liệu'),
            ),
          ],
        ),
      );
      if (ok != true) return null;
      final config = DriveHubConfig(
        webhookUrl: url.text.trim(),
        secretToken: token.text.trim(),
      );
      return config.isConfigured ? config : null;
    } finally {
      url.dispose();
      token.dispose();
    }
  }

  Future<String> _migrate(DriveHubConfig legacy) async {
    final exported = await widget.driveHubService.exportAppsScript(legacy);
    final data = exported.data;
    if (data == null) {
      throw StateError(exported.error ?? 'Không đọc được dữ liệu cũ.');
    }
    final copied = await widget.backend.importAppsScript(data);
    return 'Đã chép ${copied.rules} tệp quy tắc, ${copied.chats} tin chat '
        '(${copied.sessions} phiên), ${copied.tasks} việc và '
        '${copied.memories} ghi nhớ sang thư mục mới.';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final signedIn = _account.signedIn;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(PetServeRadius.sm),
                  ),
                  child: Icon(
                    Icons.add_to_drive_rounded,
                    size: 19,
                    color: tokens.accentText,
                  ),
                ),
                const SizedBox(width: PetServeSpace.md),
                Expanded(
                  child: Text(
                    'Google Drive',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: signedIn ? tokens.successSoft : tokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(PetServeRadius.pill),
                  ),
                  child: Text(
                    signedIn ? 'Đã đăng nhập' : 'Chưa đăng nhập',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: signedIn ? tokens.success : tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.md),
            Text(
              signedIn
                  ? 'Tài khoản: ${_account.email}\n'
                        'Thư mục: ${GoogleDriveBackend.folderName} '
                        '(rules, chats, memory, summaries)\n'
                        'Bảng: ${GoogleSheetsStore.title} '
                        '(việc, ghi nhớ, cấu hình AI)\n'
                        'Quản lý lịch, việc, từ vựng và tùy chọn ở Bộ nhớ của Z.'
                        '${_account.migratedAt == null ? '' : '\nĐã chép dữ liệu cũ từ Apps Script.'}'
                  : 'Đăng nhập để Z đọc quy tắc, lưu nhật ký chat, việc và ghi nhớ '
                        'thẳng vào thư mục "${GoogleDriveBackend.folderName}" trên Drive của bạn. '
                        'Z tự lưu cả lịch, nội dung việc, từ vựng và cài đặt. Ghi chú riêng chỉ sao lưu khi bạn bật mã hóa. '
                        'App chỉ xin quyền với tệp do chính app tạo.',
              style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
            ),
            const SizedBox(height: PetServeSpace.md),
            if (!signedIn)
              FilledButton.icon(
                onPressed: _busy ? null : () => _run(_signIn),
                icon: const Icon(Icons.login_rounded, size: 18),
                label: const Text('Đăng nhập Google'),
              )
            else ...<Widget>[
              if (widget.onSyncNow != null) ...<Widget>[
                FilledButton.icon(
                  onPressed: (_busy || widget.isAutoSyncing)
                      ? null
                      : () => _run(_syncNow, reload: false),
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: Text(
                    widget.isAutoSyncing ? 'Đang đồng bộ...' : 'Đồng bộ ngay',
                  ),
                ),
                if (widget.lastSyncedAt != null) ...<Widget>[
                  const SizedBox(height: PetServeSpace.xs),
                  Text(
                    'Đồng bộ gần nhất: ${_syncTime(widget.lastSyncedAt!)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: PetServeSpace.sm),
              ],
              OutlinedButton.icon(
                onPressed: _busy ? null : _startMigration,
                icon: const Icon(Icons.move_down_rounded, size: 18),
                label: const Text('Chuyển dữ liệu từ Apps Script'),
              ),
              const SizedBox(height: PetServeSpace.sm),
              TextButton.icon(
                onPressed: _busy ? null : () => _run(_signOut),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Đăng xuất Google'),
              ),
            ],
            if (_busy) ...<Widget>[
              const SizedBox(height: PetServeSpace.sm),
              const LinearProgressIndicator(),
            ],
            if (_status != null) ...<Widget>[
              const SizedBox(height: PetServeSpace.sm),
              Text(
                _status!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _statusIsError ? tokens.danger : tokens.success,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
