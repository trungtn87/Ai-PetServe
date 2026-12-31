import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/storage/secure_key_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../ai_brain/ai_brain_provider.dart';
import '../../ai_brain/ai_config.dart';
import '../../ai_brain/ai_routes.dart';
import '../../ai_brain/claude_fallback_store.dart';
import '../../ai_brain/model_catalog.dart';
import 'model_picker_sheet.dart';

/// Card for managing the Gemini and Claude keys, model choice from the model
/// lists, the Claude fallback switch, the prompt and connection tests.
class AiSettingsCard extends StatefulWidget {
  const AiSettingsCard({
    super.key,
    required this.keyStorage,
    required this.configStore,
    required this.aiBrain,
    required this.onOpenQuickChat,
    required this.onClearChatHistory,
    required this.onLog,
    required this.chatMessageCount,
    this.configRevision = 0,
    this.onConfigSaved,
    this.claudeKeyStorage,
    this.claudeStore,
    this.modelCatalog,
  });

  final SecureKeyStorage keyStorage;
  final AiConfigStore configStore;
  final AiBrainProvider aiBrain;
  final VoidCallback onOpenQuickChat;
  final Future<void> Function() onClearChatHistory;
  final void Function(String message) onLog;
  final int chatMessageCount;
  final int configRevision;
  final ValueChanged<AiConfig>? onConfigSaved;
  final ClaudeKeyStorage? claudeKeyStorage;
  final ClaudeFallbackStore? claudeStore;
  final ModelCatalog? modelCatalog;

  @override
  State<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiSettingsCardState extends State<AiSettingsCard> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _primaryModelController = TextEditingController();
  final TextEditingController _fallbackModelController =
      TextEditingController();
  final TextEditingController _systemPromptController = TextEditingController();
  final TextEditingController _claudeKeyController = TextEditingController();
  final TextEditingController _claudeModelController = TextEditingController(
    text: ClaudeFallbackSettings.defaultModel,
  );
  final TextEditingController _claudeCapController = TextEditingController(
    text: '${ClaudeFallbackSettings.defaultDailyCap}',
  );

  late final ClaudeKeyStorage _claudeKeys =
      widget.claudeKeyStorage ?? const FlutterClaudeKeyStorage();
  late final ClaudeFallbackStore _claudeStore =
      widget.claudeStore ?? const ClaudeFallbackStore();
  ModelCatalog? _ownedCatalog;
  ModelCatalog get _catalog =>
      widget.modelCatalog ?? (_ownedCatalog ??= ModelCatalog());

  bool _claudeEnabled = false;
  String? _maskedClaudeKey;
  bool _isSavingClaudeKey = false;
  int _claudeUsedToday = 0;

  bool _obscureApiKey = true;
  String? _maskedSavedKey;
  bool _isSavingKey = false;
  bool _isSavingConfig = false;
  bool _isTestingAi = false;
  bool _isClearingChat = false;
  String? _testStatusMessage;
  bool _testStatusIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialValues());
  }

  @override
  void didUpdateWidget(covariant AiSettingsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.configRevision != widget.configRevision) {
      unawaited(_reloadConfigFields());
    }
  }

  Future<void> _reloadConfigFields() async {
    try {
      final config = await widget.configStore.load();
      if (!mounted) return;
      setState(() {
        _primaryModelController.text = config.primaryModel;
        _fallbackModelController.text = config.fallbackModel;
        _systemPromptController.text = config.systemPrompt;
      });
    } catch (_) {}
  }

  Future<void> _loadInitialValues() async {
    try {
      final savedKey = await widget.keyStorage.readApiKey();
      final config = await widget.configStore.load();
      if (!mounted) return;
      setState(() {
        _maskedSavedKey = savedKey != null
            ? FlutterSecureKeyStorage.maskApiKey(savedKey)
            : null;
        _primaryModelController.text = config.primaryModel;
        _fallbackModelController.text = config.fallbackModel;
        _systemPromptController.text = config.systemPrompt;
      });
    } catch (e) {
      widget.onLog('Lỗi đọc cấu hình AI: $e');
    }
    await _loadClaudeValues();
  }

  Future<void> _loadClaudeValues() async {
    try {
      final settings = await _claudeStore.load();
      final used = await _claudeStore.usedToday();
      if (!mounted) return;
      setState(() {
        _claudeEnabled = settings.enabled;
        _claudeModelController.text = settings.model;
        _claudeCapController.text = '${settings.dailyCap}';
        _claudeUsedToday = used;
      });
    } catch (_) {}
    try {
      final key = await _claudeKeys.readClaudeKey();
      if (!mounted) return;
      setState(() {
        _maskedClaudeKey = key == null
            ? null
            : FlutterSecureKeyStorage.maskApiKey(key);
      });
    } catch (_) {}
  }

  Future<void> _saveClaudeKey() async {
    if (_isSavingClaudeKey) return;
    final raw = _claudeKeyController.text.trim();
    if (raw.isEmpty) {
      widget.onLog('Vui lòng nhập Claude API Key trước khi lưu.');
      return;
    }
    setState(() => _isSavingClaudeKey = true);
    try {
      await _claudeKeys.saveClaudeKey(raw);
      if (!mounted) return;
      setState(() {
        _maskedClaudeKey = FlutterSecureKeyStorage.maskApiKey(raw);
        _claudeKeyController.clear();
        _isSavingClaudeKey = false;
      });
      widget.onLog('Đã lưu Claude API Key ($_maskedClaudeKey).');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingClaudeKey = false);
      widget.onLog('Lỗi lưu Claude API Key: $e');
    }
  }

  Future<void> _deleteClaudeKey() async {
    if (_isSavingClaudeKey) return;
    setState(() => _isSavingClaudeKey = true);
    try {
      await _claudeKeys.deleteClaudeKey();
      if (!mounted) return;
      setState(() {
        _maskedClaudeKey = null;
        _isSavingClaudeKey = false;
      });
      widget.onLog('Đã xóa Claude API Key.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingClaudeKey = false);
      widget.onLog('Lỗi xóa Claude API Key: $e');
    }
  }

  Future<void> _pickModel(
    ModelVendor vendor,
    TextEditingController target,
  ) async {
    final picked = await showModelPickerSheet(
      context: context,
      catalog: _catalog,
      vendor: vendor,
      apiKeyLoader: vendor == ModelVendor.gemini
          ? widget.keyStorage.readApiKey
          : _claudeKeys.readClaudeKey,
      current: target.text.trim(),
    );
    if (picked == null || !mounted) return;
    setState(() => target.text = picked);
  }

  Future<void> _saveApiKey() async {
    if (_isSavingKey) return;
    final raw = _apiKeyController.text.trim();
    if (raw.isEmpty) {
      widget.onLog('Vui lòng nhập API Key trước khi lưu.');
      return;
    }

    setState(() => _isSavingKey = true);
    try {
      await widget.keyStorage.saveApiKey(raw);
      await _claudeStore.clearGeminiCooldown();
      if (!mounted) return;
      setState(() {
        _maskedSavedKey = FlutterSecureKeyStorage.maskApiKey(raw);
        _apiKeyController.clear();
        _isSavingKey = false;
      });
      widget.onLog('Đã lưu Gemini API Key ($_maskedSavedKey).');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingKey = false);
      widget.onLog('Lỗi lưu API Key: $e');
    }
  }

  Future<void> _deleteApiKey() async {
    if (_isSavingKey) return;
    setState(() => _isSavingKey = true);
    try {
      await widget.keyStorage.deleteApiKey();
      await _claudeStore.clearGeminiCooldown();
      if (!mounted) return;
      setState(() {
        _maskedSavedKey = null;
        _apiKeyController.clear();
        _isSavingKey = false;
      });
      widget.onLog('Đã xóa Gemini API Key.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingKey = false);
      widget.onLog('Lỗi xóa API Key: $e');
    }
  }

  Future<void> _saveConfig({bool silent = false}) async {
    if (_isSavingConfig) return;
    setState(() => _isSavingConfig = true);
    try {
      final primary = _primaryModelController.text.trim().isEmpty
          ? AiConfig.defaultPrimaryModel
          : _primaryModelController.text.trim();
      final fallback = _fallbackModelController.text.trim().isEmpty
          ? AiConfig.defaultFallbackModel
          : _fallbackModelController.text.trim();
      final prompt = _systemPromptController.text.trim().isEmpty
          ? AiConfig.defaultSystemPrompt
          : _systemPromptController.text.trim();

      final existing = await widget.configStore.load(reload: true);
      final config = existing.copyWith(
        primaryModel: primary,
        fallbackModel: fallback,
        systemPrompt: prompt,
      );
      await widget.configStore.save(config);
      if (primary != existing.primaryModel ||
          fallback != existing.fallbackModel) {
        await _claudeStore.clearGeminiCooldown();
      }
      widget.onConfigSaved?.call(config);
      final cap = int.tryParse(_claudeCapController.text.trim());
      final claudeModel = _claudeModelController.text.trim();
      await _claudeStore.save(
        ClaudeFallbackSettings(
          enabled: _claudeEnabled,
          model: claudeModel.isEmpty
              ? ClaudeFallbackSettings.defaultModel
              : claudeModel,
          dailyCap: cap == null || cap < 0
              ? ClaudeFallbackSettings.defaultDailyCap
              : cap,
        ),
      );
      if (!mounted) return;
      setState(() {
        _primaryModelController.text = primary;
        _fallbackModelController.text = fallback;
        _systemPromptController.text = prompt;
        _isSavingConfig = false;
      });
      if (!silent) {
        widget.onLog('Đã lưu cấu hình AI ($primary / $fallback).');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingConfig = false);
      widget.onLog('Lỗi lưu cấu hình AI: $e');
    }
  }

  Future<void> _testConnection() async {
    if (_isTestingAi) return;
    await _saveConfig(silent: true);
    if (!mounted) return;
    setState(() {
      _isTestingAi = true;
      _testStatusMessage = null;
    });

    try {
      // Nút này thử khóa trên điện thoại, nên không đi qua PC.
      final brain = phoneBrain(widget.aiBrain) ?? widget.aiBrain;
      final reply = await brain.generateReply(
        prompt: 'Chào Z, trả lời ngắn 1 câu để xác nhận kết nối thành công nhé.',
      );
      if (!mounted) return;

      if (reply.isError) {
        final code = reply.errorCode ?? 'ERROR';
        final msg = 'Thất bại [$code]: ${reply.text}';
        setState(() {
          _isTestingAi = false;
          _testStatusIsError = true;
          _testStatusMessage = msg;
        });
        widget.onLog('Test AI thất bại ($code)');
      } else {
        final modelLabel = reply.modelUsed ?? 'unknown';
        final fallbackTag = !reply.isFallbackUsed
            ? ''
            : modelLabel.startsWith('claude-')
            ? ' (dự phòng Claude)'
            : ' (dự phòng Gemini)';
        final msg = 'OK [$modelLabel$fallbackTag]: ${reply.text}';
        setState(() {
          _isTestingAi = false;
          _testStatusIsError = false;
          _testStatusMessage = msg;
        });
        widget.onLog('Test AI thành công ($modelLabel$fallbackTag)');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTestingAi = false;
        _testStatusIsError = true;
        _testStatusMessage = 'Lỗi không mong muốn: $e';
      });
      widget.onLog('Test AI lỗi: $e');
    }
  }

  Future<void> _clearHistory() async {
    if (_isClearingChat) return;
    setState(() => _isClearingChat = true);
    try {
      await widget.onClearChatHistory();
    } finally {
      if (mounted) {
        setState(() => _isClearingChat = false);
      }
    }
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _primaryModelController.dispose();
    _fallbackModelController.dispose();
    _systemPromptController.dispose();
    _claudeKeyController.dispose();
    _claudeModelController.dispose();
    _claudeCapController.dispose();
    _ownedCatalog?.dispose();
    super.dispose();
  }

  Widget _buildClaudeSection(PetServeTokens tokens) {
    final hasClaudeKey = _maskedClaudeKey != null;
    final cap = int.tryParse(_claudeCapController.text.trim());
    return Container(
      padding: const EdgeInsets.all(PetServeSpace.md),
      decoration: BoxDecoration(
        color: tokens.surfaceMuted,
        borderRadius: BorderRadius.circular(PetServeRadius.sm),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Dùng Claude khi Gemini lỗi',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    Text(
                      hasClaudeKey
                          ? 'Claude Key: $_maskedClaudeKey · hôm nay đã dùng '
                                '$_claudeUsedToday/${cap ?? ClaudeFallbackSettings.defaultDailyCap} lượt'
                          : 'Chưa lưu Claude API Key',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _claudeEnabled,
                onChanged: (value) => setState(() => _claudeEnabled = value),
              ),
            ],
          ),
          const SizedBox(height: PetServeSpace.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _claudeKeyController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Claude API Key',
                    hintText: hasClaudeKey
                        ? 'Dán key mới để cập nhật...'
                        : 'sk-ant-...',
                  ),
                ),
              ),
              const SizedBox(width: PetServeSpace.sm),
              FilledButton(
                onPressed: _isSavingClaudeKey ? null : _saveClaudeKey,
                child: const Text('Lưu Key'),
              ),
              if (hasClaudeKey)
                IconButton(
                  tooltip: 'Xóa Claude API Key',
                  onPressed: _isSavingClaudeKey ? null : _deleteClaudeKey,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: tokens.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: PetServeSpace.sm),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: _ModelField(
                  controller: _claudeModelController,
                  label: 'Model Claude',
                  onTap: () =>
                      _pickModel(ModelVendor.claude, _claudeModelController),
                ),
              ),
              const SizedBox(width: PetServeSpace.sm),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _claudeCapController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Lượt Claude/ngày',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final hasKey = _maskedSavedKey != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Z tự làm việc của máy. Câu cần AI thì hỏi AI trên PC khi Z Desk đang bật và đã mở khóa, '
              'không thì dùng Gemini rồi Claude bằng khóa ở đây. Thu chi và ghi chú riêng không gửi cho AI.',
            ),
            const SizedBox(height: PetServeSpace.md),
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
                    Icons.auto_awesome_rounded,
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
                        'Cấu hình AI',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Text(
                        '${widget.chatMessageCount} tin nhắn đã lưu cục bộ',
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(
                  label: hasKey ? 'Đã lưu Key' : 'Chưa có Key',
                  backgroundColor: hasKey
                      ? tokens.successSoft
                      : tokens.dangerSoft,
                  foregroundColor: hasKey ? tokens.success : tokens.danger,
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
                    hasKey ? Icons.vpn_key_rounded : Icons.key_off_rounded,
                    size: 16,
                    color: hasKey ? tokens.success : tokens.danger,
                  ),
                  const SizedBox(width: PetServeSpace.sm),
                  Expanded(
                    child: Text(
                      hasKey
                          ? 'API Key đã lưu: $_maskedSavedKey'
                          : 'Chưa lưu API Key (lưu an toàn trong Keystore)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: hasKey ? tokens.textPrimary : tokens.danger,
                      ),
                    ),
                  ),
                  if (hasKey)
                    IconButton(
                      tooltip: 'Xóa API Key',
                      onPressed: _isSavingKey ? null : _deleteApiKey,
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _apiKeyController,
                    obscureText: _obscureApiKey,
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key',
                      hintText: hasKey ? 'Dán key mới để cập nhật...' : 'AIza...',
                      suffixIcon: IconButton(
                        tooltip: _obscureApiKey ? 'Hiện key' : 'Ẩn key',
                        icon: Icon(
                          _obscureApiKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () {
                          setState(() => _obscureApiKey = !_obscureApiKey);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                FilledButton(
                  onPressed: _isSavingKey ? null : _saveApiKey,
                  child: const Text('Lưu Key'),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.lg),
            const Divider(),
            const SizedBox(height: PetServeSpace.lg),
            Row(
              children: <Widget>[
                Expanded(
                  child: _ModelField(
                    controller: _primaryModelController,
                    label: 'Model chính',
                    onTap: () =>
                        _pickModel(ModelVendor.gemini, _primaryModelController),
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                Expanded(
                  child: _ModelField(
                    controller: _fallbackModelController,
                    label: 'Model dự phòng',
                    onTap: () => _pickModel(
                      ModelVendor.gemini,
                      _fallbackModelController,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.md),
            _buildClaudeSection(tokens),
            const SizedBox(height: PetServeSpace.md),
            TextField(
              controller: _systemPromptController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'System Prompt (tính cách Z)',
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSavingConfig ? null : () => _saveConfig(),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text(
                      'Lưu cấu hình',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _isTestingAi ? null : _testConnection,
                    icon: _isTestingAi
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text(
                      'Test kết nối AI',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (_testStatusMessage != null) ...<Widget>[
              const SizedBox(height: PetServeSpace.md),
              Container(
                padding: const EdgeInsets.all(PetServeSpace.md),
                decoration: BoxDecoration(
                  color: _testStatusIsError
                      ? tokens.dangerSoft
                      : tokens.successSoft,
                  borderRadius: BorderRadius.circular(PetServeRadius.sm),
                  border: Border.all(
                    color: _testStatusIsError
                        ? tokens.danger.withValues(alpha: 0.45)
                        : tokens.success.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      _testStatusIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: _testStatusIsError ? tokens.danger : tokens.success,
                    ),
                    const SizedBox(width: PetServeSpace.sm),
                    Expanded(
                      child: Text(
                        _testStatusMessage!,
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
            const SizedBox(height: PetServeSpace.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: widget.onOpenQuickChat,
                    icon: const Icon(Icons.forum_rounded, size: 18),
                    label: const Text(
                      'Chat nhanh trong App',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: PetServeSpace.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isClearingChat ? null : _clearHistory,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text(
                      'Làm mới cuộc chat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Read-only model name; tapping it opens the model list.
class _ModelField extends StatelessWidget {
  const _ModelField({
    required this.controller,
    required this.label,
    required this.onTap,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: true,
      onTap: onTap,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(PetServeRadius.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: foregroundColor,
        ),
      ),
    );
  }
}
