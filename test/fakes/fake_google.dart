// Google Drive giả trong bộ nhớ cho bài thử G1 + G2. Không gọi Google thật.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/features/google_drive/google_auth.dart';

class FakeTokens implements GoogleTokenSource {
  int issued = 0;
  final List<String> invalidated = <String>[];
  bool denySilent = false;
  bool failInvalidate = false;
  bool interactiveUsed = false;

  @override
  Future<String> token({String? email, bool interactive = false}) async {
    if (interactive) interactiveUsed = true;
    if (!interactive && denySilent) throw const GoogleAuthRequired();
    issued++;
    return 'tok$issued';
  }

  @override
  Future<void> invalidate(String token) async {
    invalidated.add(token);
    if (failInvalidate) throw StateError('Cannot clear cached token');
  }
}

class FakeNode {
  FakeNode(
    this.id,
    this.name,
    this.mimeType,
    this.parents, {
    this.content = '',
  });
  final String id;
  String name;
  final String mimeType;
  final List<String> parents;
  String content;
  bool trashed = false;
  Map<String, String> appProperties = <String, String>{};
  int modified = 0;
  bool get isFolder => mimeType == 'application/vnd.google-apps.folder';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'modifiedTime': DateTime.fromMillisecondsSinceEpoch(
      1700000000000 + modified,
      isUtc: true,
    ).toIso8601String(),
    'appProperties': appProperties,
  };
}

/// Drive v3 giả: hỗ trợ đúng các truy vấn `q` mà app dùng.
class FakeDrive {
  final Map<String, FakeNode> nodes = <String, FakeNode>{};
  final List<String> requests = <String>[];
  int _ids = 0;
  int _clock = 0;

  /// Trả 401 cho số lần gọi đầu tiên (giả mã hết hạn).
  int expireNext = 0;
  String email = 'owner@example.com';

  /// Bộ xử lý thêm (ví dụ Sheets API ở G2). Trả null để Drive xử lý.
  Future<http.Response?> Function(http.Request request)? extra;

  late final MockClient client = MockClient(_handle);

  FakeNode add(
    String name,
    String parent, {
    String content = '',
    bool folder = false,
    String mimeType = 'text/plain',
  }) {
    final node = FakeNode(
      'id${++_ids}',
      name,
      folder ? 'application/vnd.google-apps.folder' : mimeType,
      <String>[parent],
      content: content,
    )..modified = ++_clock;
    nodes[node.id] = node;
    return node;
  }

  FakeNode? folder(List<String> path) {
    var parent = 'root';
    FakeNode? found;
    for (final name in path) {
      found = nodes.values
          .where(
            (n) =>
                !n.trashed &&
                n.isFolder &&
                n.name == name &&
                n.parents.contains(parent),
          )
          .firstOrNull;
      if (found == null) return null;
      parent = found.id;
    }
    return found;
  }

  List<FakeNode> filesIn(String parent) => nodes.values
      .where((n) => !n.trashed && !n.isFolder && n.parents.contains(parent))
      .toList();

  Future<http.Response> _handle(http.Request request) async {
    requests.add('${request.method} ${request.url.path}');
    if (expireNext > 0) {
      expireNext--;
      return http.Response('{"error":{"message":"expired"}}', 401);
    }
    if (!(request.headers['Authorization'] ?? '').startsWith('Bearer tok')) {
      return http.Response('{"error":{"message":"no auth"}}', 401);
    }
    final handled = await extra?.call(request);
    if (handled != null) return handled;
    final path = request.url.path;
    final query = request.url.queryParameters;
    if (path == '/drive/v3/about') {
      return _json({
        'user': {'emailAddress': email},
      });
    }
    if (path == '/drive/v3/files' && request.method == 'GET') {
      final q = query['q'] ?? '';
      final hits = nodes.values
          .where((n) => _matches(n, q))
          .map((n) => n.toJson())
          .toList();
      return _json({'files': hits});
    }
    if (path == '/drive/v3/files' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map;
      final node = add(
        body['name'] as String,
        (body['parents'] as List).first as String,
        mimeType: body['mimeType'] as String,
      );
      return _json(node.toJson());
    }
    if (path == '/upload/drive/v3/files' && request.method == 'POST') {
      final boundary = request.headers['Content-Type']!.split('boundary=').last;
      final parts = request.body.split('--$boundary');
      final meta = jsonDecode(parts[1].split('\r\n\r\n')[1].trim()) as Map;
      final content = parts[2].split('\r\n\r\n').skip(1).join('\r\n\r\n');
      final node = add(
        meta['name'] as String,
        (meta['parents'] as List).first as String,
        content: content.substring(0, content.length - 2),
      );
      if (meta['appProperties'] is Map) {
        node.appProperties = (meta['appProperties'] as Map).map(
          (k, v) => MapEntry('$k', '$v'),
        );
      }
      return _json(node.toJson());
    }
    final upload = RegExp(r'^/upload/drive/v3/files/(.+)$').firstMatch(path);
    if (upload != null && request.method == 'PATCH') {
      final node = nodes[upload.group(1)]!;
      node
        ..content = request.body
        ..modified = ++_clock;
      return _json(node.toJson());
    }
    final file = RegExp(r'^/drive/v3/files/(.+)$').firstMatch(path);
    if (file != null) {
      final node = nodes[file.group(1)];
      if (node == null) {
        return http.Response('{"error":{"message":"not found"}}', 404);
      }
      if (request.method == 'GET' && query['alt'] == 'media') {
        return http.Response.bytes(utf8.encode(node.content), 200);
      }
      if (request.method == 'GET') {
        return _json({'id': node.id, 'trashed': node.trashed});
      }
      if (request.method == 'PATCH') {
        final body = request.body.isEmpty
            ? const {}
            : jsonDecode(request.body) as Map;
        if (body['trashed'] == true) node.trashed = true;
        final add = query['addParents'];
        if (add != null) {
          node.parents
            ..remove(query['removeParents'])
            ..add(add);
        }
        return _json({'id': node.id});
      }
    }
    return http.Response('{"error":{"message":"unsupported $path"}}', 400);
  }

  static bool _matches(FakeNode node, String q) {
    if (q.contains('trashed = false') && node.trashed) return false;
    final parent = RegExp(r"'([^']+)' in parents").firstMatch(q)?.group(1);
    if (parent != null && !node.parents.contains(parent)) return false;
    final name = RegExp(r"name = '((?:[^'\\]|\\.)*)'").firstMatch(q)?.group(1);
    if (name != null && node.name != name.replaceAll(r"\'", "'")) return false;
    final mime = RegExp(r"mimeType = '([^']+)'").firstMatch(q)?.group(1);
    if (mime != null && node.mimeType != mime) return false;
    if (q.contains("mimeType != 'application/vnd.google-apps.folder'") &&
        node.isFolder) {
      return false;
    }
    final prop = RegExp(
      r"appProperties has \{ key='([^']+)' and value='([^']+)' \}",
    ).firstMatch(q);
    if (prop != null && node.appProperties[prop.group(1)] != prop.group(2)) {
      return false;
    }
    return true;
  }

  static http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

/// Google Sheets API v4 giả, gắn vào [FakeDrive.extra] (G2).
///
/// Hỗ trợ đúng các lệnh app dùng: đọc tên trang, thêm hoặc xóa trang, đọc
/// nhiều vùng, thêm dòng và ghi nhiều vùng.
class FakeSheets {
  FakeSheets(this.drive) {
    drive.extra = _handle;
  }

  final FakeDrive drive;

  /// Mã bảng → tên trang → các dòng.
  final Map<String, Map<String, List<List<Object?>>>> books =
      <String, Map<String, List<List<Object?>>>>{};
  final Map<String, Map<String, int>> _tabIds = <String, Map<String, int>>{};
  int _nextTab = 100;

  Map<String, List<List<Object?>>> _book(String id) =>
      books.putIfAbsent(id, () {
        _tabIds[id] = <String, int>{'Sheet1': 0};
        return <String, List<List<Object?>>>{'Sheet1': <List<Object?>>[]};
      });

  /// Các dòng của trang [tab] trong bảng [id].
  List<List<Object?>> rows(String id, String tab) => _book(id)[tab]!;

  Future<http.Response?> _handle(http.Request request) async {
    final path = Uri.decodeComponent(request.url.path);
    final match = RegExp(r'^/v4/spreadsheets/([^/:]+)(.*)$').firstMatch(path);
    if (match == null) return null;
    final id = match.group(1)!;
    final rest = match.group(2)!;
    if (!drive.nodes.containsKey(id) || drive.nodes[id]!.trashed) {
      return http.Response('{"error":{"message":"not found"}}', 404);
    }
    final book = _book(id);
    final body = request.body.isEmpty
        ? const {}
        : jsonDecode(request.body) as Map;
    if (rest.isEmpty && request.method == 'GET') {
      return FakeDrive._json({
        'sheets': [
          for (final MapEntry(key: title, value: sheetId)
              in _tabIds[id]!.entries)
            {
              'properties': {'title': title, 'sheetId': sheetId},
            },
        ],
      });
    }
    if (rest == ':batchUpdate') {
      for (final raw in body['requests'] as List) {
        final req = raw as Map;
        if (req['addSheet'] != null) {
          final title = req['addSheet']['properties']['title'] as String;
          book[title] = <List<Object?>>[];
          _tabIds[id]![title] = _nextTab++;
        }
        if (req['deleteSheet'] != null) {
          final sheetId = req['deleteSheet']['sheetId'];
          final title = _tabIds[id]!.entries
              .firstWhere((e) => e.value == sheetId)
              .key;
          _tabIds[id]!.remove(title);
          book.remove(title);
        }
      }
      return FakeDrive._json({});
    }
    if (rest == '/values:batchGet') {
      final ranges = request.url.queryParametersAll['ranges'] ?? const [];
      return FakeDrive._json({
        'valueRanges': [
          for (final range in ranges)
            {'range': range, 'values': _read(book, range)},
        ],
      });
    }
    final append = RegExp(r'^/values/(.+):append$').firstMatch(rest);
    if (append != null) {
      final tab = book[append.group(1)!.split('!').first]!;
      for (final row in body['values'] as List) {
        tab.add(List<Object?>.from(row as List));
      }
      return FakeDrive._json({});
    }
    if (rest == '/values:batchUpdate') {
      for (final raw in body['data'] as List) {
        _write(book, raw['range'] as String, raw['values'] as List);
      }
      return FakeDrive._json({});
    }
    return null;
  }

  static List<List<Object?>> _read(
    Map<String, List<List<Object?>>> book,
    String range,
  ) {
    final parts = range.split('!');
    final rows = book[parts.first];
    if (rows == null) throw StateError('Unable to parse range: $range');
    final firstRowOnly = parts.length > 1 && parts[1].endsWith('1');
    final picked = firstRowOnly ? rows.take(1) : rows;
    return [for (final row in picked) List<Object?>.from(row)];
  }

  static void _write(
    Map<String, List<List<Object?>>> book,
    String range,
    List values,
  ) {
    final parts = range.split('!');
    final rows = book[parts.first]!;
    final cell = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(parts[1])!;
    var col = 0;
    for (final code in cell.group(1)!.codeUnits) {
      col = col * 26 + (code - 64);
    }
    col -= 1;
    final top = int.parse(cell.group(2)!) - 1;
    for (var r = 0; r < values.length; r++) {
      while (rows.length <= top + r) {
        rows.add(<Object?>[]);
      }
      final row = rows[top + r];
      final data = values[r] as List;
      for (var c = 0; c < data.length; c++) {
        while (row.length <= col + c) {
          row.add('');
        }
        row[col + c] = data[c];
      }
    }
  }
}
