import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/google_drive_storage.dart';
import '../../google_drive/drive_api_client.dart';
import '../../google_drive/google_auth.dart';
import '../rides.dart';
import 'grid.dart';
import 'rows.dart';

// Sheets returns whole numbers without a fractional part, including nested rows.
Object? _canonical(Object? value) {
  if (value is List) return value.map(_canonical).toList();
  if (value is double && value.isFinite && value == value.toInt()) {
    return value.toInt();
  }
  return value;
}

String digest(Object value) =>
    sha256.convert(utf8.encode(jsonEncode(_canonical(value)))).toString();
String owner(GoogleDriveAccount a) => digest([a.email, a.folderId]);

const ownerKey = 'health.drive.owner';
Future<void> pin(SharedPreferences prefs, String key, String value) async {
  final previous = prefs.getString(key);
  if (previous != null && previous != value) {
    throw key == ownerKey ? differentAccount : changed;
  }
  if (previous == null && !await prefs.setString(key, value)) throw changed;
}

Uri files([
  String id = '',
  String fields = 'id,name,trashed,mimeType,parents,appProperties,size',
]) => Uri.https(
  'www.googleapis.com',
  '/drive/v3/files${id.isEmpty ? '' : '/$id'}',
  {'fields': fields},
);

/// Kiểm tra cả khi DriveApiClient vừa tự đổi token sau HTTP 401.
class SessionClient extends http.BaseClient {
  SessionClient(this.inner, this.account, this.check);
  final http.Client inner;
  final GoogleDriveAccount account;
  final Future<void> Function() check;
  String? _verified;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await check();
    final auth = request.headers['Authorization'];
    if (auth == null) throw GoogleAuthRequired();
    if (auth != _verified) {
      final response = await inner.get(
        Uri.https('www.googleapis.com', '/drive/v3/about', {
          'fields': 'user(emailAddress)',
        }),
        headers: {'Authorization': auth},
      );
      if (response.statusCode == 401) {
        return http.StreamedResponse(const Stream.empty(), 401);
      }
      if (response.statusCode != 200) {
        throw DriveApiException(response.statusCode, '');
      }
      if (jsonDecode(utf8.decode(response.bodyBytes))['user']['emailAddress'] !=
          account.email) {
        throw differentAccount;
      }
      _verified = auth;
      await check();
    }
    request.followRedirects = false;
    final result = await inner.send(request);
    final media = request.url.queryParameters['alt'] == 'media';
    final limit = media ? gpxLimit : 32 * 1024 * 1024;
    var bytes = 0;
    return http.StreamedResponse(
      result.stream.map((chunk) {
        bytes += chunk.length;
        if (bytes > limit) throw const FormatException();
        return chunk;
      }),
      result.statusCode,
      headers: result.headers,
    );
  }

  @override
  void close() => inner.close();
}

class Archive {
  Archive(
    this.account,
    this.prefs,
    this.storage,
    this.foreground,
    GoogleTokenSource tokens,
    http.Client httpClient,
  ) {
    client = SessionClient(httpClient, account, check);
    api = DriveApiClient(
      tokens: tokens,
      email: () async => account.email,
      httpClient: client,
    );
  }
  final GoogleDriveAccount account;
  final GoogleDriveStorage storage;
  final SharedPreferences prefs;
  final bool Function() foreground;
  late final SessionClient client;
  late final DriveApiClient api;
  late final String sheet, routes;
  late final Grid days, trips;
  static const tag = 'petserveHealth';
  static const folder = DriveApiClient.folderMime;

  Future<void> check() async {
    final current = await storage.read();
    if (!foreground()) throw const HealthPaused();
    if (owner(current) != owner(account) ||
        prefs.getString(ownerKey) != owner(account)) {
      throw differentAccount;
    }
  }

  Future<Json> metadata(String id) async {
    if (!validId(id)) throw changed;
    final data = await api.sendJson('GET', files(id));
    if (data['id'] != id) throw changed;
    return data;
  }

  Future<void> mark(String id, Map<String, String> props) async {
    await api.sendJson('PATCH', files(id), json: {'appProperties': props});
  }

  Future<Json> _item(String id, String label, String name) async {
    final Json data;
    try {
      data = await metadata(id);
    } on DriveApiException catch (e) {
      if (e.statusCode == 404) {
        throw HealthProblem('$label không còn trên Drive.');
      }
      rethrow;
    }
    if (data['trashed'] == true) {
      throw HealthProblem('$label đang trong thùng rác.');
    }
    if (data['name'] != name) throw HealthProblem('$label đã bị đổi tên.');
    if (data['trashed'] != false) {
      throw HealthProblem('Không kiểm tra được $label.');
    }
    return data;
  }

  Future<Json> find(
    String parent,
    String name,
    String role,
    String mime,
    String? bound, {
    required bool create,
  }) async {
    final label = mime == folder ? 'Thư mục $name' : 'Bảng $name';
    final matches = await api.list(
      "'$parent' in parents and (name = '$name' or appProperties has { key='$tag' and value='$role' })",
    );
    final key = 'health.drive.$role';
    final saved = prefs.getString(key);
    final pinned = saved ?? bound;
    if (matches.length > 1) throw HealthProblem('$label bị trùng tên.');
    final Json result;
    if (matches.isEmpty && pinned == null && create) {
      result = await api.sendJson(
        'POST',
        files(),
        json: {
          'name': name,
          'parents': [parent],
          'mimeType': mime,
          'appProperties': {tag: role, 'stage': 'new'},
        },
      );
    } else {
      final id = pinned ?? matches.firstOrNull?.id;
      if (id == null) throw HealthProblem('$label không còn trên Drive.');
      result = await _item(id, label, name);
      if (matches.firstOrNull?.id != id) {
        throw HealthProblem('$label không còn ở vị trí cũ.');
      }
    }
    final id = result['id'];
    if (!validId(id) ||
        (bound != null && id != bound) ||
        result['name'] != name ||
        result['trashed'] != false ||
        result['mimeType'] != mime ||
        result['appProperties']?[tag] != role ||
        !(result['parents'] as List).contains(parent)) {
      throw HealthProblem('$label không khớp với mục Z đã lưu.');
    }
    await pin(prefs, key, id as String);
    return result;
  }

  Future<void> open({bool create = true}) async {
    final parent = account.folderId;
    if (parent == null || !validId(parent)) throw missingRoot;
    await pin(prefs, ownerKey, owner(account));
    const label = 'Thư mục PetServe Z';
    final root = await _item(parent, label, 'PetServe Z');
    if (root['mimeType'] != folder) throw missingRoot;
    final roots = await api.list(
      "name = 'PetServe Z' and 'root' in parents and trashed = false",
    );
    if (roots.length > 1) throw const HealthProblem('$label bị trùng tên.');
    if (roots.firstOrNull?.id != parent) throw missingRoot;
    final bound = root['appProperties']?['healthFolder'] as String?;
    final health = await find(
      parent,
      'Sức khỏe',
      'folder',
      folder,
      bound,
      create: create,
    );
    final id = health['id'] as String;
    final props = health['appProperties'] as Json;
    final initializing = props['stage'] == 'new' && create;
    if (bound == null && create) await mark(parent, {'healthFolder': id});
    final book = await find(
      id,
      'PetServe Z sức khỏe',
      'sheet',
      DriveApiClient.sheetMime,
      props['book'] as String?,
      create: initializing,
    );
    sheet = book['id'] as String;
    routes =
        (await find(
              id,
              'Đường đi',
              'routes',
              folder,
              props['tracks'] as String?,
              create: initializing,
            ))['id']
            as String;
    final fresh = initializing && book['appProperties']['stage'] == 'new';
    final grids = await readGrid(api, sheet, fresh: fresh);
    days = grids.$1;
    trips = grids.$2;
    if (fresh) await mark(sheet, {'stage': 'ready'});
    if (initializing) {
      await mark(id, {'stage': 'ready', 'book': sheet, 'tracks': routes});
    }
  }

  Future<String> upload(Ride ride, List<RidePoint> points) async {
    final key = tripKey(ride.startMs);
    final scope = "'$routes' in parents and trashed = false";
    final matches = await api.list(
      "$scope and appProperties has { key='$tag' and value='$key' }",
    );
    if (matches.length > 1) {
      throw const HealthProblem(
        'Thư mục Đường đi có nhiều tệp cùng mã chuyến.',
      );
    }
    if (matches.isNotEmpty) {
      final existing = matches.single;
      if (existing.appProperties[tag] != key || !validId(existing.id)) {
        throw const HealthProblem(
          'Không xác nhận được tệp trong thư mục Đường đi.',
        );
      }
      return existing.id;
    }
    // A display name only decides how to label a new file, never its identity.
    var name = routeName(ride.start);
    if ((await api.list("$scope and name = '$name'")).isNotEmpty) {
      name = routeName(ride.start, seconds: true);
    }
    final f = await api.createText(
      name,
      routes,
      writeRoute(points),
      mimeType: 'application/gpx+xml',
      appProperties: {tag: key},
    );
    if (!validId(f.id) || f.appProperties[tag] != key) throw changed;
    return f.id;
  }

  Future<Json?> route(String file, String key) async {
    try {
      final data = await metadata(file);
      if (data['trashed'] != false ||
          data['appProperties']?[tag] != key ||
          data['mimeType'] != 'application/gpx+xml' ||
          !(data['parents'] as List).contains(routes)) {
        return null;
      }
      return data;
    } on DriveApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }
}
