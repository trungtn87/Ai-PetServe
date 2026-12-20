import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the Claude API key used only when Gemini fails.
abstract interface class ClaudeKeyStorage {
  Future<String?> readClaudeKey();

  Future<void> saveClaudeKey(String apiKey);

  Future<void> deleteClaudeKey();
}

/// [ClaudeKeyStorage] backed by Android Keystore, separate from the Gemini key.
class FlutterClaudeKeyStorage implements ClaudeKeyStorage {
  const FlutterClaudeKeyStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyName = 'claude_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readClaudeKey() async {
    final value = (await _storage.read(key: _keyName))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  @override
  Future<void> saveClaudeKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteClaudeKey();
      return;
    }
    await _storage.write(key: _keyName, value: trimmed);
  }

  @override
  Future<void> deleteClaudeKey() => _storage.delete(key: _keyName);
}

/// Owner's choices for the Claude fallback. Kept on the phone only; Drive Hub
/// never changes them.
class ClaudeFallbackSettings {
  const ClaudeFallbackSettings({
    this.enabled = false,
    this.model = defaultModel,
    this.dailyCap = defaultDailyCap,
  });

  static const String defaultModel = 'claude-haiku-5-5';
  static const int defaultDailyCap = 30;

  /// Turned on by the Owner with "Dùng Claude khi Gemini lỗi".
  final bool enabled;
  final String model;

  /// Maximum Claude calls per local day. 0 blocks Claude entirely.
  final int dailyCap;

  ClaudeFallbackSettings copyWith({
    bool? enabled,
    String? model,
    int? dailyCap,
  }) => ClaudeFallbackSettings(
    enabled: enabled ?? this.enabled,
    model: model ?? this.model,
    dailyCap: dailyCap ?? this.dailyCap,
  );
}

/// Persists [ClaudeFallbackSettings], the daily Claude counter and the Gemini
/// pause after repeated 429s. SharedPreferences is reloaded on every read so
/// the app and overlay engines see the same values.
class ClaudeFallbackStore {
  const ClaudeFallbackStore({this._clock});

  final DateTime Function()? _clock;

  static const String _enabledKey = 'claude_fallback_enabled';
  static const String _modelKey = 'claude_fallback_model';
  static const String _capKey = 'claude_fallback_daily_cap';
  static const String _usageKey = 'claude_fallback_usage';
  static const String _cooldownKey = 'gemini_cooldown_until_ms';

  /// How long Gemini is skipped after every Gemini model answered 429.
  static const Duration geminiCooldown = Duration(minutes: 10);

  DateTime _now() => (_clock ?? DateTime.now)();

  Future<SharedPreferences> _prefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs;
  }

  Future<ClaudeFallbackSettings> load() async {
    final prefs = await _prefs();
    final model = prefs.getString(_modelKey)?.trim();
    final cap = prefs.getInt(_capKey);
    return ClaudeFallbackSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      model: model == null || model.isEmpty
          ? ClaudeFallbackSettings.defaultModel
          : model,
      dailyCap: cap == null || cap < 0
          ? ClaudeFallbackSettings.defaultDailyCap
          : cap,
    );
  }

  Future<void> save(ClaudeFallbackSettings settings) async {
    final prefs = await _prefs();
    await prefs.setBool(_enabledKey, settings.enabled);
    await prefs.setString(_modelKey, settings.model.trim());
    await prefs.setInt(_capKey, settings.dailyCap < 0 ? 0 : settings.dailyCap);
  }

  String _today() {
    final now = _now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  int _usage(SharedPreferences prefs, String day) {
    final raw = prefs.getString(_usageKey);
    if (raw == null) {
      // Keep today's usage across an upgrade from the two-key counter.
      return prefs.getString('claude_fallback_usage_day') == day
          ? prefs.getInt('claude_fallback_usage_count') ?? 0
          : 0;
    }
    try {
      if (jsonDecode(raw) case {'day': String savedDay, 'count': int count}) {
        return savedDay == day && count > 0 ? count : 0;
      }
    } on FormatException {
      // An unreadable preference must not break Gemini replies.
    }
    return 0;
  }

  Future<int> usedToday() async => _usage(await _prefs(), _today());

  // Write the date and count together so neither engine reads a half-reset day.
  Future<void> _saveUsage(
    SharedPreferences prefs,
    String day,
    int count,
  ) async {
    await prefs.setString(_usageKey, jsonEncode({'day': day, 'count': count}));
  }

  Future<String> recordClaudeCall() async {
    final prefs = await _prefs();
    final today = _today();
    await _saveUsage(prefs, today, _usage(prefs, today) + 1);
    return today;
  }

  Future<void> refundClaudeCall(String callDay) async {
    final prefs = await _prefs();
    if (callDay != _today()) return;
    final count = _usage(prefs, callDay);
    if (count > 0) await _saveUsage(prefs, callDay, count - 1);
  }

  Future<bool> geminiCoolingDown() async {
    final prefs = await _prefs();
    final until = prefs.getInt(_cooldownKey) ?? 0;
    return _now().millisecondsSinceEpoch < until;
  }

  Future<void> startGeminiCooldown() async {
    final prefs = await _prefs();
    await prefs.setInt(
      _cooldownKey,
      _now().add(geminiCooldown).millisecondsSinceEpoch,
    );
  }

  Future<void> clearGeminiCooldown() async {
    final prefs = await _prefs();
    await prefs.remove(_cooldownKey);
  }
}
