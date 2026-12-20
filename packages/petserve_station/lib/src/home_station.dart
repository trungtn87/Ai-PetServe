import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'app_watch.dart';
import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'station_platform.dart';
import 'wake_on_lan.dart';
import 'zdesk_protocol.dart';

const int _maxBody = 16 * 1024;
const int _skewMs = 120 * 1000;
const Duration pairingWindow = Duration(minutes: 5);
const int maxStationClients = 5;

/// Một việc trạm đã làm (bật máy, xem màn hình, mở app, chạm, bấm nút).
class StationEvent {
  const StationEvent({required this.at, required this.from, required this.ok, this.detail, this.action = 'wake'});

  final DateTime at;
  final String from;
  final bool ok;
  final String? detail;

  /// 'wake' (bật máy) hoặc 'screen' (điều khiển app). Với 'screen', [detail] là việc đã làm.
  final String action;

  String get title {
    if (action == 'screen') return ok ? detail ?? 'Điều khiển app' : 'Không làm được: ${detail ?? 'điều khiển app'}';
    return ok ? 'Đã gửi lệnh bật máy' : 'Gửi lệnh bật máy lỗi';
  }
}

class _StationError implements Exception {
  const _StationError(this.code, this.message, this.status, {this.suspicious = true});

  final String code;
  final String message;
  final int status;

  /// Lỗi đáng ngờ (sai chữ ký, gói lạ…) mới tính vào khóa 1 phút. Lỗi màn hình như
  /// "đang mở app khác" thì không.
  final bool suspicious;
}

/// Chế độ "Trạm ở nhà": điện thoại phụ nhận lệnh có chữ ký qua Tailscale và gửi gói
/// Wake-on-LAN vào mạng nhà. Cùng giao thức với Z Desk. Lệnh: status, wake,
/// watch.status (app tự gửi SMS trên trạm còn chạy không, chỉ có giờ và số đếm), và R2:
/// screen.view, screen.open, screen.tap, screen.press (xem và chạm vào đúng app đang theo dõi).
class HomeStation {
  HomeStation({
    required this.store,
    this.sender = const UdpWakeSender(),
    this.watch,
    this.screen,
    this.openSettle = const Duration(milliseconds: 1800),
    this.tapSettle = const Duration(milliseconds: 900),
    int Function()? now,
  }) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final RemoteDesktopStore store;
  final WakeSender sender;
  final AppWatchPlatform? watch;
  final ScreenControlPlatform? screen;

  /// Chờ app mở xong, hoặc màn hình đổi sau khi chạm, rồi mới chụp.
  final Duration openSettle;
  final Duration tapSettle;
  final int Function() _now;

  final StreamController<StationEvent> _events = StreamController<StationEvent>.broadcast();
  final Map<String, int> _seen = <String, int>{};
  final Map<String, List<int>> _failures = {};
  final Map<String, int> _lockedUntil = {};
  late RemoteDesktopState _state;
  int _revision = -1;
  bool _pairing = false;
  bool _screenBusy = false;
  late int _startedAt;
  late int _replayNotBefore;
  Future<void> _pendingWrite = Future<void>.value();
  HttpServer? _server;

  Stream<StationEvent> get events => _events.stream;
  bool get running => _server != null;
  int? get port => _server?.port;
  String? get host => _server?.address.address;

  // Gỡ máy, đổi app theo dõi hay mở mã mới đều làm mất hiệu lực bản cũ.
  Future<void> _refreshState() async {
    while (_revision != store.revision) {
      final revision = store.revision;
      final state = await store.load();
      if (store.revision != revision) continue;
      _state = state;
      _revision = revision;
    }
  }

  Future<void> start({InternetAddress? address, int port = stationDefaultPort}) async {
    if (_server != null) return;
    final host = address?.address ?? await findTailscaleAddress();
    if (host == null || (!isTailscaleAddress(host) && address != InternetAddress.loopbackIPv4)) {
      throw StateError('Trạm cần địa chỉ IPv4 Tailscale.');
    }
    await _refreshState();
    _replayNotBefore = await store.readReplayNotBefore();
    _startedAt = max(_now(), _replayNotBefore);
    await _remember(_startedAt);
    final server = await HttpServer.bind(InternetAddress(host), port);
    _server = server;
    unawaited(server.forEach((request) => _handle(request, server)));
  }

  Future<void> stop() async {
    final server = _server;
    if (server == null) return;
    _server = null;
    await server.close(force: true);
    await _remember(_now());
  }

  // Ghi tuần tự trước khi thi hành, kể cả khi giờ điện thoại đi trước trạm.
  // Chỉ áp dụng mốc này ở phiên sau để các lệnh đồng thời không chặn nhau.
  Future<void> _remember(int timestamp) {
    final write = _pendingWrite.then((_) async {
      if (timestamp <= _replayNotBefore) return;
      await store.saveReplayNotBefore(timestamp);
      _replayNotBefore = timestamp;
    });
    _pendingWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
  }

  /// Mở cửa ghép cặp 5 phút. Trả về nội dung mã QR để điện thoại chính quét.
  Future<PairingCode> openPairing({required String host, required String name, int? port}) async {
    if (host != this.host) throw StateError('IP trạm đã đổi. Tắt và bật lại trạm.');
    final state = await store.load();
    final token = newRequestId();
    state.stationToken = token;
    state.stationTokenExpiresAt = _now() + pairingWindow.inMilliseconds;
    await store.save(state);
    await _refreshState();
    return PairingCode(
      kind: PairingCode.stationKind,
      name: name,
      host: host,
      port: port ?? this.port ?? stationDefaultPort,
      token: token,
      peerKey: await state.keys.signPublicKey(),
    );
  }

  Future<void> _handle(HttpRequest request, HttpServer server) async {
    final response = request.response;
    final remote = request.connectionInfo?.remoteAddress;
    final testLoopback = server.address == InternetAddress.loopbackIPv4;
    if (remote == null || (testLoopback ? !remote.isLoopback : !isTailscaleAddress(remote.address))) {
      await _send(response, 403, <String, Object?>{'ok': false});
      return;
    }
    final ip = remote.address;
    var re = request.uri.path == '/v1/pair' ? 'pair' : 'unknown';
    var verified = false;
    try {
      if (request.method == 'GET' && request.uri.path == '/v1/ping') {
        await _send(response, 200, <String, Object?>{'ok': true, 'kind': PairingCode.stationKind, 'v': zdeskProtocolVersion});
        return;
      }
      if (request.method != 'POST' || (request.uri.path != '/v1/pair' && request.uri.path != '/v1/command')) {
        await _send(response, 404, <String, Object?>{'ok': false});
        return;
      }
      final body = await _readBody(request);
      if (_server != server) return;
      final envelope = Envelope.tryParse(_decode(body));
      if (envelope == null) throw const _StationError('BAD_REQUEST', 'Gói không đúng dạng.', 400);
      final peek = peekPayload(envelope);
      final deviceId = peek?['deviceId'];
      await _refreshState();
      final client = _state.stationClients.where((c) => c.id == deviceId).firstOrNull;
      final locked = _now() < (_lockedUntil[ip] ?? 0);
      final pairing = request.uri.path == '/v1/pair';
      Map<String, Object?>? data;
      if (client != null && (!pairing || locked)) {
        data = await openEnvelope(envelope, client.signKey);
        verified = data != null;
      }
      if (_server != server) return;
      if (locked && !verified) throw _rateLimited;
      final Map<String, Object?> reply;
      if (pairing) {
        reply = await _pair(envelope, peek);
      } else {
        if (deviceId is! String) throw const _StationError('BAD_REQUEST', 'Gói lệnh không đúng dạng.', 400);
        if (client == null) throw const _StationError('UNKNOWN_DEVICE', 'Điện thoại này chưa ghép với trạm.', 401);
        if (data == null) throw const _StationError('BAD_SIGNATURE', 'Chữ ký không đúng.', 401);
        reply = await _command(data, client, (id) => re = id);
      }
      await _reply(response, 200, reply);
    } on _StationError catch (e) {
      final error = !verified && _now() < (_lockedUntil[ip] ?? 0) ? _rateLimited : e;
      if (!verified && error.suspicious && error.status != 429) _fail(ip);
      await _reply(response, error.status, <String, Object?>{
        're': re,
        'ok': false,
        'error': <String, String>{'code': error.code, 'message': error.message},
      });
    } on Object {
      if (!verified) _fail(ip);
      await _reply(response, 500, <String, Object?>{
        're': re,
        'ok': false,
        'error': const <String, String>{'code': 'COMMAND_FAILED', 'message': 'Trạm gặp lỗi.'},
      });
    }
  }

  Future<Map<String, Object?>> _pair(Envelope envelope, Map<String, Object?>? data) async {
    final server = _server;
    if (data == null || data['v'] != zdeskProtocolVersion || data['kind'] != 'pair') {
      throw const _StationError('BAD_REQUEST', 'Gói ghép cặp không đúng dạng.', 400);
    }
    final token = data['token'];
    final deviceId = data['deviceId'];
    final name = data['name'];
    final signKey = data['signKey'];
    final issuedAt = data['issuedAt'];
    if (token is! String || deviceId is! String || name is! String || signKey is! String || issuedAt is! int) {
      throw const _StationError('BAD_REQUEST', 'Gói ghép cặp thiếu trường.', 400);
    }
    if (await openEnvelope(envelope, signKey) == null) {
      throw const _StationError('BAD_SIGNATURE', 'Chữ ký không đúng.', 401);
    }
    _checkFresh(issuedAt);
    await _refreshState();
    final expected = _state.stationToken;
    final expires = _state.stationTokenExpiresAt ?? 0;
    if (_server != server || _pairing || expected == null || _now() > expires || !_sameToken(expected, token)) {
      throw const _StationError('PAIRING_CLOSED', 'Mã ghép cặp đã hết hạn. Mở lại mã QR trên trạm.', 403);
    }
    final state = RemoteDesktopState.fromJson(_state.toJson())!;
    state.stationToken = null;
    state.stationTokenExpiresAt = null;
    state.stationClients.removeWhere((c) => c.id == deviceId);
    if (state.stationClients.length >= maxStationClients) {
      throw const _StationError('BUSY', 'Trạm đã ghép đủ 5 điện thoại. Gỡ bớt trên trạm rồi ghép lại.', 409);
    }
    state.stationClients.add(StationClient(id: deviceId, name: name.length > 60 ? name.substring(0, 60) : name, signKey: signKey));
    // Chỉ một yêu cầu được dùng mã, kể cả khi hai lần quét tới cùng lúc.
    _pairing = true;
    try {
      await store.save(state);
      await _refreshState();
    } finally {
      _pairing = false;
    }
    return <String, Object?>{'kind': 'result', 're': 'pair', 'ok': true, 'at': _now(), 'result': <String, Object?>{'paired': true}};
  }

  Future<Map<String, Object?>> _command(Map<String, Object?> data, StationClient client, void Function(String id) onId) async {
    final server = _server;
    final id = data['id'];
    final issuedAt = data['issuedAt'];
    final action = data['action'];
    if (data['kind'] != 'command' || id is! String || id.isEmpty || id.length > 64 || issuedAt is! int || action is! String) {
      throw const _StationError('BAD_REQUEST', 'Gói lệnh thiếu trường.', 400);
    }
    onId(id);
    _checkFresh(issuedAt);
    _checkReplay('${client.id}:$id');
    await _remember(issuedAt + 1);
    await _refreshState();
    if (_server != server) throw const _StationError('STALE', 'Trạm đã dừng.', 401);
    final state = _state;
    if (!state.stationClients.any((c) => c.id == client.id && c.signKey == client.signKey)) {
      throw const _StationError('UNKNOWN_DEVICE', 'Điện thoại này chưa ghép với trạm.', 401);
    }
    switch (action) {
      case 'status':
        return _result(id, <String, Object?>{'station': true, 'clients': state.stationClients.length});
      case 'wake':
        final wake = data['wake'];
        final mac = wake is Map ? wake['mac'] : null;
        final broadcast = wake is Map ? wake['broadcast'] : null;
        if (mac is! String || !isValidMac(mac) || broadcast is! String || InternetAddress.tryParse(broadcast)?.type != InternetAddressType.IPv4) {
          throw const _StationError('BAD_REQUEST', 'Thiếu địa chỉ card mạng của máy tính.', 400);
        }
        try {
          final sent = await sender.send(mac, broadcast);
          _events.add(StationEvent(at: DateTime.now(), from: client.name, ok: true));
          return _result(id, <String, Object?>{'sent': sent});
        } on Object catch (e) {
          _events.add(StationEvent(at: DateTime.now(), from: client.name, ok: false, detail: '$e'));
          throw const _StationError('COMMAND_FAILED', 'Trạm không gửi được gói bật máy vào mạng nhà.', 500);
        }
      case 'watch.status':
        final platform = watch;
        if (platform == null) throw const _StationError('UNKNOWN_ACTION', 'Trạm này chưa theo dõi được app.', 400);
        final report = await buildWatchReport(state, platform, _now());
        return _result(id, <String, Object?>{'watch': report.toJson()});
      case 'screen.view':
      case 'screen.open':
      case 'screen.tap':
      case 'screen.press':
        final frame = await _screen(action, data, state, client.name);
        return _result(id, <String, Object?>{'screen': frame.toJson()});
      default:
        throw const _StationError('UNKNOWN_ACTION', 'Trạm chỉ nhận lệnh bật máy, xem app gửi SMS và điều khiển app đó.', 400);
    }
  }

  /// Giữ khóa cả lúc chờ app đổi màn hình, chụp lại ảnh và đọc nút.
  Future<ScreenFrame> _screen(String action, Map<String, Object?> data, RemoteDesktopState state, String from) async {
    if (_screenBusy) {
      throw const _StationError('BUSY', 'Trạm đang xử lý lệnh màn hình khác. Thử lại sau.', 409, suspicious: false);
    }
    _screenBusy = true;
    try {
      return await _runScreen(action, data, state, from);
    } finally {
      _screenBusy = false;
    }
  }

  Future<ScreenFrame> _runScreen(String action, Map<String, Object?> data, RemoteDesktopState state, String from) async {
    final platform = screen;
    if (platform == null) throw const _StationError('UNKNOWN_ACTION', 'Trạm này chưa điều khiển được app.', 400);
    final package = state.watchPackage;
    if (package == null) {
      throw const _StationError('NO_APP', 'Trạm chưa chọn app theo dõi. Chọn app trên trạm trước.', 409, suspicious: false);
    }
    final label = state.watchLabel ?? package;
    switch (action) {
      case 'screen.open':
        _done(from, 'Mở $label', await platform.openApp(package), label);
        await Future<void>.delayed(openSettle);
      case 'screen.tap':
        final x = data['x'];
        final y = data['y'];
        if (x is! num || y is! num || !(x >= 0 && x <= 1) || !(y >= 0 && y <= 1)) {
          throw const _StationError('BAD_REQUEST', 'Điểm chạm không hợp lệ.', 400);
        }
        final where = 'Chạm ${(x * 100).round()}% ngang, ${(y * 100).round()}% dọc trên $label';
        _done(from, where, await platform.tap(package, x.toDouble(), y.toDouble()), label);
        await Future<void>.delayed(tapSettle);
      case 'screen.press':
        final text = data['text'];
        if (text is! String || text.trim().isEmpty || text.length > 80) {
          throw const _StationError('BAD_REQUEST', 'Thiếu tên nút.', 400);
        }
        _done(from, 'Bấm nút "$text" trên $label', await platform.press(package, text), label);
        await Future<void>.delayed(tapSettle);
    }
    var (shot, code) = await platform.capture(package);
    if (code == 'BUSY') {
      // Android cho chụp tối đa khoảng 1 lần mỗi giây.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      (shot, code) = await platform.capture(package);
    }
    // Nếu cửa sổ đổi khi đọc nút thì bỏ cả ảnh. Mỗi lệnh chỉ ghi một việc.
    final (buttons, error) = code == null && shot != null
        ? await platform.buttons(package)
        : (const <ScreenButton>[], code ?? 'FAILED');
    if (action == 'screen.view') {
      _done(from, 'Xem màn hình $label', error, label);
    } else {
      _screenCheck(error, label);
    }
    return ScreenFrame(jpeg: shot!.jpeg, width: shot.width, height: shot.height, buttons: buttons, at: _now());
  }

  void _done(String from, String what, String? code, String label) {
    _events.add(StationEvent(at: DateTime.now(), from: from, ok: code == null, detail: what, action: 'screen'));
    _screenCheck(code, label);
  }

  void _screenCheck(String? code, String label) {
    if (code == null) return;
    throw switch (code) {
      'OFF' => const _StationError('SCREEN_OFF', 'Trạm chưa bật Trợ năng cho PetServe Z. Bật trong Cài đặt của trạm.', 409, suspicious: false),
      'LOCKED' => const _StationError('SCREEN_LOCKED', 'Màn hình trạm đang khóa bằng mã. Bỏ mã khóa hoặc đổi sang vuốt để mở.', 409, suspicious: false),
      'UNVERIFIED_LOCK' => _StationError('SCREEN_LOCKED', 'Không xác nhận được $label sau màn hình khóa. Mở khóa trực tiếp trên trạm rồi thử lại.', 409, suspicious: false),
      'OTHER_APP' => _StationError('OTHER_APP', 'Trên trạm đang hiện app khác, không phải $label. Bấm Mở app để đưa $label lên.', 409, suspicious: false),
      'NOT_INSTALLED' => _StationError('NOT_INSTALLED', 'App $label không còn trên trạm.', 404, suspicious: false),
      'NO_BUTTON' => const _StationError('NO_BUTTON', 'Không thấy nút đó trên màn hình. Làm mới rồi thử lại.', 404, suspicious: false),
      'OLD_ANDROID' => const _StationError('OLD_ANDROID', 'Trạm cần Android 11 trở lên để chụp màn hình.', 409, suspicious: false),
      'BUSY' => const _StationError('BUSY', 'Trạm vừa chụp xong, thử lại sau 1 giây.', 409, suspicious: false),
      _ => const _StationError('COMMAND_FAILED', 'Trạm không làm được việc này.', 500, suspicious: false),
    };
  }

  Map<String, Object?> _result(String id, Map<String, Object?> result) =>
      <String, Object?>{'kind': 'result', 're': id, 'ok': true, 'at': _now(), 'result': result};

  void _checkFresh(int issuedAt) {
    final now = _now();
    if (issuedAt < _startedAt || (now - issuedAt).abs() > _skewMs) {
      throw const _StationError('STALE', 'Giờ trên hai điện thoại lệch nhau hoặc lệnh đã cũ.', 401);
    }
  }

  void _checkReplay(String key) {
    final now = _now();
    _seen.removeWhere((_, at) => now - at > 2 * _skewMs);
    if (_seen.containsKey(key)) throw const _StationError('REPLAY', 'Lệnh này đã được dùng.', 409);
    _seen[key] = now;
  }

  static const _rateLimited = _StationError('RATE_LIMITED', 'Quá nhiều lệnh sai, thử lại sau 1 phút.', 429);

  void _fail(String ip) {
    final now = _now();
    _lockedUntil.removeWhere((_, until) => until <= now);
    _failures.removeWhere((_, times) => now - times.last > 60000);
    final times = _failures.putIfAbsent(ip, () => <int>[]);
    times
      ..removeWhere((at) => now - at > 60 * 1000)
      ..add(now);
    if (times.length >= 10) {
      _lockedUntil[ip] = now + 60 * 1000;
      _failures.remove(ip);
    }
  }

  /// So sánh không lộ thời gian theo vị trí ký tự sai.
  static bool _sameToken(String a, String b) {
    final x = utf8.encode(a);
    final y = utf8.encode(b);
    var diff = x.length ^ y.length;
    for (var i = 0; i < x.length; i++) {
      diff |= x[i] ^ (i < y.length ? y[i] : 0);
    }
    return diff == 0;
  }

  Object? _decode(List<int> body) {
    try {
      return jsonDecode(utf8.decode(body));
    } on Object {
      throw const _StationError('BAD_REQUEST', 'Gói không phải JSON.', 400);
    }
  }

  Future<List<int>> _readBody(HttpRequest request) async {
    final out = <int>[];
    await for (final chunk in request) {
      out.addAll(chunk);
      if (out.length > _maxBody) throw const _StationError('BAD_REQUEST', 'Gói quá lớn.', 413);
    }
    return out;
  }

  Future<void> _reply(HttpResponse response, int status, Map<String, Object?> payload) async {
    final full = <String, Object?>{'v': zdeskProtocolVersion, 'kind': 'result', 're': payload['re'] ?? '', 'at': _now(), ...payload};
    final envelope = await signEnvelope(_state.keys, full);
    await _send(response, status, envelope.toJson());
  }

  Future<void> _send(HttpResponse response, int status, Map<String, Object?> body) async {
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await response.close();
  }
}
