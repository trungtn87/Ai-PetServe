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
  const AiConfigStore();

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

    final primary = _nonEmptyOrDefault(
      prefs.getString(_primaryModelKey),
      AiConfig.defaultPrimaryModel,
    );
    final fallback = _nonEmptyOrDefault(
      prefs.getString(_fallbackModelKey),
      AiConfig.defaultFallbackModel,
    );
    final prompt = _nonEmptyOrDefault(
      prefs.getString(_systemPromptKey),
      AiConfig.defaultSystemPrompt,
    );

    final storedChips = prefs.getStringList(_quickChipsKey);
    final cleanedChips = (storedChips ?? const <String>[])
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    final quickChips = cleanedChips.isNotEmpty
        ? cleanedChips
        : AiConfig.defaultQuickChips;

    final memoryCore = (prefs.getString(_memoryCoreKey) ?? '').trim();
    final lastSyncedAt = prefs.getInt(_lastSyncedAtKey);

    return AiConfig(
      primaryModel: primary,
      fallbackModel: fallback,
      systemPrompt: prompt,
      quickChips: quickChips,
      memoryCore: memoryCore,
      lastSyncedAt: lastSyncedAt,
    );
  }

  Future<void> save(AiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _primaryModelKey,
      _nonEmptyOrDefault(config.primaryModel, AiConfig.defaultPrimaryModel),
    );
    await prefs.setString(
      _fallbackModelKey,
      _nonEmptyOrDefault(config.fallbackModel, AiConfig.defaultFallbackModel),
    );
    await prefs.setString(
      _systemPromptKey,
      _nonEmptyOrDefault(config.systemPrompt, AiConfig.defaultSystemPrompt),
    );

    final cleanedChips = config.quickChips
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    await prefs.setStringList(
      _quickChipsKey,
      cleanedChips.isNotEmpty ? cleanedChips : AiConfig.defaultQuickChips,
    );

    await prefs.setString(_memoryCoreKey, config.memoryCore.trim());

    if (config.lastSyncedAt != null) {
      await prefs.setInt(_lastSyncedAtKey, config.lastSyncedAt!);
    } else {
      await prefs.remove(_lastSyncedAtKey);
    }
  }

  /// Merges remote Drive fields into the current config, overwriting only non-empty values.
  Future<AiConfig> mergeAndSaveRemote({
    String? primaryModel,
    String? fallbackModel,
    String? systemPrompt,
    List<String>? quickChips,
    String? memoryCore,
    int? syncedAtMs,
  }) async {
    final current = await load();
    final nextPrimary = _trimOrNull(primaryModel);
    final nextFallback = _trimOrNull(fallbackModel);
    final nextPrompt = _trimOrNull(systemPrompt);
    final nextChips = (quickChips ?? const <String>[])
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    final nextMemory = memoryCore?.trim();

    final merged = current.copyWith(
      primaryModel: nextPrimary ?? current.primaryModel,
      fallbackModel: nextFallback ?? current.fallbackModel,
      systemPrompt: nextPrompt ?? current.systemPrompt,
      quickChips: nextChips.isNotEmpty ? nextChips : current.quickChips,
      memoryCore: nextMemory ?? current.memoryCore,
      lastSyncedAt: syncedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await save(merged);
    return merged;
  }

  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_primaryModelKey);
    await prefs.remove(_fallbackModelKey);
    await prefs.remove(_systemPromptKey);
    await prefs.remove(_quickChipsKey);
    await prefs.remove(_memoryCoreKey);
    await prefs.remove(_lastSyncedAtKey);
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
