import 'dart:convert';

import '../../core/storage/drive_hub_storage.dart';
import '../rules/owner_rules.dart';
import '../shared_memory/remember.dart' as shared show memoryRules;

import 'package:shared_preferences/shared_preferences.dart';

/// Dynamic AI model, prompt, quick chips, and Drive memory cache persisted in SharedPreferences.
class AiConfig {
  const AiConfig({
    this.primaryModel = defaultPrimaryModel,
    this.fallbackModel = defaultFallbackModel,
    this.systemPrompt = defaultSystemPrompt,
    this.quickChips = defaultQuickChips,
    this.memoryCore = '',
    this.lastSyncedAt,
    this.rules = '',
    this.memoryRules = '',
    this.rulesTruncated = false,
    this.rulesUpdatedAt,
    this.rulesLoadedAt,
    this.rulesError,
    this.rulesSupported,
  });

  static const String defaultPrimaryModel = 'gemini-3.6-flash';
  static const String defaultFallbackModel = 'gemini-3.5-flash-lite';
  static const String defaultSystemPrompt =
      'Bạn là Z, trợ lý AI cá nhân trên điện thoại. '
      'Luôn xưng là Z và trả lời bằng tiếng Việt tự nhiên, ngắn gọn trong 2–4 câu, đi thẳng vào trọng tâm, thực tế và giữ nét vui vẻ nhẹ nhàng.';
  static const List<String> defaultQuickChips = <String>[
    'Giao @gemini:',
    'Nhớ giúp mình:',
    'Dịch nhanh:',
    'Tóm tắt:',
  ];

  final String primaryModel;
  final String fallbackModel;
  final String systemPrompt;
  final List<String> quickChips;
  final String memoryCore;
  final int? lastSyncedAt;

  /// Bộ quy tắc của Owner (core.md + phone.md, đã bỏ chú thích, tối đa 4.000 ký tự).
  final String rules;

  /// rules/memory.md: điều Z được và không được tự nhớ, tối đa 1.000 ký tự.
  final String memoryRules;

  /// True khi bộ quy tắc dài hơn 4.000 ký tự và đã bị cắt.
  final bool rulesTruncated;

  /// Lần sửa mới nhất của các tệp quy tắc trên Drive.
  final int? rulesUpdatedAt;

  /// Lúc app tải được bộ quy tắc gần nhất.
  final int? rulesLoadedAt;

  /// Lỗi đọc quy tắc gần nhất (bản đang dùng vẫn là bản tải được trước đó).
  final String? rulesError;

  /// False khi Apps Script chưa có bản biết đọc quy tắc; null khi chưa đồng bộ.
  final bool? rulesSupported;

  AiConfig copyWith({
    String? primaryModel,
    String? fallbackModel,
    String? systemPrompt,
    List<String>? quickChips,
    String? memoryCore,
    int? lastSyncedAt,
    bool clearLastSyncedAt = false,
  }) {
    return AiConfig(
      primaryModel: primaryModel ?? this.primaryModel,
      fallbackModel: fallbackModel ?? this.fallbackModel,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      quickChips: quickChips ?? this.quickChips,
      memoryCore: memoryCore ?? this.memoryCore,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      rules: rules,
      memoryRules: memoryRules,
      rulesTruncated: rulesTruncated,
      rulesUpdatedAt: rulesUpdatedAt,
      rulesLoadedAt: rulesLoadedAt,
      rulesError: rulesError,
      rulesSupported: rulesSupported,
    );
  }

  /// Parses quick chips from either a comma-separated string or a JSON list.
  static List<String> parseQuickChips(Object? raw) {
    if (raw is String) {
      return raw
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    if (raw is List) {
      return raw
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const <String>[];
  }
}

/// Persists [AiConfig] via `shared_preferences` across both isolates.
class AiConfigStore {
  const AiConfigStore({this.connection});
  final DriveHubStorage? connection;
  Future<String> scope() async =>
      (await connection?.readConfig())?.cacheScope ?? 'local';

  static const String _primaryModelKey = 'ai_primary_model';
  static const String _fallbackModelKey = 'ai_fallback_model';
  static const String _systemPromptKey = 'ai_system_prompt';
  static const String _quickChipsKey = 'ai_quick_chips';
  static const String _memoryCoreKey = 'ai_memory_core';
  static const String _lastSyncedAtKey = 'ai_last_synced_at';

  /// Loads the persisted config. Set [reload] to true in the overlay isolate
  /// so edits saved by the main app isolate are visible immediately.
  Future<AiConfig> load({bool reload = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (reload) {
      await prefs.reload();
    }

    final active = await scope();
    final remote =
        jsonDecode(prefs.getString('ai_remote_$active') ?? '{}') as Map;
    // Old merged values lack provenance. Leave them on disk for local recovery.
    final mixed = prefs.containsKey(_lastSyncedAtKey);
    String? local(String key) =>
        prefs.getString('owner_$key') ?? (mixed ? null : prefs.getString(key));
    String? model(String field, String key) {
      final chosen = prefs.getString('owner_$key');
      if (chosen != null && remote['${field}ChangedOnSheet'] != true) {
        return chosen;
      }
      return remote[field] as String? ?? local(key);
    }

    final chips = AiConfig.parseQuickChips(
      remote['chips'] ??
          prefs.getStringList('owner_$_quickChipsKey') ??
          (mixed ? null : prefs.getStringList(_quickChipsKey)),
    );
    return AiConfig(
      primaryModel: _nonEmptyOrDefault(
        model('primary', _primaryModelKey),
        AiConfig.defaultPrimaryModel,
      ),
      fallbackModel: _nonEmptyOrDefault(
        model('fallback', _fallbackModelKey),
        AiConfig.defaultFallbackModel,
      ),
      systemPrompt: _nonEmptyOrDefault(
        remote['prompt'] as String? ?? local(_systemPromptKey),
        AiConfig.defaultSystemPrompt,
      ),
      quickChips: chips.isEmpty ? AiConfig.defaultQuickChips : chips,
      memoryCore: remote['memory'] as String? ?? '',
      lastSyncedAt: remote['synced'] as int?,
      rules: remote['rules'] as String? ?? '',
      memoryRules: remote['memoryRules'] as String? ?? '',
      rulesTruncated: remote['rulesCut'] == true,
      rulesUpdatedAt: remote['rulesAt'] as int?,
      rulesLoadedAt: remote['rulesLoaded'] as int?,
      rulesError: remote['rulesErr'] as String?,
      rulesSupported: remote['rulesOk'] as bool?,
    );
  }

  Future<void> save(AiConfig config) async {
    final current = await load(reload: true);
    final prefs = await SharedPreferences.getInstance();
    final key = 'ai_remote_${await scope()}';
    final remote = jsonDecode(prefs.getString(key) ?? '{}') as Map;
    Future<void> ownerField(
      String stored,
      String remoteKeyToClear,
      String before,
      String after,
    ) async {
      if (before == after) return;
      await prefs.setString('owner_$stored', after);
      remote.remove(remoteKeyToClear);
    }

    // Keep the last Sheet models for comparison on the next sync.
    await ownerField(
      _primaryModelKey,
      'primaryChangedOnSheet',
      current.primaryModel,
      config.primaryModel,
    );
    await ownerField(
      _fallbackModelKey,
      'fallbackChangedOnSheet',
      current.fallbackModel,
      config.fallbackModel,
    );
    await ownerField(
      _systemPromptKey,
      'prompt',
      current.systemPrompt,
      config.systemPrompt,
    );
    if (current.quickChips.join('\n') != config.quickChips.join('\n')) {
      await prefs.setStringList('owner_$_quickChipsKey', config.quickChips);
      remote.remove('chips');
    }
    if (config.memoryCore != current.memoryCore) {
      remote['memory'] = config.memoryCore;
    }
    await prefs.setString(key, jsonEncode(remote));
  }

  /// Merges remote Drive fields into the current config, overwriting only non-empty values.
  Future<AiConfig> mergeAndSaveRemote({
    String? primaryModel,
    String? fallbackModel,
    String? systemPrompt,
    List<String>? quickChips,
    String? memoryCore,
    int? syncedAtMs,
    String? expectedScope,
    List<OwnerRuleFile>? rules,
    String? rulesError,
    bool? rulesSupported,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final active = expectedScope ?? await scope();
    final key = 'ai_remote_$active';
    final fields = jsonDecode(prefs.getString(key) ?? '{}') as Map;

    // AiConfig has only Key/Value columns. A later fetch is not a later edit.
    // The first observation establishes a baseline for each model and scope.
    void mergeModel(String field, String? incoming) {
      final value = _trimOrNull(incoming);
      if (value == null) return;
      if (fields[field] != null && fields[field] != value) {
        fields['${field}ChangedOnSheet'] = true;
      }
      fields[field] = value;
    }

    mergeModel('primary', primaryModel);
    mergeModel('fallback', fallbackModel);
    final prompt = _trimOrNull(systemPrompt);
    if (prompt != null) fields['prompt'] = prompt;
    final chips = AiConfig.parseQuickChips(quickChips);
    if (chips.isNotEmpty) fields['chips'] = chips;
    if (memoryCore != null) fields['memory'] = memoryCore.trim();
    final now = syncedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    fields['synced'] = now;
    if (rulesSupported != null) fields['rulesOk'] = rulesSupported;
    if (rules != null) {
      final combined = OwnerRules.combine(rules);
      fields['rules'] = combined.text;
      fields['rulesCut'] = combined.truncated;
      fields['memoryRules'] = shared.memoryRules(
        rules.where((f) => f.name == 'memory.md').firstOrNull?.text ?? '',
      );
      fields['rulesAt'] = combined.updatedAt;
      fields['rulesLoaded'] = now;
      fields.remove('rulesErr');
    } else if (rulesError != null) {
      fields['rulesErr'] = rulesError;
    }
    if (active != await scope()) throw StateError('Kết nối Hub đã thay đổi.');
    await prefs.setString(key, jsonEncode(fields));
    return load(reload: true);
  }

  Future<void> forgetScope(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ai_remote_$scope');
  }

  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      _primaryModelKey,
      _fallbackModelKey,
      _systemPromptKey,
      _quickChipsKey,
      _memoryCoreKey,
      _lastSyncedAtKey,
    ]) {
      await prefs.remove(key);
      await prefs.remove('owner_$key');
    }
    await forgetScope(await scope());
  }

  static String? _trimOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String _nonEmptyOrDefault(String? value, String fallback) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return fallback;
    }
    return trimmed;
  }
}
