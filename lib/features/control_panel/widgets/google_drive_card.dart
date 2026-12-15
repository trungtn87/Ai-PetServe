import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/storage/google_drive_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../drive_hub/drive_hub_service.dart';
import '../../google_drive/google_auth.dart';
import '../../google_drive/google_drive_backend.dart';

/// Thẻ "Google Drive" (G1): đăng nhập Google, xem tài khoản và thư mục,
/// chép dữ liệu cũ từ Apps Script một lần, đăng xuất.
class GoogleDriveCard extends StatefulWidget {
  const GoogleDriveCard({
    super.key,
    required this.backend,
    required this.driveHubService,
    required this.onChanged,
    required this.onLog,
  });

  final GoogleDriveBackend backend;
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

  Future<String> _migrate() async {
    final exported = await widget.driveHubService.exportAppsScript();
    final data = exported.data;
    if (data == null) {
      throw StateError(exported.error ?? 'Không đọc được dữ liệu cũ.');
    }
    final copied = await widget.backend.importAppsScript(data);
    return 'Đã chép ${copied.rules} tệp quy tắc và ${copied.chats} tin chat '
        '(${copied.sessions} phiên) sang thư mục mới.';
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
                        '(rules, chats, memory, summaries)'
                        '${_account.migratedAt == null ? '' : '\nĐã chép dữ liệu cũ từ Apps Script.'}'
                  : 'Đăng nhập để Z đọc quy tắc và lưu nhật ký chat thẳng vào '
                        'thư mục "${GoogleDriveBackend.folderName}" trên Drive của bạn. '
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
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(_migrate),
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
