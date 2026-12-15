// Google Drive giả trong bộ nhớ cho bài thử G1 + G2. Không gọi Google thật.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/features/google_drive/google_auth.dart';

class FakeTokens implements GoogleTokenSource {
  int issued = 0;
  final List<String> invalidated = <String>[];
  bool denySilent = false;
  bool interactiveUsed = false;

  @override
  Future<String> token({String? email, bool interactive = false}) async {
    if (interactive) interactiveUsed = true;
    if (!interactive && denySilent) throw const GoogleAuthRequired();
    issued++;
    return 'tok$issued';
  }

  @override
  Future<void> invalidate(String token) async => invalidated.add(token);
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
  }) {
    final node = FakeNode(
      'id${++_ids}',
      name,
      folder ? 'application/vnd.google-apps.folder' : 'text/plain',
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
        folder: body['mimeType'] == 'application/vnd.google-apps.folder',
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
    if (q.contains("mimeType = 'application/vnd.google-apps.folder'") &&
        !node.isFolder) {
      return false;
    }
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
