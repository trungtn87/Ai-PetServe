import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_watch.dart';
import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'zdesk_protocol.dart';

/// Kết quả một lệnh. `message` là câu tiếng Việt để hiện cho Owner.
class RemoteResult {
  const RemoteResult.ok(this.result)
      : ok = true,
        code = null,
        message = null;

  const RemoteResult.fail(this.code, this.message)
      : ok = false,
        result = null;

  final bool ok;
  final Object? result;
  final String? code;
  final String? message;
}

/// ID (và mật khẩu mới của RustDesk) nhận từ máy tính. Mật khẩu chỉ nằm trong bộ nhớ, không lưu.
/// UltraViewer không có mật khẩu ở đây: Owner dùng mật khẩu riêng tự đặt, Z Desk không đọc.
class RemoteCredentials {
  const RemoteCredentials({required this.provider, required this.id, this.password});

  final String provider;
  final String id;
  final String? password;
}

const String unreachableMessage =
    'Không nối được tới máy. Kiểm tra Tailscale đang bật trên cả hai máy và Z Desk đang chạy.';

/// Gửi lệnh có chữ ký tới Z Desk hoặc trạm ở nhà, và kiểm tra chữ ký của câu trả lời.
class ZDeskClient {
  ZDeskClient({
    required this.store,
    this.allowLoopbackForTesting = false,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
    int Function()? now,
  })  : _http = httpClient ?? http.Client(),
        _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final RemoteDesktopStore store;
  final bool allowLoopbackForTesting;
  final Duration timeout;
  final http.Client _http;
  final int Function() _now;

  void close() => _http.close();

  bool _allowed(String host) => PairingCode.allowsHost(host, allowLoopbackForTesting: allowLoopbackForTesting);

  static const _invalidHost = RemoteResult.fail('INVALID_HOST', 'Địa chỉ máy phải là IP Tailscale. Hãy quét lại mã QR.');

  Future<http.Response> _send(http.Request request) async {
    // Không đi theo chuyển hướng ra khỏi máy đã xác nhận.
    request.followRedirects = false;
    return http.Response.fromStream(await _http.send(request));
  }

  Future<bool> ping(PairedPeer peer) async {
    if (!_allowed(peer.host)) return false;
    try {
      final res = await _send(http.Request('GET', peer.baseUri.replace(path: '/v1/ping'))).timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } on Object {
      return false;
    }
  }

  /// Ghép cặp theo mã QR. Máy tính lưu vào `desk`, trạm ở nhà lưu vào `station`.
  Future<RemoteResult> pair(PairingCode code, {required String phoneName}) async {
    if (!_allowed(code.host)) return _invalidHost;
    final state = await store.load();
    final peer = PairedPeer(
      name: code.name,
      host: code.host,
      port: code.port,
      peerKey: code.peerKey,
      wakeMac: code.wakeMac,
      wakeBroadcast: code.wakeBroadcast,
    );
    final envelope = await signEnvelope(state.keys, <String, Object?>{
      'v': zdeskProtocolVersion,
      'kind': 'pair',
      'token': code.token,
      'deviceId': state.deviceId,
      'name': phoneName,
      'signKey': await state.keys.signPublicKey(),
      'issuedAt': _now(),
    });
    final reply = await _post(peer, '/v1/pair', envelope, expectRe: 'pair');
    if (!reply.ok) return reply;
    if (code.isDesk) {
      state.desk = peer;
    } else {
      state.station = peer;
    }
    await store.save(state);
    return reply;
  }

  Future<RemoteResult> command(PairedPeer peer, String action, {Map<String, Object?> extra = const <String, Object?>{}}) async {
    if (!_allowed(peer.host)) return _invalidHost;
    final state = await store.load();
    final id = newRequestId();
    final envelope = await signEnvelope(state.keys, <String, Object?>{
      'v': zdeskProtocolVersion,
      'kind': 'command',
      'id': id,
      'deviceId': state.deviceId,
      'issuedAt': _now(),
      'action': action,
      ...extra,
    });
    return _post(peer, '/v1/command', envelope, expectRe: id);
  }

  /// Mở UltraViewer (hoặc RustDesk) trên máy tính, nhận ID đã gói kín.
  Future<(RemoteCredentials?, RemoteResult)> openRemote(PairedPeer desk) async {
    final state = await store.load();
    final reply = await command(desk, 'remote.open', extra: <String, Object?>{'replyKey': await state.keys.agreePublicKey()});
    if (!reply.ok) return (null, reply);
    try {
      final result = reply.result! as Map;
      final opened = jsonDecode(utf8.decode(await openSealed(state.keys, (result['secret']! as Map).cast<String, Object?>())));
      return (
        RemoteCredentials(
          provider: result['provider'] as String? ?? 'ultraviewer',
          id: (opened as Map)['id'] as String,
          password: opened['password'] as String?,
        ),
        reply,
      );
    } on Object {
      return (null, const RemoteResult.fail('BAD_REPLY', 'Không mở được gói ID. Thử ghép cặp lại máy tính.'));
    }
  }

  /// Nhờ trạm ở nhà gửi gói bật máy tới card mạng của máy tính.
  Future<RemoteResult> wakeViaStation(PairedPeer station, PairedPeer desk) {
    final mac = desk.wakeMac;
    if (mac == null) {
      return Future<RemoteResult>.value(const RemoteResult.fail(
        'NO_MAC',
        'Chưa biết địa chỉ card mạng dây của máy tính. Ghi remote.wakeMac trong cấu hình Z Desk rồi ghép cặp lại.',
      ));
    }
    return command(station, 'wake', extra: <String, Object?>{
      'wake': <String, String>{'mac': mac, 'broadcast': desk.wakeBroadcast ?? '255.255.255.255'},
    });
  }

  /// Hỏi trạm ở nhà về app tự gửi SMS.
  Future<(WatchReport?, RemoteResult)> watchStatus(PairedPeer station) async {
    final reply = await command(station, 'watch.status');
    if (!reply.ok) return (null, reply);
    final result = reply.result;
    final report = result is Map ? WatchReport.fromJson(result['watch']) : null;
    if (report == null) return (null, const RemoteResult.fail('BAD_REPLY', 'Trạm trả lời thiếu phần app gửi SMS.'));
    return (report, reply);
  }

  /// R2: nhờ trạm xem, mở, chạm hoặc bấm nút trên app đang theo dõi. Trạm trả về ảnh màn hình mới.
  Future<(ScreenFrame?, RemoteResult)> screen(PairedPeer station, String action, {Map<String, Object?> extra = const <String, Object?>{}}) async {
    final reply = await command(station, action, extra: extra);
    if (!reply.ok) return (null, reply);
    final result = reply.result;
    final frame = result is Map ? ScreenFrame.fromJson(result['screen']) : null;
    if (frame == null) return (null, const RemoteResult.fail('BAD_REPLY', 'Trạm trả lời thiếu ảnh màn hình.'));
    return (frame, reply);
  }

  Future<RemoteResult> _post(PairedPeer peer, String path, Envelope envelope, {required String expectRe}) async {
    http.Response res;
    try {
      final request = http.Request('POST', peer.baseUri.replace(path: path))
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode(envelope.toJson());
      res = await _send(request).timeout(timeout);
    } on TimeoutException {
      return const RemoteResult.fail('UNREACHABLE', unreachableMessage);
    } on Object {
      return const RemoteResult.fail('UNREACHABLE', unreachableMessage);
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } on Object {
      return RemoteResult.fail('BAD_REPLY', 'Máy trả lời lạ (mã ${res.statusCode}).');
    }
    final reply = Envelope.tryParse(json);
    final data = reply == null ? null : await openEnvelope(reply, peer.peerKey);
    final re = data?['re'];
    if (data == null || data['kind'] != 'result' || (re != expectRe && !(data['ok'] == false && re == 'unknown'))) {
      return const RemoteResult.fail('BAD_REPLY', 'Câu trả lời không có chữ ký đúng của máy đã ghép cặp.');
    }
    if (data['ok'] == true) return RemoteResult.ok(data['result']);
    final error = data['error'];
    if (error is Map) {
      return RemoteResult.fail(error['code'] as String?, error['message'] as String? ?? 'Máy báo lỗi.');
    }
    return const RemoteResult.fail('BAD_REPLY', 'Máy báo lỗi không rõ.');
  }
}
