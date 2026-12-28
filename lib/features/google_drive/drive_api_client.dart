import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, HttpException;
import 'dart:math';

import 'package:http/http.dart' as http;

import 'google_auth.dart';

/// Lỗi trả về từ Google Drive API.
class DriveApiException implements Exception {
  const DriveApiException(this.statusCode, this.message, {this.retryAfter});
  final Duration? retryAfter;
  final int statusCode;
  final String message;
  @override
  String toString() => 'Drive API $statusCode: $message';
}

/// Một tệp hoặc thư mục trên Drive.
class DriveFile {
  const DriveFile({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.appProperties = const <String, String>{},
  });

  factory DriveFile.fromJson(Map data) => DriveFile(
    id: data['id'].toString(),
    name: data['name']?.toString() ?? '',
    modifiedTime: DateTime.tryParse(data['modifiedTime']?.toString() ?? ''),
    appProperties: (data['appProperties'] is Map)
        ? (data['appProperties'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
        : const <String, String>{},
  );

  final String id;
  final String name;
  final DateTime? modifiedTime;
  final Map<String, String> appProperties;
}

/// Gọi thẳng REST API của Google Drive v3 bằng gói `http`.
///
/// Mã truy cập lấy từ [GoogleTokenSource] và giữ trong bộ nhớ tối đa 45 phút.
/// Khi Google trả 401, client bỏ mã cũ, xin mã mới một lần rồi gửi lại.
class DriveApiClient {
  DriveApiClient({
    required this.tokens,
    required this.email,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 20),
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _clock = clock ?? DateTime.now;

  static const String folderMime = 'application/vnd.google-apps.folder';
  static const String _fileFields = 'id,name,modifiedTime,appProperties';
  static final Uri _api = Uri.parse('https://www.googleapis.com/drive/v3/');
  static final Uri _upload = Uri.parse(
    'https://www.googleapis.com/upload/drive/v3/',
  );

  final GoogleTokenSource tokens;

  /// Email đã đăng nhập, để Google chọn đúng tài khoản khi lấy mã mới.
  final Future<String?> Function() email;
  final Duration timeout;
  final http.Client _http;
  final bool _ownsClient;
  final DateTime Function() _clock;
  String? _token;
  String? _tokenEmail;

  // Keep the destination fixed across Drive reads, writes and a 401 refresh.
  // An async zone isolates this check from unrelated requests on the client.
  final _accountKey = Object();
  Future<T> forChatAccount<T>(String account, Future<T> Function() task) =>
      runZoned(task, zoneValues: {_accountKey: account});

  DateTime? _tokenAt;

  /// Xin mã có hiện màn hình chọn tài khoản. Chỉ gọi khi người dùng bấm nút.
  Future<void> authorizeInteractively() async {
    _token = await tokens.token(email: await email(), interactive: true);
    _tokenEmail = null;
    _tokenAt = _clock();
  }

  /// Quên mã đang giữ (khi đăng xuất).
  Future<void> forgetToken() async {
    final token = _token;
    _token = null;
    if (token != null) {
      try {
        await tokens.invalidate(token);
      } catch (_) {}
    }
  }

  Future<String> _currentToken() async {
    final requiredEmail = Zone.current[_accountKey] as String?;
    if (requiredEmail != null && await email() != requiredEmail) {
      throw const GoogleAuthRequired('Tài khoản đồng bộ chat đã thay đổi.');
    }
    final at = _tokenAt;
    if (_token != null &&
        (requiredEmail == null || requiredEmail == _tokenEmail) &&
        at != null &&
        _clock().difference(at) < const Duration(minutes: 45)) {
      return _token!;
    }
    final owner = requiredEmail ?? await email();
    _token = await tokens.token(email: owner);
    _tokenEmail = owner;
    _tokenAt = _clock();
    return _token!;
  }

  /// Gửi một yêu cầu đã ký, thử lại một lần khi mã hết hạn.
  Future<http.Response> send(
    String method,
    Uri uri, {
    Object? body,
    Duration? timeout,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final limit = timeout ?? this.timeout;
    for (var attempt = 0; ; attempt++) {
      final token = await _currentToken();
      final request = http.Request(method, uri)
        ..headers.addAll(headers)
        ..headers['Authorization'] = 'Bearer $token';
      if (body is String) {
        request.body = body;
      } else if (body is List<int>) {
        request.bodyBytes = body;
      }
      final streamed = await _http.send(request).timeout(limit);
      final response = await http.Response.fromStream(streamed).timeout(limit);
      if (response.statusCode == 401 && attempt == 0) {
        _token = null;
        try {
          await tokens.invalidate(token);
        } catch (_) {
          // Vẫn xin mã mới nếu Google Play Services không xóa được mã cũ.
        }
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DriveApiException(
          response.statusCode,
          _errorText(response),
          retryAfter: response.statusCode == 429
              ? _retryAfter(
                  response.headers.entries
                      .where(
                        (entry) => entry.key.toLowerCase() == 'retry-after',
                      )
                      .firstOrNull
                      ?.value,
                )
              : null,
        );
      }
      return response;
    }
  }

  Duration? _retryAfter(String? header) {
    if (header == null) return null;
    final value = header.trim();
    final seconds = int.tryParse(value);
    if (seconds != null) {
      if (seconds < 0 || seconds > 8640000000000) return null;
      return Duration(seconds: seconds);
    }
    try {
      final wait = HttpDate.parse(value).difference(_clock().toUtc());
      return wait.isNegative ? null : wait;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<Map<String, dynamic>> sendJson(
    String method,
    Uri uri, {
    Object? json,
  }) async {
    final response = await send(
      method,
      uri,
      body: json == null ? null : jsonEncode(json),
      headers: json == null
          ? const <String, String>{}
          : const <String, String>{
              'Content-Type': 'application/json; charset=utf-8',
            },
    );
    if (response.bodyBytes.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  /// Email của tài khoản đang cấp quyền (đọc được với quyền drive.file).
  Future<String?> accountEmail() async {
    final data = await sendJson(
      'GET',
      _api
          .resolve('about')
          .replace(
            queryParameters: <String, String>{'fields': 'user(emailAddress)'},
          ),
    );
    final user = data['user'];
    return user is Map ? user['emailAddress']?.toString() : null;
  }

  /// Liệt kê tệp khớp [query] (cú pháp `q` của Drive), tối đa 1000 tệp.
  Future<List<DriveFile>> list(String query) async {
    final files = <DriveFile>[];
    String? pageToken;
    do {
      final data = await sendJson(
        'GET',
        _api
            .resolve('files')
            .replace(
              queryParameters: <String, String>{
                'q': query,
                'spaces': 'drive',
                'orderBy': 'createdTime',
                'pageSize': '200',
                'fields': 'nextPageToken,files($_fileFields)',
                'pageToken': ?pageToken,
              },
            ),
      );
      final raw = data['files'];
      if (raw is List) {
        files.addAll(raw.whereType<Map>().map(DriveFile.fromJson));
      }
      pageToken = data['nextPageToken']?.toString();
    } while (pageToken != null && files.length < 1000);
    return files;
  }

  /// Các tệp chưa vào thùng rác trong [parentId].
  Future<List<DriveFile>> children(String parentId, {bool? folders}) {
    final kind = folders == null
        ? ''
        : folders
        ? " and mimeType = '$folderMime'"
        : " and mimeType != '$folderMime'";
    return list("'${quote(parentId)}' in parents and trashed = false$kind");
  }

  /// Thư mục tên [name] trong [parentId] (`root` là Drive của tôi).
  Future<DriveFile?> findFolder(String name, String parentId) async {
    final found = await list(
      "name = '${quote(name)}' and '${quote(parentId)}' in parents "
      "and mimeType = '$folderMime' and trashed = false",
    );
    return found.isEmpty ? null : found.first;
  }

  Future<DriveFile> createFolder(String name, String parentId) async {
    final data = await sendJson(
      'POST',
      _api
          .resolve('files')
          .replace(queryParameters: <String, String>{'fields': _fileFields}),
      json: <String, dynamic>{
        'name': name,
        'mimeType': folderMime,
        'parents': <String>[parentId],
      },
    );
    return DriveFile.fromJson(data);
  }

  Future<DriveFile> ensureFolder(String name, String parentId) async =>
      await findFolder(name, parentId) ?? await createFolder(name, parentId);

  /// Còn tồn tại và chưa vào thùng rác.
  Future<bool> exists(String id) async {
    try {
      final data = await sendJson(
        'GET',
        _api
            .resolve('files/${Uri.encodeComponent(id)}')
            .replace(queryParameters: <String, String>{'fields': 'id,trashed'}),
      );
      return data['trashed'] != true;
    } on DriveApiException catch (error) {
      if (error.statusCode == 404) return false;
      rethrow;
    }
  }

  Future<String> downloadText(
    String id, {
    Duration? timeout,
    bool strict = false,
  }) async {
    final response = await send(
      'GET',
      _api
          .resolve('files/${Uri.encodeComponent(id)}')
          .replace(queryParameters: <String, String>{'alt': 'media'}),
      timeout: timeout,
    );
    return utf8.decode(response.bodyBytes, allowMalformed: !strict);
  }

  /// Tạo tệp văn bản mới trong [parentId] (một lần gửi cả tên và nội dung).
  Future<DriveFile> createText(
    String name,
    String parentId,
    String content, {
    String mimeType = 'text/plain',
    Map<String, String>? appProperties,
    Duration? timeout,
  }) async {
    final boundary = 'petserve${Random.secure().nextInt(1 << 32)}';
    final metadata = jsonEncode(<String, dynamic>{
      'name': name,
      'parents': <String>[parentId],
      'mimeType': mimeType,
      'appProperties': ?appProperties,
    });
    final body =
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: $mimeType; charset=UTF-8\r\n\r\n'
        '$content\r\n'
        '--$boundary--';
    final response = await send(
      'POST',
      _upload
          .resolve('files')
          .replace(
            queryParameters: <String, String>{
              'uploadType': 'multipart',
              'fields': _fileFields,
            },
          ),
      body: utf8.encode(body),
      timeout: timeout,
      headers: <String, String>{
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
    );
    return DriveFile.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// Ghi đè nội dung tệp, giữ nguyên mã tệp.
  Future<DriveFile> updateText(
    String id,
    String content, {
    String mimeType = 'text/plain',
    Duration? timeout,
  }) async {
    final response = await send(
      'PATCH',
      _upload
          .resolve('files/${Uri.encodeComponent(id)}')
          .replace(
            queryParameters: <String, String>{
              'uploadType': 'media',
              'fields': _fileFields,
            },
          ),
      body: utf8.encode(content),
      timeout: timeout,
      headers: <String, String>{'Content-Type': '$mimeType; charset=UTF-8'},
    );
    return DriveFile.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// Chuyển vào thùng rác (Google giữ 30 ngày, lấy lại được).
  Future<void> trash(String id) async {
    await sendJson(
      'PATCH',
      _api
          .resolve('files/${Uri.encodeComponent(id)}')
          .replace(queryParameters: <String, String>{'fields': 'id'}),
      json: <String, dynamic>{'trashed': true},
    );
  }

  /// Chuyển tệp [id] vào thư mục [parentId] (dùng cho Google Sheet mới tạo).
  Future<void> moveInto(String id, String parentId) async {
    await sendJson(
      'PATCH',
      _api
          .resolve('files/${Uri.encodeComponent(id)}')
          .replace(
            queryParameters: <String, String>{
              'addParents': parentId,
              'removeParents': 'root',
              'fields': 'id',
            },
          ),
      json: const <String, dynamic>{},
    );
  }

  // -------------------------------------------------------------------------
  // Google Sheets API v4 (G2). Cùng quyền drive.file: app chỉ mở được bảng do
  // chính nó tạo.
  // -------------------------------------------------------------------------

  static const String sheetMime = 'application/vnd.google-apps.spreadsheet';
  static const String _sheets =
      'https://sheets.googleapis.com/v4/spreadsheets/';

  // Không dùng Uri.resolve: "mã:batchUpdate" sẽ bị hiểu nhầm thành scheme.
  Uri _sheet(String id, [String suffix = '']) =>
      Uri.parse('$_sheets${Uri.encodeComponent(id)}$suffix');

  /// Tạo Google Sheet trống tên [name] ngay trong thư mục [parentId].
  Future<DriveFile> createSpreadsheet(String name, String parentId) async {
    final data = await sendJson(
      'POST',
      _api
          .resolve('files')
          .replace(queryParameters: <String, String>{'fields': _fileFields}),
      json: <String, dynamic>{
        'name': name,
        'mimeType': sheetMime,
        'parents': <String>[parentId],
      },
    );
    return DriveFile.fromJson(data);
  }

  /// Tên và mã các trang tính trong bảng [id].
  Future<Map<String, int>> sheetTabs(String id) async {
    final data = await sendJson(
      'GET',
      _sheet(id).replace(
        queryParameters: <String, String>{
          'fields': 'sheets.properties(sheetId,title)',
        },
      ),
    );
    final tabs = <String, int>{};
    final sheets = data['sheets'];
    if (sheets is List) {
      for (final sheet in sheets.whereType<Map>()) {
        final props = sheet['properties'];
        if (props is! Map) continue;
        final title = props['title']?.toString();
        final sheetId = props['sheetId'];
        if (title != null && sheetId is num) tabs[title] = sheetId.toInt();
      }
    }
    return tabs;
  }

  /// `spreadsheets.batchUpdate` (đổi tên, thêm trang tính...).
  Future<void> sheetsBatchUpdate(
    String id,
    List<Map<String, dynamic>> requests,
  ) async {
    if (requests.isEmpty) return;
    await sendJson(
      'POST',
      _sheet(id, ':batchUpdate'),
      json: <String, dynamic>{'requests': requests},
    );
  }

  /// Đọc nhiều vùng một lần. Ô ngày trả về số ngày kiểu Google Sheets.
  Future<List<List<List<Object?>>>> getValues(
    String id,
    List<String> ranges,
  ) async {
    final data = await sendJson(
      'GET',
      _sheet(id, '/values:batchGet').replace(
        queryParameters: <String, dynamic>{
          'ranges': ranges,
          'valueRenderOption': 'UNFORMATTED_VALUE',
          'dateTimeRenderOption': 'SERIAL_NUMBER',
        },
      ),
    );
    final raw = data['valueRanges'];
    final result = <List<List<Object?>>>[];
    for (var i = 0; i < ranges.length; i++) {
      final range = raw is List && i < raw.length ? raw[i] : null;
      final values = range is Map ? range['values'] : null;
      result.add(<List<Object?>>[
        if (values is List)
          for (final row in values)
            if (row is List) List<Object?>.from(row) else <Object?>[],
      ]);
    }
    return result;
  }

  /// Thêm dòng vào cuối trang tính. Giá trị ghi nguyên văn, không tính công thức.
  Future<void> appendValues(
    String id,
    String range,
    List<List<Object?>> rows,
  ) async {
    if (rows.isEmpty) return;
    await sendJson(
      'POST',
      _sheet(id, '/values/${Uri.encodeComponent(range)}:append').replace(
        queryParameters: <String, String>{
          'valueInputOption': 'RAW',
          'insertDataOption': 'INSERT_ROWS',
        },
      ),
      json: <String, dynamic>{'values': rows},
    );
  }

  /// Ghi nhiều vùng một lần, giá trị nguyên văn.
  Future<void> updateValues(
    String id,
    Map<String, List<List<Object?>>> ranges,
  ) async {
    if (ranges.isEmpty) return;
    await sendJson(
      'POST',
      _sheet(id, '/values:batchUpdate'),
      json: <String, dynamic>{
        'valueInputOption': 'RAW',
        'data': <Map<String, dynamic>>[
          for (final MapEntry(key: range, value: values) in ranges.entries)
            <String, dynamic>{'range': range, 'values': values},
        ],
      },
    );
  }

  /// Thoát dấu nháy cho cú pháp `q` của Drive.
  static String quote(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  static String _errorText(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final error = decoded is Map ? decoded['error'] : null;
      if (error is Map && error['message'] != null) {
        return error['message'].toString();
      }
    } catch (_) {}
    return 'HTTP ${response.statusCode}';
  }

  void dispose() {
    if (_ownsClient) _http.close();
  }
}
