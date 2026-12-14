import '../ai_brain/ai_config.dart';
import '../drive_hub/drive_hub_service.dart';

/// Tải cấu hình, bộ nhớ chung và bộ quy tắc từ Drive Hub rồi lưu vào bộ đệm.
///
/// Dùng chung cho nút đồng bộ ở app chính và lần tải lại tự động (30 phút)
/// trong lúc chat.
class DriveConfigSync {
  DriveConfigSync({required this.service, required this.store});

  final DriveHubService service;
  final AiConfigStore store;

  Future<({AiConfig? config, String? error})> run() async {
    final scope = await store.scope();
    final fetched = await service.fetchConfig();
    if (!fetched.ok) {
      return (
        config: null,
        error: fetched.error ?? fetched.message ?? 'lỗi kết nối',
      );
    }
    final merged = await store.mergeAndSaveRemote(
      expectedScope: scope,
      primaryModel: fetched.primaryModel,
      fallbackModel: fetched.fallbackModel,
      systemPrompt: fetched.systemPrompt,
      quickChips: fetched.quickChips,
      memoryCore: fetched.memoryCore,
      rules: fetched.rules,
      rulesError: fetched.rulesError,
      rulesSupported: fetched.rulesSupported,
    );
    return (config: merged, error: null);
  }
}

/// Gọi [refresh] khi bộ quy tắc cũ hơn [maxAge], tối đa mỗi [minGap] một lần.
class StaleConfigRefresher {
  StaleConfigRefresher(
    this.refresh, {
    this.maxAge = const Duration(minutes: 30),
    this.minGap = const Duration(minutes: 5),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<void> Function() refresh;
  final Duration maxAge;
  final Duration minGap;
  final DateTime Function() _clock;
  DateTime? _lastAttempt;
  bool _running = false;

  /// Trả về true nếu đã bắt đầu một lần tải lại.
  bool maybeRefresh(int? lastSyncedAtMs) {
    final now = _clock();
    if (_running) return false;
    if (lastSyncedAtMs != null &&
        now.millisecondsSinceEpoch - lastSyncedAtMs < maxAge.inMilliseconds) {
      return false;
    }
    final last = _lastAttempt;
    if (last != null && now.difference(last) < minGap) return false;
    _lastAttempt = now;
    _running = true;
    refresh().catchError((_) {}).whenComplete(() => _running = false);
    return true;
  }
}
