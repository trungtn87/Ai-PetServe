import 'dart:math';

import 'drive_api_client.dart';

/// Google Sheet "PetServe Z dữ liệu" trong thư mục PetServe Z (G2).
///
/// Ba trang tính giữ cùng ý nghĩa với bảng cũ của Apps Script:
/// - `TaskQueue`: việc giao cho AI.
/// - `MemoryCore`: ghi nhớ dài hạn, cột Active bật hoặc tắt từng dòng.
/// - `AiConfig`: model chính, model dự phòng, lời dặn hệ thống, nút gợi ý.
///
/// Cột được tìm theo tên ở dòng đầu, nên bạn có thể thêm cột hay đổi thứ tự.
class GoogleSheetsStore {
  GoogleSheetsStore(this.api, {DateTime Function()? clock, Random? random})
    : _clock = clock ?? DateTime.now,
      _random = random ?? Random.secure();

  static const String title = 'PetServe Z dữ liệu';
  static const String taskTab = 'TaskQueue';
  static const String memoryTab = 'MemoryCore';
  static const String configTab = 'AiConfig';
  static const List<String> tabs = <String>[taskTab, memoryTab, configTab];

  static const Map<String, List<String>> headers = <String, List<String>>{
    taskTab: <String>[
      'Timestamp',
      'Target AI',
      'Content',
      'Status',
      'Result',
      'Due Date',
      'Priority',
      'requestId',
    ],
    memoryTab: <String>['Timestamp', 'Content', 'Active', 'requestId'],
    configTab: <String>['Key', 'Value'],
  };

  /// Giống `_ensureAiConfigSheet` trong Code.gs.
  static const Map<String, String> configDefaults = <String, String>{
    'primaryModel': 'gemini-3.6-flash',
    'fallbackModel': 'gemini-3.5-flash-lite',
    'systemPrompt': 'Bạn là Z, trợ lý AI cá nhân trên điện thoại. Luôn xưng là Z và trả lời bằng tiếng Việt tự nhiên, ngắn gọn trong 2–4 câu, đi thẳng vào trọng tâm, thực tế và giữ nét vui vẻ nhẹ nhàng.',
    'quickChips': 'Giao @gemini:, Nhớ giúp mình:, Dịch nhanh:, Tóm tắt:',
  };

  static const Set<String> _doneStatuses = <String>{
    'DONE',
    'COMPLETED',
    'CANCELLED',
  };
  static final RegExp _requestId = RegExp(r'^[a-zA-Z0-9_-]{1,120}$');
  static final RegExp _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}');
  static final RegExp _zoneSuffix = RegExp(r'(?:Z|[+-]\d{2}:\d{2})$');

  final DriveApiClient api;
  final DateTime Function() _clock;
  final Random _random;

  /// Tìm hoặc tạo bảng trong [folderId], rồi bổ sung trang tính và dòng tiêu đề.
  Future<String> ensure(String folderId, String? knownId) async {
    var id = knownId;
    if (id != null && !await api.exists(id)) id = null;
    if (id == null) {
      final found = await api.list(
        "name = '${DriveApiClient.quote(title)}' and "
        "'${DriveApiClient.quote(folderId)}' in parents and "
        "mimeType = '${DriveApiClient.sheetMime}' and trashed = false",
      );
      id = found.isNotEmpty
          ? found.first.id
          : (await api.createSpreadsheet(title, folderId)).id;
    }
    await _ensureTabs(id);
    return id;
  }

  Future<void> _ensureTabs(String id) async {
    final present = await api.sheetTabs(id);
    final missing = tabs.where((tab) => !present.containsKey(tab)).toList();
    if (missing.isNotEmpty) {
      // Bảng mới có sẵn một trang "Sheet1": thêm ba trang rồi xóa trang đó.
      final blank = present.length == 1 && !tabs.contains(present.keys.first)
          ? present.values.first
          : null;
      await api.sheetsBatchUpdate(id, <Map<String, dynamic>>[
        for (final tab in missing)
          <String, dynamic>{
            'addSheet': <String, dynamic>{
              'properties': <String, dynamic>{
                'title': tab,
                'gridProperties': <String, dynamic>{'frozenRowCount': 1},
              },
            },
          },
        if (blank != null && missing.length == tabs.length)
          <String, dynamic>{
            'deleteSheet': <String, dynamic>{'sheetId': blank},
          },
      ]);
    }
    final firstRows = await api.getValues(id, <String>[
      for (final tab in tabs)
        tab == configTab
            ? '$tab!A1:Z${configDefaults.length + 1}'
            : '$tab!A1:Z1',
    ]);
    final writes = <String, List<List<Object?>>>{};
    for (var i = 0; i < tabs.length; i++) {
      final rows = firstRows[i];
      if (_nonEmpty(rows.take(1))) continue;
      final tab = tabs[i];
      writes['$tab!A1'] = <List<Object?>>[
        headers[tab]!,
        if (tab == configTab && !_nonEmpty(rows.skip(1)))
          for (final MapEntry(key: key, value: value) in configDefaults.entries)
            <Object?>[key, value],
      ];
    }
    await api.updateValues(id, writes);
  }

  static bool _nonEmpty(Iterable<List<Object?>> rows) => rows.any(
    (row) => row.any((cell) => (cell?.toString().trim() ?? '').isNotEmpty),
  );

  /// Thêm việc vào `TaskQueue`. Cùng [requestId] gửi lại thì không thêm dòng mới.
  Future<String> addTask(
    String sheetId, {
    required String content,
    required String ai,
    required String requestId,
  }) => _storeEntry(sheetId, taskTab, content, requestId, <String, Object?>{
    'target ai': ai,
    'status': 'PENDING',
  });

  /// Thêm ghi nhớ vào `MemoryCore`, bật sẵn.
  Future<String> addMemory(
    String sheetId, {
    required String content,
    required String requestId,
  }) => _storeEntry(sheetId, memoryTab, content, requestId, <String, Object?>{
    'active': true,
  });

  Future<String> _storeEntry(
    String sheetId,
    String tab,
    String content,
    String requestId,
    Map<String, Object?> extra,
  ) async {
    final text = content.trim();
    if (text.isEmpty || !_requestId.hasMatch(requestId)) {
      throw const FormatException('Nội dung hoặc mã yêu cầu không hợp lệ.');
    }
    final rows = (await api.getValues(sheetId, <String>[tab])).first;
    final head = await _headersWithId(sheetId, tab, rows);
    final idCol = head.indexOf('requestid');
    final contentCol = head.indexOf('content');
    if (contentCol < 0) {
      throw FormatException('Trang $tab thiếu cột Content.');
    }
    for (final row in rows.skip(1)) {
      if (_cell(row, idCol) != requestId) continue;
      final existing = _cell(row, contentCol);
      if (existing.isNotEmpty && existing != text) {
        throw const FormatException('Mã yêu cầu đã dùng cho nội dung khác.');
      }
      return requestId;
    }
    final fields = <String, Object?>{
      'requestid': requestId,
      'timestamp': _timestamp(),
      'content': text,
      ...extra,
    };
    await api.appendValues(sheetId, tab, <List<Object?>>[
      <Object?>[for (final name in head) fields[name] ?? ''],
    ]);
    return requestId;
  }

  /// Tên cột viết thường; thêm cột `requestId` nếu bạn đã xóa nó.
  Future<List<String>> _headersWithId(
    String sheetId,
    String tab,
    List<List<Object?>> rows,
  ) async {
    final head = rows.isEmpty
        ? <String>[]
        : rows.first.map((cell) => '$cell'.trim().toLowerCase()).toList();
    if (head.isEmpty) {
      final fresh = headers[tab]!;
      await api.updateValues(sheetId, <String, List<List<Object?>>>{
        '$tab!A1': <List<Object?>>[fresh],
      });
      return fresh.map((name) => name.toLowerCase()).toList();
    }
    if (!head.contains('requestid')) {
      await api.updateValues(sheetId, <String, List<List<Object?>>>{
        '$tab!${columnName(head.length)}1': <List<Object?>>[
          <Object?>['requestId'],
        ],
      });
      head.add('requestid');
    }
    return head;
  }

  /// Tối đa 5 việc của hôm nay chưa xong, ưu tiên nhỏ đứng trước.
  ///
  /// Giống `_handleGetTasks` của Code.gs: không có `Due Date` thì lấy ngày ở
  /// `Timestamp`; dòng thiếu mã thì được ghi thêm mã.
  Future<List<Map<String, dynamic>>> priorityTasks(String sheetId) async {
    final rows = (await api.getValues(sheetId, <String>[taskTab])).first;
    if (rows.isEmpty) return <Map<String, dynamic>>[];
    final head = await _headersWithId(sheetId, taskTab, rows);
    int col(String name) => head.indexOf(name);
    final idCol = col('requestid');
    final today = _day(_vietnamNow());
    final tasks = <Map<String, dynamic>>[];
    final newIds = <String, List<List<Object?>>>{};
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      final title = _cell(row, col('content'));
      if (title.trim().isEmpty) continue;
      var raw = _raw(row, col('due date'));
      if (raw == null || '$raw'.trim().isEmpty) {
        raw = _raw(row, col('timestamp'));
      }
      final date = _dateOf(raw);
      final status = _cell(row, col('status')).trim().toUpperCase();
      if (date != today || _doneStatuses.contains(status)) continue;
      final priorityRaw = _raw(row, col('priority'));
      final priority = priorityRaw is num
          ? priorityRaw
          : num.tryParse('${priorityRaw ?? ''}'.trim()) ?? 3;
      var id = _cell(row, idCol);
      if (id.isEmpty) {
        id = _newId();
        newIds['$taskTab!${columnName(idCol)}${i + 1}'] = <List<Object?>>[
          <Object?>[id],
        ];
      }
      tasks.add(<String, dynamic>{
        'id': id,
        'title': title,
        'status': status,
        'ai': _cell(row, col('target ai')),
        'date': date,
        'priority': priority,
      });
    }
    await api.updateValues(sheetId, newIds);
    mergeSort(tasks);
    return tasks.take(5).toList();
  }

  /// Sắp xếp giữ thứ tự cũ khi cùng mức ưu tiên (giống Array.sort của JS).
  static void mergeSort(List<Map<String, dynamic>> tasks) {
    final indexed = tasks.indexed.toList()
      ..sort((a, b) {
        final byPriority = (a.$2['priority'] as num).compareTo(
          b.$2['priority'] as num,
        );
        return byPriority != 0 ? byPriority : a.$1.compareTo(b.$1);
      });
    tasks
      ..clear()
      ..addAll(indexed.map((item) => item.$2));
  }

  static int _column(List<List<Object?>> rows, String name, int fallback) {
    if (rows.isEmpty) return fallback;
    final index = rows.first.indexWhere(
      (cell) => '$cell'.trim().toLowerCase() == name,
    );
    return index < 0 ? fallback : index;
  }

  /// Cấu hình AI và các ghi nhớ đang bật. [memories] là null khi không đọc
  /// trang MemoryCore nữa.
  Future<({Map<String, String> config, List<String>? memories})> readConfig(
    String sheetId, {
    bool withMemories = true,
  }) async {
    final values = await api.getValues(sheetId, <String>[
      configTab,
      if (withMemories) memoryTab,
    ]);
    final config = <String, String>{};
    final configRows = values[0];
    final keyCol = _column(configRows, 'key', 0);
    final valueCol = _column(configRows, 'value', 1);
    for (final row in configRows.skip(1)) {
      final key = _cell(row, keyCol).trim();
      if (key.isEmpty) continue;
      config[canonicalKey(key)] = _cell(row, valueCol).trim();
    }
    if (!withMemories) return (config: config, memories: null);
    final memoryRows = values[1];
    final contentCol = _column(memoryRows, 'content', 1);
    final activeCol = _column(memoryRows, 'active', 2);
    final memories = <String>[
      for (final row in memoryRows.skip(1))
        if (_cell(row, contentCol).trim().isNotEmpty &&
            isActive(_raw(row, activeCol)))
          _cell(row, contentCol).trim(),
    ];
    return (config: config, memories: memories);
  }

  /// Chép dòng từ bản xuất `export_all` của Apps Script.
  ///
  /// `TaskQueue` và `MemoryCore` chỉ chép các dòng còn thiếu. `AiConfig`
  /// chỉ ghi đè ô còn giá trị mặc định, để không mất phần bạn đã sửa.
  Future<({int tasks, int memories, int config})> importRows(
    String sheetId,
    Map exported,
  ) async {
    final current = await api.getValues(sheetId, tabs);
    final tasks = await _copyRows(
      sheetId,
      taskTab,
      current[0],
      exported['taskQueue'],
    );
    final memories = await _copyRows(
      sheetId,
      memoryTab,
      current[1],
      exported['memoryCore'],
    );
    final configCount = await _copyConfig(
      sheetId,
      current[2],
      exported['aiConfig'],
    );
    return (tasks: tasks, memories: memories, config: configCount);
  }

  Future<int> _copyRows(
    String sheetId,
    String tab,
    List<List<Object?>> current,
    Object? old,
  ) async {
    if (old is! List) return 0;
    final oldRows = old.whereType<List>().toList();
    if (oldRows.length < 2) return 0;
    final oldHead = oldRows.first
        .map((cell) => '$cell'.trim().toLowerCase())
        .toList();
    final head = await _headersWithId(sheetId, tab, current);
    final extra = <String>[
      for (final name in oldHead)
        if (name.isNotEmpty && !head.contains(name)) name,
    ];
    if (extra.isNotEmpty) {
      // Giữ cả những cột bạn tự thêm trong bảng cũ.
      final names = <Object?>[
        for (var i = 0; i < oldHead.length; i++)
          if (extra.contains(oldHead[i])) '${oldRows.first[i]}'.trim(),
      ];
      await api.updateValues(sheetId, <String, List<List<Object?>>>{
        '$tab!${columnName(head.length)}1': <List<Object?>>[names],
      });
      head.addAll(extra);
    }
    final idCol = head.indexOf('requestid');
    final timeCol = head.indexOf('timestamp');
    final contentCol = head.indexOf('content');
    final ids = <String>{};
    final pairs = <(String, String)>{};
    (String, String) pair(List<Object?> row) {
      final timestamp = _cell(row, timeCol).trim();
      final utc = _zonedTime(timestamp)?.toUtc().toIso8601String();
      return (utc ?? timestamp, _cell(row, contentCol));
    }

    // Việc cũ có thể đã được cấp mã khi đọc danh sách ưu tiên.
    for (final row in current.skip(1)) {
      ids.add(_cell(row, idCol).trim());
      pairs.add(pair(row));
    }
    final rows = <List<Object?>>[];
    for (final row in oldRows.skip(1)) {
      final values = <Object?>[
        for (final name in head)
          oldHead.contains(name) ? _raw(row, oldHead.indexOf(name)) ?? '' : '',
      ];
      if (values.every((v) => '$v'.trim().isEmpty)) continue;
      final id = _cell(values, idCol).trim();
      if (id.isNotEmpty && !ids.add(id)) continue;
      final newPair = pairs.add(pair(values));
      if (id.isEmpty && !newPair) continue;
      rows.add(values);
    }
    await api.appendValues(sheetId, tab, rows);
    return rows.length;
  }

  Future<int> _copyConfig(
    String sheetId,
    List<List<Object?>> current,
    Object? old,
  ) async {
    if (old is! List) return 0;
    final rowOf = <String, int>{};
    for (var i = 1; i < current.length; i++) {
      final key = _cell(current[i], 0).trim();
      if (key.isNotEmpty) rowOf[canonicalKey(key)] = i;
    }
    final updates = <String, List<List<Object?>>>{};
    final appended = <List<Object?>>[];
    for (final row in old.whereType<List>().skip(1)) {
      final key = canonicalKey(_cell(row, 0).trim());
      final value = _cell(row, 1).trim();
      if (key.isEmpty || value.isEmpty) continue;
      final at = rowOf[key];
      if (at == null) {
        appended.add(<Object?>[key, value]);
        continue;
      }
      final now = _cell(current[at], 1).trim();
      if (now == value || (now.isNotEmpty && now != configDefaults[key])) {
        continue;
      }
      updates['$configTab!B${at + 1}'] = <List<Object?>>[
        <Object?>[value],
      ];
    }
    await api.updateValues(sheetId, updates);
    await api.appendValues(sheetId, configTab, appended);
    return updates.length + appended.length;
  }

  /// Giống `_canonicalConfigKey` trong Code.gs.
  static String canonicalKey(String raw) => switch (raw.toLowerCase()) {
    'primarymodel' || 'primary_model' => 'primaryModel',
    'fallbackmodel' || 'fallback_model' => 'fallbackModel',
    'systemprompt' || 'system_prompt' => 'systemPrompt',
    'quickchips' || 'quick_chips' => 'quickChips',
    _ => raw,
  };

  /// Giống `_isMemoryActive`: ô trống nghĩa là đang bật.
  static bool isActive(Object? cell) {
    if (cell == null) return true;
    if (cell is bool) return cell;
    final text = '$cell'.trim().toLowerCase();
    return text.isEmpty || !const {'false', '0', 'no'}.contains(text);
  }

  /// Cột thứ [index] (tính từ 0) theo kiểu chữ của Sheets: 0 → A, 26 → AA.
  static String columnName(int index) {
    var n = index + 1;
    var name = '';
    while (n > 0) {
      name = String.fromCharCode(65 + (n - 1) % 26) + name;
      n = (n - 1) ~/ 26;
    }
    return name;
  }

  static DateTime? _zonedTime(String text) =>
      text.contains('T') && _zoneSuffix.hasMatch(text)
      ? DateTime.tryParse(text)
      : null;

  /// Ngày `yyyy-MM-dd` của một ô: chuỗi ISO hoặc số ngày kiểu Sheets.
  static String _dateOf(Object? raw) {
    if (raw is num) {
      final base = DateTime.utc(1899, 12, 30);
      return _day(base.add(Duration(milliseconds: (raw * 86400000).round())));
    }
    final text = '${raw ?? ''}'.trim();
    final zoned = _zonedTime(text);
    if (zoned != null) {
      return _day(zoned.toUtc().add(const Duration(hours: 7)));
    }
    final match = _isoDay.firstMatch(text);
    return match?.group(0) ?? text;
  }

  DateTime _vietnamNow() => _clock().toUtc().add(const Duration(hours: 7));

  String _timestamp() {
    final at = _vietnamNow();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${_day(at)}T${two(at.hour)}:${two(at.minute)}:${two(at.second)}+07:00';
  }

  static String _day(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)}';
  }

  String _newId() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static Object? _raw(List<Object?> row, int index) =>
      index >= 0 && index < row.length ? row[index] : null;

  static String _cell(List<Object?> row, int index) =>
      '${_raw(row, index) ?? ''}';
}
