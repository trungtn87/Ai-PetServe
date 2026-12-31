import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/storage/drive_hub_storage.dart';
import '../ai_brain/ai_config.dart';
import '../google_drive/drive_api_client.dart';
import '../google_drive/google_auth.dart';
import '../google_drive/google_drive_backend.dart';
import '../rules/owner_rules.dart';

/// Structured outcome returned by [DriveHubService].
class DriveHubResult {
  const DriveHubResult({
    required this.ok,
    this.message,
    this.error,
    this.statusCode,
    this.chatIssue,
  });

  final bool ok;
  final String? message;
  final String? error;
  final int? statusCode;
  final ChatFileProblem? chatIssue;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'ok': ok,
      if (message != null) 'message': message,
      if (error != null) 'error': error,
      if (statusCode != null) 'statusCode': statusCode,
    };
  }
}

/// Structured config + shared `AI_Memory_Core` fetched from Google Drive Hub.
class DriveHubConfigFetchResult {
  const DriveHubConfigFetchResult({
    required this.ok,
    this.supportsRetry = false,
    this.primaryModel,
    this.fallbackModel,
    this.systemPrompt,
    this.quickChips,
    this.memoryCore,
    this.rules,
    this.rulesError,
    this.rulesSupported = false,
    this.message,
    this.error,
    this.statusCode,
  });

  final bool ok;
  final bool supportsRetry;
  final String? primaryModel;
  final String? fallbackModel;
  final String? systemPrompt;
  final List<String>? quickChips;
  final String? memoryCore;

  /// Các tệp trong `PetServe Z/rules` (M1). Null khi Apps Script chưa đọc được.
  final List<OwnerRuleFile>? rules;
  final String? rulesError;

  /// False khi Apps Script còn bản cũ, chưa biết đọc thư mục quy tắc.
  final bool rulesSupported;
  final String? message;
  final String? error;
  final int? statusCode;
}

/// Client for pushing tasks & memories to Google Drive Hub (Apps Script Web App).
class DriveHubService {
  DriveHubService({
    required this.configLoader,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
    this.onTaskAdded,
    this.checkCapabilities = false,
    this.google,
    this.legacyMemory,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  factory DriveHubService.withStorage({
    required DriveHubStorage storage,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 15),
    Future<void> Function(
      String title,
      String ai,
      String requestId,
      String scope,
    )?
    onTaskAdded,
    GoogleDriveBackend? google,
    Future<bool> Function()? legacyMemory,
  }) {
    return DriveHubService(
      configLoader: storage.readConfig,
      httpClient: httpClient,
      timeout: timeout,
      onTaskAdded: onTaskAdded,
      checkCapabilities: true,
      google: google,
      legacyMemory: legacyMemory,
    );
  }

  static const List<String> supportedAiTargets = <String>[
    '@gemini',
    '@claude',
    '@chatgpt',
  ];
  static const int _maxRedirects = 5;

  final Future<DriveHubConfig> Function() configLoader;

  /// Google Drive gọi thẳng (G1). Khi đã đăng nhập, quy tắc và nhật ký chat
  /// đi qua đây thay vì Apps Script.
  final GoogleDriveBackend? google;

  /// Còn cần đọc trang MemoryCore cũ không. Null là còn.
  final Future<bool> Function()? legacyMemory;
  final http.Client _httpClient;
  final bool checkCapabilities;
  DriveHubConfig? _probedConnection;
  DriveHubConfig? _retryConnection;
  final bool _ownsClient;
  final Duration timeout;
  final Future<void> Function(
    String title,
    String ai,
    String requestId,
    String scope,
  )?
  onTaskAdded;

  /// Normalizes AI target tag to one of `@gemini`, `@claude`, `@chatgpt`.
  static String normalizeAiTarget(String? raw) {
    final trimmed = raw?.trim().toLowerCase() ?? '';
    if (trimmed.isEmpty) return '@gemini';
    final normalized = trimmed.startsWith('@') ? trimmed : '@$trimmed';
    if (supportedAiTargets.contains(normalized)) {
      return normalized;
    }
    return '@gemini';
  }

  Future<bool> isConfigured() async {
    final config = await configLoader();
    return config.isConfigured || await usesGoogle();
  }

  /// True khi đã đăng nhập Google Drive trong app (G1).
  Future<bool> usesGoogle() async {
    try {
      return await google?.isSignedIn() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Chạy [operation] trên Google Drive và đổi lỗi thành [DriveHubResult].
  static Future<DriveHubResult> _googleResult(
    Future<String> Function() operation,
  ) async {
    try {
      return DriveHubResult(ok: true, message: await operation());
    } on GoogleAuthRequired catch (e) {
      return DriveHubResult(ok: false, error: e.message);
    } on DriveApiException catch (e) {
      return DriveHubResult(
        ok: false,
        statusCode: e.statusCode,
        error: 'Google Drive: ${e.message}',
      );
    } on TimeoutException {
      return const DriveHubResult(
        ok: false,
        error: 'Quá thời gian chờ khi gọi Google Drive.',
      );
    } on SocketException catch (e) {
      return DriveHubResult(
        ok: false,
        error: 'Mất kết nối mạng (${e.message}).',
      );
    } on http.ClientException catch (e) {
      return DriveHubResult(
        ok: false,
        error: 'Lỗi kết nối HTTP (${e.message}).',
      );
    } on ChatFileProblem catch (e) {
      return DriveHubResult(ok: false, error: e.message, chatIssue: e);
    } on FormatException catch (e) {
      return DriveHubResult(ok: false, error: e.message);
    } catch (e) {
      return DriveHubResult(ok: false, error: 'Lỗi Google Drive: $e');
    }
  }

  /// Authenticated task read for the morning briefing; failures retain local cache.
  Future<List<Map<String, dynamic>>> fetchPriorityTasks() async {
    final config = await configLoader();
    if (config.google) {
      if (google == null) throw StateError('NOT_CONFIGURED');
      return google!.priorityTasks();
    }
    if (!config.isConfigured) throw StateError('NOT_CONFIGURED');
    final uri = Uri.parse(config.webhookUrl!);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException('Invalid Hub URL');
    }
    final response = await _postWithRedirects(
      uri: uri,
      encodedBody: jsonEncode({
        'token': config.secretToken,
        'action': 'get_tasks',
      }),
    ).timeout(timeout);
    if (response.statusCode != 200) {
      throw StateError('TASK_HTTP_${response.statusCode}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['ok'] != true || data['tasks'] is! List) {
      throw StateError('TASK_READ_FAILED');
    }
    return (data['tasks'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// Pushes a task to `AI_Task_Queue` via Apps Script `action: add_task`.
  Future<DriveHubResult> addTask({
    required String content,
    String ai = '@gemini',
    String? requestId,
    DriveHubConfig? expected,
    Future<bool> Function()? current,
  }) async {
    final trimmedContent = content.trim();
    if (trimmedContent.isEmpty) {
      return const DriveHubResult(
        ok: false,
        error: 'Nội dung task không được để trống.',
      );
    }

    final connection = expected ?? await configLoader();
    final id = requestId ?? DriveHubConfig.newId();
    final result = connection.google
        ? await _viaGoogle(connection, current, () async {
            await google!.addTask(
              content: trimmedContent,
              ai: normalizeAiTarget(ai),
              requestId: id,
            );
            return 'Đã thêm việc vào Google Sheet.';
          })
        : await _sendAction(
            <String, dynamic>{
              'requestId': id,
              'action': 'add_task',
              'ai': normalizeAiTarget(ai),
              'content': trimmedContent,
            },
            connection,
            current,
          );
    if (result.ok && onTaskAdded != null) {
      try {
        await onTaskAdded!(
          trimmedContent,
          normalizeAiTarget(ai),
          id,
          connection.cacheScope,
        );
      } catch (_) {
        /* Remote write succeeded; do not invite a duplicate task. */
      }
    }
    return result;
  }

  /// Saves a long-term memory entry via Apps Script `action: add_memory`.
  Future<DriveHubResult> addMemory({
    required String content,
    String? requestId,
    DriveHubConfig? expected,
    Future<bool> Function()? current,
  }) async {
    final trimmedContent = content.trim();
    if (trimmedContent.isEmpty) {
      return const DriveHubResult(
        ok: false,
        error: 'Nội dung bộ nhớ không được để trống.',
      );
    }

    final connection = expected ?? await configLoader();
    final id = requestId ?? DriveHubConfig.newId();
    if (connection.google) {
      return _viaGoogle(connection, current, () async {
        await google!.addMemory(content: trimmedContent, requestId: id);
        return 'Đã lưu ghi nhớ vào Google Sheet.';
      });
    }
    return _sendAction(
      <String, dynamic>{
        'requestId': id,
        'action': 'add_memory',
        'content': trimmedContent,
      },
      connection,
      current,
    );
  }

  /// Ghi lên Google khi kết nối [connection] vẫn còn hiệu lực.
  Future<DriveHubResult> _viaGoogle(
    DriveHubConfig connection,
    Future<bool> Function()? current,
    Future<String> Function() operation,
  ) async {
    if (google == null) {
      return const DriveHubResult(ok: false, error: 'NOT_CONFIGURED');
    }
    if (!connection.matches(await configLoader()) ||
        (current != null && !await current())) {
      return const DriveHubResult(ok: false, error: 'Yêu cầu đã hết hiệu lực.');
    }
    return _googleResult(operation);
  }

  /// Unlike ordinary requests, a chat pass must not fall back to a different
  /// destination on a failed account read.
  Future<DriveHubConfig> chatConnection() async {
    final scope = (await google?.storage.read())?.cacheScope;
    return scope == null ? configLoader() : DriveHubConfig.google(scope);
  }

  Future<DriveHubResult> _chatOnGoogle(
    DriveHubConfig config,
    Future<String> Function(GoogleDriveBackend) operation,
  ) => _googleResult(() async {
    final backend = google;
    final account = await backend?.storage.read();
    if (backend == null ||
        account == null ||
        account.cacheScope != config.cacheScope) {
      throw const GoogleAuthRequired('Tài khoản đồng bộ chat đã thay đổi.');
    }
    return backend.api.forChatAccount(account.email!, () => operation(backend));
  });

  /// Ghi một lô tin chat (tối đa 50) vào PetServe Z/chats.
  Future<DriveHubResult> appendChat({
    DriveHubConfig? connection,
    required List<Map<String, dynamic>> entries,
    Future<bool> Function(String session)? canWrite,
    String? requestId,
  }) async {
    if (entries.isEmpty || entries.length > 50) {
      return const DriveHubResult(
        ok: false,
        error: 'Mỗi lần gửi từ 1 đến 50 tin.',
      );
    }
    final config = connection ?? await chatConnection();
    if (config.google) {
      return _chatOnGoogle(config, (backend) async {
        final result = await backend.appendChat(entries, canWrite: canWrite);
        return 'Đã lưu ${result.stored} tin lên Google Drive.';
      });
    }
    return _sendAction(
      <String, dynamic>{
        'requestId': requestId ?? DriveHubConfig.newId(),
        'action': 'append_chat',
        'device': 'phone',
        'entries': entries,
      },
      config,
      null,
    );
  }

  /// Xóa mọi dòng của một phiên chat trong các ngày [days] trên Drive (M2).
  Future<DriveHubResult> deleteChatSession({
    DriveHubConfig? connection,
    required String session,
    required List<String> days,
    Future<void> Function()? beforeTrash,
    String? requestId,
  }) async {
    if (days.isEmpty) {
      return const DriveHubResult(
        ok: true,
        message: 'Không có ngày nào cần xóa.',
      );
    }
    final config = connection ?? await chatConnection();
    if (config.google) {
      return _chatOnGoogle(config, (backend) async {
        final removed = await backend.deleteChatSession(
          session,
          days: days,
          beforeTrash: beforeTrash,
        );
        return 'Đã chuyển $removed tệp chat vào thùng rác Drive.';
      });
    }
    return _sendAction(
      <String, dynamic>{
        'requestId': requestId ?? DriveHubConfig.newId(),
        'action': 'delete_chat_session',
        'device': 'phone',
        'session': session,
        'days': days,
      },
      config,
      null,
    );
  }

  /// True khi lỗi cho thấy Apps Script còn bản cũ, chưa có action mới.
  static bool isOldScriptError(DriveHubResult result) =>
      !result.ok &&
      ((result.error ?? '').contains('Action không được hỗ trợ') ||
          (result.message ?? '').contains('Action không được hỗ trợ'));

  /// Tải cấu hình AI, ghi nhớ chung và bộ quy tắc.
  ///
  /// Đã đăng nhập Google: quy tắc đọc từ thư mục `rules`, cấu hình và ghi nhớ
  /// đọc từ Google Sheet (G2). Chưa đăng nhập: gọi Apps Script `get_config`.
  Future<DriveHubConfigFetchResult> fetchConfig() async {
    if (!await usesGoogle()) return _fetchHubConfig();
    final rulesFuture = google!.readRules().then(
      (value) => value,
      onError: (Object e) => (
        rules: null,
        error: e is GoogleAuthRequired
            ? e.message
            : 'Chưa đọc được quy tắc trên Google Drive: $e',
      ),
    );
    ({Map<String, String> config, List<String>? memories})? sheet;
    String? sheetError;
    try {
      sheet = await google!.readSheetConfig(
        withMemories: await legacyMemory?.call() ?? true,
      );
    } on GoogleAuthRequired catch (e) {
      sheetError = e.message;
    } on DriveApiException catch (e) {
      sheetError = 'Chưa đọc được Google Sheet: ${e.message}';
    } catch (e) {
      sheetError = 'Chưa đọc được Google Sheet: $e';
    }
    final drive = await rulesFuture;
    if (sheet == null && drive.rules == null) {
      return DriveHubConfigFetchResult(
        ok: false,
        error: sheetError ?? drive.error,
      );
    }
    final config = sheet?.config ?? const <String, String>{};
    final chips = AiConfig.parseQuickChips(config['quickChips']);
    final problems = <String>[?sheetError, ?drive.error];
    return DriveHubConfigFetchResult(
      ok: true,
      supportsRetry: true,
      primaryModel: _nonEmptyString(config['primaryModel']),
      fallbackModel: _nonEmptyString(config['fallbackModel']),
      systemPrompt: _nonEmptyString(config['systemPrompt']),
      quickChips: chips.isNotEmpty ? chips : null,
      memoryCore: sheet?.memories?.join('\n'),
      rules: drive.rules,
      rulesError: drive.error,
      rulesSupported: true,
      message: problems.isEmpty
          ? 'Đã đồng bộ cấu hình và bộ quy tắc từ Google Drive.'
          : 'Đã đồng bộ một phần. ${problems.join(' ')}',
    );
  }

  /// Lấy toàn bộ dữ liệu cũ từ Apps Script (`export_all`) một lần để chép
  /// sang thư mục Google Drive mới.
  ///
  /// [legacy] là địa chỉ và mã bí mật của Apps Script cũ.
  Future<({Map<String, dynamic>? data, String? error})> exportAppsScript(
    DriveHubConfig legacy,
  ) async {
    final config = legacy;
    if (config.google || !config.isConfigured) {
      return (data: null, error: 'Chưa có địa chỉ Apps Script cũ trong app.');
    }
    final uri = Uri.tryParse(config.webhookUrl!.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return (data: null, error: 'Webhook URL không hợp lệ.');
    }
    try {
      final response = await _postWithRedirects(
        uri: uri,
        encodedBody: jsonEncode(<String, dynamic>{
          'token': config.secretToken!.trim(),
          'action': 'export_all',
        }),
      ).timeout(const Duration(minutes: 6));
      final text = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
      if (text.startsWith('<')) {
        return (data: null, error: 'Apps Script trả về HTML thay vì dữ liệu.');
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return (data: null, error: 'Phản hồi không đúng định dạng.');
      }
      if (decoded['ok'] != true) {
        final error = decoded['error']?.toString() ?? 'Apps Script báo lỗi.';
        return (
          data: null,
          error: error.contains('Action không được hỗ trợ')
              ? 'Cần dán Code.gs mới (có export_all) và Deploy bản mới trước.'
              : error,
        );
      }
      return (data: decoded, error: null);
    } on TimeoutException {
      return (data: null, error: 'Apps Script chạy quá 6 phút.');
    } catch (e) {
      return (data: null, error: 'Không đọc được dữ liệu cũ: $e');
    }
  }

  Future<DriveHubConfigFetchResult> _fetchHubConfig() async {
    final config = await configLoader();
    if (config.google || !config.isConfigured) {
      return const DriveHubConfigFetchResult(
        ok: false,
        error: 'NOT_CONFIGURED',
        message: 'Chưa cấu hình Apps Script Webhook URL hoặc Secret Token cho Google Drive Hub.',
      );
    }

    final uri = Uri.tryParse(config.webhookUrl!.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return const DriveHubConfigFetchResult(
        ok: false,
        error: 'Webhook URL không hợp lệ.',
      );
    }

    final payload = jsonEncode(<String, dynamic>{
      'token': config.secretToken!.trim(),
      'action': 'get_config',
    });

    try {
      final response = await _postWithRedirects(uri: uri, encodedBody: payload);
      final parsed = _parseConfigResponse(response);
      if (!config.matches(await configLoader())) {
        return const DriveHubConfigFetchResult(
          ok: false,
          error: 'Hub đã thay đổi.',
        );
      }
      _probedConnection = config;
      _retryConnection = parsed.supportsRetry ? config : null;
      return parsed;
    } on TimeoutException {
      return const DriveHubConfigFetchResult(
        ok: false,
        error: 'Quá thời gian chờ 15 giây khi đồng bộ từ Google Drive Hub.',
      );
    } on SocketException catch (e) {
      return DriveHubConfigFetchResult(
        ok: false,
        error: 'Mất kết nối mạng (${e.message}).',
      );
    } on http.ClientException catch (e) {
      return DriveHubConfigFetchResult(
        ok: false,
        error: 'Lỗi kết nối HTTP (${e.message}).',
      );
    } catch (e) {
      return DriveHubConfigFetchResult(
        ok: false,
        error: 'Lỗi không xác định: $e',
      );
    }
  }

  DriveHubConfigFetchResult _parseConfigResponse(http.Response response) {
    final decodedBody = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .trim();

    if (decodedBody.startsWith('<')) {
      return DriveHubConfigFetchResult(
        ok: false,
        statusCode: response.statusCode,
        error: 'Webhook trả về HTML (kiểm tra quyền truy cập "Anyone" của Apps Script Web App).',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final parsedError = _tryExtractError(decodedBody);
      return DriveHubConfigFetchResult(
        ok: false,
        statusCode: response.statusCode,
        error: parsedError ?? 'HTTP ${response.statusCode}',
      );
    }

    try {
      final decoded = jsonDecode(decodedBody);
      if (decoded is! Map) {
        return DriveHubConfigFetchResult(
          ok: false,
          statusCode: response.statusCode,
          error: 'Phản hồi từ Webhook không đúng định dạng.',
        );
      }

      final okValue = decoded['ok'];
      final statusValue = decoded['status']?.toString().toLowerCase();
      final isOk = okValue is bool
          ? okValue
          : (statusValue == 'ok' || statusValue == 'success');

      final message = decoded['message']?.toString();
      final error = decoded['error']?.toString();

      if (!isOk) {
        return DriveHubConfigFetchResult(
          ok: false,
          statusCode: response.statusCode,
          error: error ?? message ?? 'Apps Script báo đồng bộ thất bại.',
        );
      }

      final rawCfg = decoded['config'];
      final cfg = rawCfg is Map ? rawCfg : const <String, dynamic>{};
      final parsedChips = AiConfig.parseQuickChips(
        cfg['quickChips'] ?? cfg['quick_chips'],
      );

      return DriveHubConfigFetchResult(
        ok: true,
        statusCode: response.statusCode,
        supportsRetry: decoded['requestIdSupported'] == true,
        primaryModel: _nonEmptyString(
          cfg['primaryModel'] ?? cfg['primary_model'],
        ),
        fallbackModel: _nonEmptyString(
          cfg['fallbackModel'] ?? cfg['fallback_model'],
        ),
        systemPrompt: _nonEmptyString(
          cfg['systemPrompt'] ?? cfg['system_prompt'],
        ),
        quickChips: parsedChips.isNotEmpty ? parsedChips : null,
        memoryCore: _memoryString(decoded, cfg),
        rules: OwnerRules.parse(decoded['rules']),
        rulesError: _nonEmptyString(decoded['rulesError']),
        rulesSupported: decoded.containsKey('rules'),
        message: message ?? 'Đồng bộ cấu hình & bộ nhớ từ Drive thành công.',
      );
    } catch (_) {
      return DriveHubConfigFetchResult(
        ok: false,
        statusCode: response.statusCode,
        error: 'Phản hồi không phải JSON hợp lệ.',
      );
    }
  }

  static String? _memoryString(Map decoded, Map config) {
    for (final source in [decoded, config]) {
      for (final key in ['memoryCore', 'memory_core']) {
        if (source.containsKey(key)) {
          final value = source[key];
          return value is String ? value.trim() : null;
        }
      }
    }
    return null;
  }

  static String? _nonEmptyString(Object? value) {
    final trimmed = value?.toString().trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  Future<DriveHubResult> _sendAction(
    Map<String, dynamic> fields,
    DriveHubConfig config,
    Future<bool> Function()? current,
  ) async {
    if (config.google || !config.isConfigured) {
      return const DriveHubResult(
        ok: false,
        error: 'NOT_CONFIGURED',
        message: 'Chưa cấu hình Apps Script Webhook URL hoặc Secret Token cho Google Drive Hub.',
      );
    }

    final uri = Uri.tryParse(config.webhookUrl!.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return const DriveHubResult(
        ok: false,
        error: 'Webhook URL không hợp lệ.',
      );
    }

    final payload = jsonEncode(<String, dynamic>{
      'token': config.secretToken!.trim(),
      ...fields,
    });

    try {
      Future<bool> valid() async =>
          config.matches(await configLoader()) &&
          (current == null || await current());
      if (checkCapabilities && _probedConnection?.matches(config) != true) {
        if (!await valid()) {
          return const DriveHubResult(ok: false, error: 'Kết nối đã thay đổi.');
        }
        final response = await _postWithRedirects(
          uri: uri,
          encodedBody: jsonEncode({
            'token': config.secretToken,
            'action': 'get_capabilities',
          }),
          current: valid,
        );
        final parsed = _parseConfigResponse(response);
        _probedConnection = config;
        _retryConnection = parsed.supportsRetry ? config : null;
      }
      final retry = _retryConnection?.matches(config) == true;
      for (var attempt = 0; ; attempt++) {
        if (!config.matches(await configLoader()) ||
            (current != null && !await current())) {
          return const DriveHubResult(
            ok: false,
            error: 'Yêu cầu đã hết hiệu lực.',
          );
        }
        try {
          final response = await _postWithRedirects(
            uri: uri,
            encodedBody: payload,
            current: valid,
          );
          if (retry &&
              attempt == 0 &&
              (response.statusCode >= 500 || response.body.trim().isEmpty)) {
            continue;
          }
          final result = _parseResponse(response);
          if (retry &&
              result.ok &&
              (jsonDecode(response.body) as Map)['requestId'] !=
                  fields['requestId']) {
            return const DriveHubResult(
              ok: false,
              error: 'Hub chưa xác nhận đúng mã yêu cầu.',
            );
          }
          return result;
        } catch (error) {
          if (retry &&
              attempt == 0 &&
              (error is TimeoutException ||
                  error is SocketException ||
                  error is http.ClientException)) {
            continue;
          }
          rethrow;
        }
      }
    } on TimeoutException {
      return const DriveHubResult(
        ok: false,
        error: 'Quá thời gian chờ 15 giây khi kết nối Google Drive Hub.',
      );
    } on SocketException catch (e) {
      return DriveHubResult(
        ok: false,
        error: 'Mất kết nối mạng (${e.message}).',
      );
    } on http.ClientException catch (e) {
      return DriveHubResult(
        ok: false,
        error: 'Lỗi kết nối HTTP (${e.message}).',
      );
    } catch (e) {
      return DriveHubResult(ok: false, error: 'Lỗi không xác định: $e');
    }
  }

  Future<http.Response> _postWithRedirects({
    required Uri uri,
    required String encodedBody,
    Future<bool> Function()? current,
  }) async {
    var currentUri = uri;
    var method = 'POST';
    String? body = encodedBody;
    var response = await _sendNoRedirect(
      method: method,
      uri: currentUri,
      encodedBody: body,
    );
    for (var hop = 0; hop < _maxRedirects; hop++) {
      final code = response.statusCode;
      if (![301, 302, 303, 307, 308].contains(code)) break;
      final location = response.headers['location'];
      if (location == null || location.trim().isEmpty) break;
      final nextUri = currentUri.resolve(location.trim());
      if (nextUri.scheme != 'https' ||
          nextUri.host.isEmpty ||
          nextUri.userInfo.isNotEmpty) {
        throw const FormatException('Redirect HTTPS invalid');
      }
      if (code == 307 || code == 308) {
        if (nextUri.origin != currentUri.origin) {
          throw const FormatException('Cross-origin redirect blocked');
        }
      } else {
        method = 'GET';
        body = null;
      }
      if (method == 'POST' && current != null && !await current()) {
        throw StateError('Yêu cầu đã hết hiệu lực.');
      }
      currentUri = nextUri;
      response = await _sendNoRedirect(
        method: method,
        uri: currentUri,
        encodedBody: body,
      );
    }

    return response;
  }

  Future<http.Response> _sendNoRedirect({
    required String method,
    required Uri uri,
    String? encodedBody,
  }) async {
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (encodedBody != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = encodedBody;
    }
    final streamed = await _httpClient.send(request).timeout(timeout);
    return http.Response.fromStream(streamed).timeout(timeout);
  }

  DriveHubResult _parseResponse(http.Response response) {
    final decodedBody = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .trim();

    if (decodedBody.startsWith('<')) {
      return DriveHubResult(
        ok: false,
        statusCode: response.statusCode,
        error: 'Webhook trả về HTML (kiểm tra quyền truy cập "Anyone" của Apps Script Web App).',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final parsedError = _tryExtractError(decodedBody);
      return DriveHubResult(
        ok: false,
        statusCode: response.statusCode,
        error: parsedError ?? 'HTTP ${response.statusCode}',
      );
    }

    if (decodedBody.isEmpty) {
      return DriveHubResult(
        ok: false,
        statusCode: response.statusCode,
        error: 'Hub chưa xác nhận kết quả ghi.',
      );
    }

    try {
      final decoded = jsonDecode(decodedBody);
      if (decoded is Map) {
        final okValue = decoded['ok'];
        final statusValue = decoded['status']?.toString().toLowerCase();
        final isOk = okValue is bool
            ? okValue
            : (statusValue == 'ok' || statusValue == 'success');

        final message = decoded['message']?.toString();
        final error = decoded['error']?.toString();
        if (isOk) {
          return DriveHubResult(
            ok: true,
            statusCode: response.statusCode,
            message: message ?? 'Đã lưu thành công lên Google Drive Hub.',
          );
        }
        return DriveHubResult(
          ok: false,
          statusCode: response.statusCode,
          error: error ?? message ?? 'Apps Script báo thất bại.',
        );
      }
    } catch (_) {
      return DriveHubResult(
        ok: false,
        statusCode: response.statusCode,
        error: 'Phản hồi không phải JSON hợp lệ.',
      );
    }

    return DriveHubResult(
      ok: false,
      statusCode: response.statusCode,
      error: 'Phản hồi từ Webhook không đúng định dạng.',
    );
  }

  static String? _tryExtractError(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return (decoded['error'] ?? decoded['message'])?.toString();
      }
    } catch (_) {}
    return null;
  }

  void dispose() {
    google?.api.dispose();
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
