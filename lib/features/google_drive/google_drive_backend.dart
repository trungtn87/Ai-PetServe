import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;

import '../../core/storage/google_drive_storage.dart';
import '../rules/owner_rules.dart';
import 'drive_api_client.dart';
import 'google_auth.dart';
import 'google_sheets_store.dart';

/// Safe to show in Chat history. Never include file contents or parser output.
class ChatFileProblem extends FormatException {
  const ChatFileProblem(super.message);
}

enum _WorkspacePart { sheet, rules, chats, all }

/// Thư mục, tệp quy tắc và nhật ký chat của PetServe Z trên Google Drive,
/// gọi thẳng Drive API bằng quyền `drive.file` (G1).
///
/// App chỉ thấy tệp do chính nó tạo, nên thư mục cũ do Apps Script tạo không
/// bị đụng tới.
class GoogleDriveBackend {
  GoogleDriveBackend({
    required this.storage,
    required this.api,
    GoogleSheetsStore? sheets,
  }) : sheets = sheets ?? GoogleSheetsStore(api);

  /// Bản dùng trên điện thoại: mã truy cập lấy từ Google Play Services.
  factory GoogleDriveBackend.forDevice({
    GoogleDriveStorage storage = const FlutterGoogleDriveStorage(),
  }) => GoogleDriveBackend(
    storage: storage,
    api: DriveApiClient(
      tokens: GoogleSignInTokenSource(),
      email: () async => (await storage.read()).email,
    ),
  );

  static const String folderName = 'PetServe Z';
  static const List<String> subfolders = <String>[
    'rules',
    'chats',
    'memory',
    'summaries',
  ];
  static const List<String> ruleFiles = <String>[
    'core.md',
    'phone.md',
    'desk.md',
    'memory.md',
  ];

  /// Giống mẫu trong Code.gs, để Z Desk và điện thoại thấy cùng nội dung.
  static const Map<String, String> ruleTemplates = <String, String>{
    'core.md':
        '<!--\nQuy tắc chung cho Z. Bạn tự sửa tệp này; Z đọc nó trước mỗi lượt trả lời trên điện thoại và trên máy tính.\n'
        'Z không tự sửa tệp này. Quy tắc ở đây không bỏ được bước xác nhận, báo thức hay việc giữ kín khóa và mật khẩu.\n'
        'Phần nằm giữa hai dấu chú thích này không được gửi cho AI.\n-->\n# Quy tắc chung\n\n- Trả lời bằng tiếng Việt, ngắn gọn.\n',
    'phone.md': '<!--\nQuy tắc riêng cho Mini Chat trên điện thoại. Viết mỗi quy tắc một dòng bắt đầu bằng dấu gạch.\n-->\n# Khi chat trên điện thoại\n',
    'desk.md': '<!--\nQuy tắc riêng khi Z Desk làm việc trên máy tính. Mọi lệnh ghi và lệnh tắt máy vẫn chờ bạn bấm Cho chạy.\n-->\n# Khi làm việc trên máy tính\n',
    'memory.md': '<!--\nĐiều Z được và không được tự nhớ. Viết mỗi điều một dòng bắt đầu bằng dấu gạch, tổng cộng dưới 1.000 ký tự.\nMật khẩu, số tiền và số đo sức khỏe thì Z không bao giờ tự nhớ, dù ở đây viết gì.\n-->\n# Ghi nhớ\n',
  };

  static final RegExp _chatId = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
  static final RegExp _chatDay = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static const String _sessionKey = 'petserveSession';

  final GoogleDriveStorage storage;
  final DriveApiClient api;

  /// Google Sheet "PetServe Z dữ liệu" cho việc, ghi nhớ và cấu hình AI (G2).
  final GoogleSheetsStore sheets;
  Future<void> _queue = Future<void>.value();

  /// Chạy lần lượt các thao tác ghi trong cùng isolate.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<bool> isSignedIn() async => (await storage.read()).signedIn;

  /// Hiện màn hình chọn tài khoản Google, xin quyền và tạo thư mục.
  Future<GoogleDriveAccount> signIn() async {
    await api.authorizeInteractively();
    final email = await api.accountEmail();
    if (email == null || email.isEmpty) {
      throw const DriveApiException(0, 'Google không trả về email tài khoản.');
    }
    final previous = await storage.read();
    final account = previous.email == email
        ? previous
        : GoogleDriveAccount(email: email);
    await storage.save(account);
    return ensureWorkspace();
  }

  /// Quên tài khoản trên máy. Tệp trên Drive giữ nguyên.
  Future<void> signOut() async {
    await api.forgetToken();
    await storage.clear();
  }

  /// Tạo (hoặc tìm lại) `PetServe Z` với 4 thư mục con, tệp quy tắc mẫu và
  /// Google Sheet dữ liệu.
  Future<GoogleDriveAccount> ensureWorkspace() => _serial(_ensureWorkspace);

  Future<GoogleDriveAccount> _ensureWorkspace([
    _WorkspacePart part = _WorkspacePart.all,
  ]) async {
    final account = await storage.read();
    if (!account.signedIn) throw StateError('Chưa đăng nhập Google.');
    // Khi đồng bộ thường xuyên, chỉ kiểm tra ID sắp dùng.
    if (account.hasWorkspace && account.sheetId != null) {
      final id = switch (part) {
        _WorkspacePart.sheet => account.sheetId,
        _WorkspacePart.rules => account.rulesId,
        _WorkspacePart.chats => account.chatsId,
        _WorkspacePart.all => null,
      };
      if (id != null && await api.exists(id)) return account;
    }
    final rootId =
        account.folderId != null && await api.exists(account.folderId!)
        ? account.folderId!
        : (await api.ensureFolder(folderName, 'root')).id;
    final ids = <String, String>{};
    if (rootId == account.folderId && account.hasWorkspace) {
      if (await api.exists(account.rulesId!)) ids['rules'] = account.rulesId!;
      if (await api.exists(account.chatsId!)) ids['chats'] = account.chatsId!;
      if (account.memoryId != null) ids['memory'] = account.memoryId!;
      if (account.summariesId != null) ids['summaries'] = account.summariesId!;
    }
    final seedRules = !ids.containsKey('rules');
    for (final name in subfolders) {
      ids[name] ??= (await api.ensureFolder(name, rootId)).id;
    }
    if (seedRules) {
      final existing = await api.children(ids['rules']!, folders: false);
      for (final name in ruleFiles) {
        if (existing.any((file) => file.name == name)) continue;
        await api.createText(
          name,
          ids['rules']!,
          ruleTemplates[name]!,
          mimeType: 'text/markdown',
        );
      }
    }
    final sheetId = await sheets.ensure(rootId, account.sheetId);
    // Không lưu lại tài khoản cũ nếu đã đăng xuất trong lúc tìm tệp.
    final current = await storage.read();
    if (current.email != account.email) {
      throw StateError('Tài khoản Google đã thay đổi.');
    }
    final ready = current.copyWith(
      folderId: rootId,
      rulesId: ids['rules'],
      chatsId: ids['chats'],
      memoryId: ids['memory'],
      summariesId: ids['summaries'],
      sheetId: sheetId,
    );
    await storage.save(ready);
    return ready;
  }

  // Đã ở trong _serial nên không xếp việc khởi tạo sau chính thao tác này.
  Future<T> _serialWithWorkspace<T>(
    _WorkspacePart part,
    Future<T> Function(GoogleDriveAccount account) operation,
  ) => _serial(() async => operation(await _ensureWorkspace(part)));

  /// Thêm việc vào trang `TaskQueue`. Trả về mã yêu cầu.
  Future<String> addTask({
    required String content,
    required String ai,
    required String requestId,
  }) => _serialWithWorkspace(_WorkspacePart.sheet, (account) {
    return sheets.addTask(
      account.sheetId!,
      content: content,
      ai: ai,
      requestId: requestId,
    );
  });

  /// Thêm ghi nhớ vào trang `MemoryCore`. Trả về mã yêu cầu.
  Future<String> addMemory({
    required String content,
    required String requestId,
  }) => _serialWithWorkspace(_WorkspacePart.sheet, (account) {
    return sheets.addMemory(
      account.sheetId!,
      content: content,
      requestId: requestId,
    );
  });

  /// Tối đa 5 việc hôm nay cho bản tin buổi sáng.
  Future<List<Map<String, dynamic>>> priorityTasks() => _serialWithWorkspace(
    _WorkspacePart.sheet,
    (account) => sheets.priorityTasks(account.sheetId!),
  );

  /// Cấu hình AI và các ghi nhớ đang bật trong Google Sheet.
  Future<({Map<String, String> config, List<String>? memories})>
  readSheetConfig({bool withMemories = true}) async {
    final account = await _serial(() => _ensureWorkspace(_WorkspacePart.sheet));
    return sheets.readConfig(account.sheetId!, withMemories: withMemories);
  }

  /// Đọc các tệp trong `rules`. Thiếu `core.md` thì báo lỗi để app giữ bản đã lưu.
  Future<({List<OwnerRuleFile>? rules, String? error})> readRules() async {
    try {
      final account = await _serial(
        () => _ensureWorkspace(_WorkspacePart.rules),
      );
      final files = await api.children(account.rulesId!, folders: false);
      final rules = <OwnerRuleFile>[];
      for (final name in ruleFiles) {
        final file = _newest(files.where((item) => item.name == name));
        if (file == null) continue;
        rules.add(
          OwnerRuleFile(
            name: name,
            text: await api.downloadText(file.id),
            updatedAt: file.modifiedTime?.millisecondsSinceEpoch,
          ),
        );
      }
      if (!rules.any((file) => file.name == 'core.md')) {
        return (
          rules: null,
          error: 'Không thấy rules/core.md do app tạo trên Drive. Z dùng bản quy tắc đã lưu trên máy.',
        );
      }
      return (rules: rules, error: null);
    } on DriveApiException catch (error) {
      return (
        rules: null,
        error: 'Chưa đọc được quy tắc trên Drive: ${error.message}',
      );
    }
  }

  static DriveFile? _newest(Iterable<DriveFile> files) {
    DriveFile? best;
    for (final file in files) {
      final at = file.modifiedTime;
      if (best == null ||
          (at != null &&
              (best.modifiedTime == null || at.isAfter(best.modifiedTime!)))) {
        best = file;
      }
    }
    return best;
  }

  /// Ghi các tin vào tệp của từng phiên `chats/yyyy-MM/<phiên>.jsonl`.
  ///
  /// Mỗi lần ghi đọc tệp cũ, bỏ tin trùng mã rồi ghi lại cả tệp. Trả về số tin mới.
  Future<({int stored, int skipped})> appendChat(
    List<Map<String, dynamic>> entries, {
    Future<bool> Function(String session)? canWrite,
  }) {
    final clean = <Map<String, dynamic>>[];
    for (final raw in entries) {
      final entry = cleanChatEntry(raw);
      if (entry == null) throw const FormatException('Tin chat không hợp lệ.');
      clean.add(entry);
    }
    return _serialWithWorkspace(
      _WorkspacePart.chats,
      (account) => _writeSessions(account, clean, canWrite: canWrite),
    );
  }

  Future<({int stored, int skipped})> _writeSessions(
    GoogleDriveAccount account,
    List<Map<String, dynamic>> entries, {
    Future<bool> Function(String session)? canWrite,
  }) async {
    final bySession = <String, List<Map<String, dynamic>>>{};
    for (final entry in entries) {
      (bySession[entry['session'] as String] ??= <Map<String, dynamic>>[]).add(
        entry,
      );
    }
    var stored = 0;
    var skipped = 0;
    final folders = <String, List<DriveFile>>{};
    for (final MapEntry(key: session, value: fresh) in bySession.entries) {
      fresh.sort((a, b) => (a['at'] as int).compareTo(b['at'] as int));
      final month = (fresh.first['day'] as String).substring(0, 7);
      final months = folders[month] ??= await _months(account.chatsId!, month);
      final files = await _sessionFiles(session, months);
      final lines = <Map<String, dynamic>>[];
      final seen = <String, (int, Map<String, dynamic>)>{};
      bool include(
        Map<String, dynamic> entry,
        int line, {
        bool incoming = false,
      }) {
        final id = entry['id'] as String;
        final previous = seen[id]?.$2;
        if (previous != null) {
          // Legacy rows can omit the derived day. Keep all other fields,
          // including extensions, and stop on any ambiguous collision.
          if (!mapEquals(
            {...previous, 'day': previous['day'] ?? entry['day']},
            {...entry, 'day': entry['day'] ?? previous['day']},
          )) {
            final conflict = incoming ? seen[id]!.$1 : line;
            throw ChatFileProblem(
              'Phiên $session, dòng $conflict trùng mã nhưng khác nội dung. Đã giữ bản gốc.',
            );
          }
          return false;
        }
        seen[id] = (line, entry);
        lines.add(entry);
        return true;
      }

      for (final file in files) {
        for (final (line, entry) in await _readSession(file, session)) {
          include(entry, line);
        }
      }
      var added = 0;
      for (final (index, entry) in fresh.indexed) {
        if (include(entry, index + 1, incoming: true)) {
          added++;
        } else {
          skipped++;
        }
      }
      if (added == 0 && files.length == 1) continue;
      lines.sort(
        (a, b) => ((a['at'] as num?) ?? 0).compareTo((b['at'] as num?) ?? 0),
      );
      final content = '${lines.map(jsonEncode).join('\n')}\n';
      if (files.isEmpty && months.isEmpty) {
        if (canWrite != null && !await canWrite(session)) continue;
        months.add(await api.createFolder(month, account.chatsId!));
      }
      // The user can delete a session during any of the Drive reads above.
      if (canWrite != null && !await canWrite(session)) continue;
      if (files.isEmpty) {
        final created = await api.createText(
          '$session.jsonl',
          months.first.id,
          content,
          appProperties: <String, String>{_sessionKey: session},
        );
        // A delete can land during POST, before Drive lists the new file.
        // Use its returned ID now. The queued delete still checks for copies.
        if (canWrite != null && !await canWrite(session)) {
          await api.trash(created.id);
          continue;
        }
      } else {
        await api.updateText(files.first.id, content);
        for (final extra in files.skip(1)) {
          if (canWrite != null && !await canWrite(session)) break;
          await api.trash(extra.id);
        }
      }
      stored += added;
    }
    return (stored: stored, skipped: skipped);
  }

  /// Chuyển tệp của [session] vào thùng rác. Trả về số tệp đã chuyển.
  Future<int> deleteChatSession(
    String session, {
    Iterable<String> days = const [],
    Future<void> Function()? beforeTrash,
  }) {
    if (!_chatId.hasMatch(session)) {
      throw const FormatException('Mã phiên không hợp lệ.');
    }
    return _serialWithWorkspace(_WorkspacePart.chats, (account) async {
      final months = <DriveFile>[];
      for (final month
          in days
              .where(_chatDay.hasMatch)
              .map((d) => d.substring(0, 7))
              .toSet()) {
        months.addAll(await _months(account.chatsId!, month));
      }
      final files = await _sessionFiles(session, months);
      for (final file in files) {
        if (file.appProperties[_sessionKey] == null) {
          await _readSession(file, session);
        }
        await beforeTrash?.call();
        await api.trash(file.id);
      }
      return files.length;
    });
  }

  // Drive does not require unique names or guarantee result order.
  Future<List<DriveFile>> _months(String chats, String month) async {
    final matches = await api.list(
      "name = '$month' and '${DriveApiClient.quote(chats)}' in parents "
      "and mimeType = '${DriveApiClient.folderMime}' and trashed = false",
    );
    return matches..sort((a, b) => a.id.compareTo(b.id));
  }

  Future<List<(int, Map<String, dynamic>)>> _readSession(
    DriveFile file,
    String session,
  ) async {
    var number = 0;
    final lines = <(int, Map<String, dynamic>)>[];
    try {
      final text = await api.downloadText(file.id, strict: true);
      for (final line in const LineSplitter().convert(text)) {
        number++;
        if (line.trim().isEmpty) continue;
        final entry = jsonDecode(line);
        if (entry is! Map<String, dynamic> ||
            entry['session'] != session ||
            entry['id'] is! String ||
            entry['at'] is! int ||
            (entry['model'] != null && entry['model'] is! String) ||
            (entry.containsKey('day') && entry['day'] is! String) ||
            cleanChatEntry(entry) == null) {
          throw const FormatException();
        }
        final day = entry['day'] as String?;
        if (day != null &&
            !DateTime.parse(day).toIso8601String().startsWith(day)) {
          throw const FormatException();
        }
        lines.add((number, entry));
      }
      if (lines.isEmpty && file.appProperties[_sessionKey] != session) {
        throw const FormatException();
      }
    } on Object catch (e) {
      if (e is! FormatException && e is! RangeError) rethrow;
      if (number == 0 &&
          e is FormatException &&
          e.source is List<int> &&
          e.offset != null) {
        number =
            1 +
            (e.source as List<int>)
                .take(e.offset!)
                .where((b) => b == 10)
                .length;
      }
      final where = number > 0 ? 'dòng $number' : 'tệp trống hoặc lỗi UTF-8';
      throw ChatFileProblem(
        'Phiên $session, $where không hợp lệ. Đã giữ bản gốc.',
      );
    }
    return lines;
  }

  Future<List<DriveFile>> _sessionFiles(
    String session,
    List<DriveFile> months,
  ) async {
    // Keep finding sessions that span months by tag. Also look by name in
    // every matching folder, including copies without the private Drive tag.
    final tagged = await api.list(
      "appProperties has { key='$_sessionKey' and value='$session' } "
      'and trashed = false',
    );
    final files = {for (final file in tagged) file.id: file};
    for (final month in months) {
      final named = await api.list(
        "name = '$session.jsonl' and '${DriveApiClient.quote(month.id)}' in parents "
        "and mimeType != '${DriveApiClient.folderMime}' and trashed = false",
      );
      for (final file in named) {
        final tag = file.appProperties[_sessionKey];
        if (tag != null && tag != session) {
          throw const ChatFileProblem(
            'Tệp trùng tên thuộc phiên chat khác. Đã giữ bản gốc.',
          );
        }
        files[file.id] = file;
      }
    }
    // Prefer a tagged file, then a stable ID, even if Drive reorders pages.
    return files.values.toList()..sort((a, b) {
      final aTagged = a.appProperties[_sessionKey] == session;
      final bTagged = b.appProperties[_sessionKey] == session;
      if (aTagged != bTagged) return aTagged ? -1 : 1;
      return a.id.compareTo(b.id);
    });
  }

  /// Chép quy tắc, nhật ký chat và các dòng trong bảng từ bản xuất
  /// `export_all` của Apps Script.
  ///
  /// Quy tắc chỉ ghi đè tệp còn là mẫu mặc định, để không mất phần bạn đã sửa
  /// trên thư mục mới. Tin chat trùng mã được bỏ qua, nên chạy lại an toàn.
  Future<({int rules, int chats, int sessions, int tasks, int memories})>
  importAppsScript(Map<String, dynamic> export) {
    return _serialWithWorkspace(_WorkspacePart.all, (account) async {
      var rulesCopied = 0;
      final oldRules =
          OwnerRules.parse(export['rules']) ?? const <OwnerRuleFile>[];
      final current = await api.children(account.rulesId!, folders: false);
      for (final rule in oldRules) {
        if (!ruleFiles.contains(rule.name) || rule.text.trim().isEmpty) {
          continue;
        }
        final file = _newest(current.where((item) => item.name == rule.name));
        if (file == null) {
          await api.createText(
            rule.name,
            account.rulesId!,
            rule.text,
            mimeType: 'text/markdown',
          );
        } else {
          final text = await api.downloadText(file.id);
          if (text != ruleTemplates[rule.name] || text == rule.text) continue;
          await api.updateText(file.id, rule.text, mimeType: 'text/markdown');
        }
        rulesCopied++;
      }

      final entries = <Map<String, dynamic>>[];
      final chats = export['chats'];
      if (chats is List) {
        for (final item in chats.whereType<Map>()) {
          final name = item['name']?.toString() ?? '';
          final day = RegExp(r'(\d{4}-\d{2}-\d{2})\.jsonl$')
              .firstMatch(name)
              ?.group(1);
          for (final line in parseChatLines(item['text']?.toString() ?? '')) {
            final entry = cleanChatEntry(<String, dynamic>{
              ...line,
              'day': line['day'] ?? day,
            });
            if (entry != null) entries.add(entry);
          }
        }
      }
      final sessions = <String>{
        for (final entry in entries) entry['session'] as String,
      };
      final written = entries.isEmpty
          ? (stored: 0, skipped: 0)
          : await _writeSessions(account, entries);
      final oldSheets = export['sheets'];
      final copied = oldSheets is Map
          ? await sheets.importRows(account.sheetId!, oldSheets)
          : (tasks: 0, memories: 0, config: 0);
      await storage.save(
        (await storage.read()).copyWith(
          migratedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      return (
        rules: rulesCopied,
        chats: written.stored,
        sessions: sessions.length,
        tasks: copied.tasks,
        memories: copied.memories,
      );
    });
  }

  /// Kiểm tra một tin, giống `_cleanChatEntry` trong Code.gs.
  static Map<String, dynamic>? cleanChatEntry(Map raw) {
    final id = raw['id']?.toString() ?? '';
    final session = raw['session']?.toString() ?? '';
    final role = raw['role']?.toString() ?? '';
    final text = raw['text'];
    final at = raw['at'];
    final day = raw['day']?.toString() ?? (at is num ? _dayOf(at) : '');
    if (!_chatId.hasMatch(id) || !_chatId.hasMatch(session)) return null;
    if (role != 'user' && role != 'model') return null;
    if (!_chatDay.hasMatch(day) || text is! String || text.length > 8000) {
      return null;
    }
    if (at is! num || !at.isFinite) return null;
    final model = raw['model']?.toString();
    return <String, dynamic>{
      'id': id,
      'session': session,
      'role': role,
      'day': day,
      'text': text,
      'model': ?(model == null
          ? null
          : (model.length > 80 ? model.substring(0, 80) : model)),
      'at': at.toInt(),
    };
  }

  static List<Map<String, dynamic>> parseChatLines(String content) {
    final lines = <Map<String, dynamic>>[];
    for (final text in const LineSplitter().convert(content)) {
      if (text.trim().isEmpty) continue;
      try {
        final parsed = jsonDecode(text);
        if (parsed is Map<String, dynamic>) lines.add(parsed);
      } catch (_) {}
    }
    return lines;
  }

  static String _dayOf(Object? at) {
    final ms = at is num ? at.toInt() : 0;
    final local = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }
}
