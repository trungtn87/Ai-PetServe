import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/storage/drive_hub_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../drive_hub/drive_hub_service.dart';

/// Card for configuring Google Drive Hub Apps Script Webhook and syncing config/memory.
class DriveHubCard extends StatefulWidget {
  const DriveHubCard({
    super.key,
    required this.storage,
    required this.driveHubService,
    required this.onSyncFromDrive,
    required this.onLog,
    this.onConnectionChanged,
    this.lastSyncedAt,
    this.isAutoSyncing = false,
  });

  final DriveHubStorage storage;
  final DriveHubService driveHubService;
  final Future<({bool ok, String message})> Function() onSyncFromDrive;
  final void Function(String message) onLog;
  final Future<void> Function(String oldScope)? onConnectionChanged;
  final int? lastSyncedAt;
  final bool isAutoSyncing;

  @override
  State<DriveHubCard> createState() => _DriveHubCardState();
}

class _DriveHubCardState extends State<DriveHubCard> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();

  DriveHubConfig _savedConfig = const DriveHubConfig();
  bool _obscureToken = true;
  bool _isSaving = false;
  bool _isTesting = false;
  bool _isSyncing = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedConfig());
  }

  Future<void> _loadSavedConfig() async {
    try {
      final config = await widget.storage.readConfig();
      if (!mounted) return;
      setState(() => _savedConfig = config);
    } catch (e) {
      widget.onLog('Lỗi đọc cấu hình Drive Hub: $e');
    }
  }

  Future<bool> _saveConfig({bool silent = false}) async {
    if (_isSaving) return false;
    final typedUrl = _urlController.text.trim();
    final typedToken = _tokenController.text.trim();

    final effectiveUrl = typedUrl.isNotEmpty
        ? typedUrl
        : (_savedConfig.webhookUrl ?? '');
    final effectiveToken = typedToken.isNotEmpty
        ? typedToken
        : effectiveUrl == _savedConfig.webhookUrl
        ? (_savedConfig.secretToken ?? '')
        : '';

    if (effectiveUrl.isEmpty || effectiveToken.isEmpty) {
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Nhập URL và token cho kết nối này.';
      });
      return false;
    }

    setState(() => _isSaving = true);
    try {
      await widget.storage.saveConfig(
        webhookUrl: effectiveUrl,
        secretToken: effectiveToken,
      );
      final updated = await widget.storage.readConfig();
      if (!_savedConfig.matches(updated)) {
        await widget.onConnectionChanged?.call(_savedConfig.cacheScope);
      }
      if (!mounted) return false;
      setState(() {
        _savedConfig = updated;
        _urlController.clear();
        _tokenController.clear();
        _isSaving = false;
      });
      if (!silent) {
        widget.onLog('Đã lưu cấu hình Google Drive Hub.');
      }
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _isSaving = false;
        _statusIsError = true;
        _statusMessage = 'Không lưu được cấu hình Hub. Vui lòng thử lại.';
      });
      widget.onLog('Lỗi lưu cấu hình Drive Hub: $e');
      return false;
    }
  }

  Future<void> _deleteConfig() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.storage.deleteConfig();
      await widget.onConnectionChanged?.call(_savedConfig.cacheScope);
      if (!mounted) return;
      setState(() {
        _savedConfig = const DriveHubConfig();
        _urlController.clear();
        _tokenController.clear();
        _statusMessage = null;
        _isSaving = false;
      });
      widget.onLog('Đã xóa cấu hình Google Drive Hub.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      widget.onLog('Lỗi xóa cấu hình Drive Hub: $e');
    }
  }

  Future<void> _testPushSampleTask() async {
    if (_isTesting) return;

    if (_urlController.text.trim().isNotEmpty ||
        _tokenController.text.trim().isNotEmpty) {
      if (!await _saveConfig(silent: true)) return;
    }

    if (!mounted) return;
    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });

    final result = await widget.driveHubService.addTask(
      content: '[Test] Kết nối PetServe Z thành công',
      ai: '@gemini',
    );
    if (!mounted) return;

    if (result.ok) {
      final msg = result.message ?? 'Đã đẩy task mẫu lên AI_Task_Queue!';
      setState(() {
        _isTesting = false;
        _statusIsError = false;
        _statusMessage = 'Thành công: $msg';
      });
      widget.onLog('Test Drive Hub thành công: $msg');
    } else {
      final err = result.error ?? result.message ?? 'Lỗi không xác định';
      setState(() {
        _isTesting = false;
        _statusIsError = true;
        _statusMessage = 'Thất bại: $err';
      });
      widget.onLog('Test Drive Hub thất bại: $err');
    }
  }

  Future<void> _syncFromDrive() async {
    if (_isSyncing) return;

    if (_urlController.text.trim().isNotEmpty ||
        _tokenController.text.trim().isNotEmpty) {
      if (!await _saveConfig(silent: true)) return;
    }

    if (!mounted) return;
    setState(() {
      _isSyncing = true;
      _statusMessage = null;
    });

    final outcome = await widget.onSyncFromDrive();
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _statusIsError = !outcome.ok;
      _statusMessage = outcome.message;
    });
  }

  static String _formatSyncTime(int? epochMs) {
    if (epochMs == null) return 'Chưa đồng bộ';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final configured = _savedConfig.isConfigured;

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
                    Icons.cloud_sync_rounded,
                    size: 19,
                    color: tokens.accentText,
                  ),
                ),
                const SizedBox(width: PetServeSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Kết nối Google Drive Hub',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: tokens.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.isAutoSyncing
                                  ? 'Đồng bộ gần nhất: Đang đồng bộ...'
                                  : 'Đồng bộ gần nhất: ${_formatSyncTime(widget.lastSyncedAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: configured ? tokens.successSoft : tokens.dangerSoft,
                    borderRadius: BorderRadius.circular(PetServeRadius.pill),
                  ),
                  child: Text(
                    configured ? 'Đã kết nối' : 'Chưa cấu hình',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: configured ? tokens.success : tokens.danger,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.surfaceMuted,
                borderRadius: BorderRadius.circular(PetServeRadius.sm),
                border: Border.all(color: tokens.border),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    configured
                        ? Icons.verified_outlined
                        : Icons.link_off_rounded,
                    size: 16,
                    color: configured ? tokens.success : tokens.danger,
                  ),
                  const SizedBox(width: PetServeSpace.sm),
                  Expanded(
                    child: Text(
                      configured
                          ? 'Webhook: ${FlutterDriveHubStorage.maskUrl(_savedConfig.webhookUrl!)}\n'
                                'Token: ${FlutterDriveHubStorage.maskToken(_savedConfig.secretToken!)}'
                          : 'Chưa lưu Apps Script Webhook URL & Secret Token',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: configured ? tokens.textPrimary : tokens.danger,
                      ),
                    ),
                  ),
                  if (configured)
                    IconButton(
                      tooltip: 'Xóa cấu hình Hub',
                      onPressed: _isSaving ? null : _deleteConfig,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: tokens.textSecondary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Apps Script Webhook URL',
                hintText: configured
                    ? 'Dán URL mới để cập nhật...'
                    : 'https://script.google.com/macros/s/.../exec',
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
            TextField(
              controller: _tokenController,
              obscureText: _obscureToken,
              decoration: InputDecoration(
                labelText: 'Secret Token',
                hintText: configured
                    ? 'Dán token mới để cập nhật...'
                    : 'Nhập secret token của Apps Script',
                suffixIcon: IconButton(
                  tooltip: _obscureToken ? 'Hiện token' : 'Ẩn token',
                  icon: Icon(
                    _obscureToken
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () {
                    setState(() => _obscureToken = !_obscureToken);
                  },
                ),
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
            FilledButton.icon(
              onPressed: _isSaving ? null : () => _saveConfig(),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Lưu cấu hình Hub'),
            ),
            const SizedBox(height: PetServeSpace.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: (_isSyncing || widget.isAutoSyncing)
                        ? null
                        : _syncFromDrive,
                    icon: (_isSyncing || widget.isAutoSyncing)
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: const Text(
                      'Đồng bộ từ Drive',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isTesting ? null : _testPushSampleTask,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_and_archive_outlined, size: 18),
                    label: const Text(
                      'Test đẩy 1 task mẫu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (_statusMessage != null) ...<Widget>[
              const SizedBox(height: PetServeSpace.md),
              Container(
                padding: const EdgeInsets.all(PetServeSpace.md),
                decoration: BoxDecoration(
                  color: _statusIsError
                      ? tokens.dangerSoft
                      : tokens.successSoft,
                  borderRadius: BorderRadius.circular(PetServeRadius.sm),
                  border: Border.all(
                    color: _statusIsError
                        ? tokens.danger.withValues(alpha: 0.45)
                        : tokens.success.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: _statusIsError ? tokens.danger : tokens.success,
                    ),
                    const SizedBox(width: PetServeSpace.sm),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
