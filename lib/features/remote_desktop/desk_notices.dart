import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'remote_desktop_store.dart';
import 'zdesk_client.dart';

/// Một thông báo từ máy tính (Z Stock, script, AI của Z Desk). Chỉ là chữ: không mở link, không chạy lệnh.
class DeskNotice {
  const DeskNotice({
    required this.id,
    required this.source,
    required this.urgent,
    required this.title,
    required this.body,
    required this.at,
    this.count = 1,
  });

  final String id;
  final String source;
  final bool urgent;
  final String title;
  final String body;

  /// Lúc tin được phép hiện (ms), theo đồng hồ máy tính.
  final int at;
  final int count;

  static String _clean(Object? v, int max) {
    final flat = (v is String ? v : '').replaceAll(RegExp(r'[\u0000-\u001f\u007f]+'), ' ').trim();
    return flat.length <= max ? flat : '${flat.substring(0, max - 1)}…';
  }

  /// Đọc tin từ máy tính hoặc từ tệp lưu, bỏ qua tin hỏng. Cắt độ dài lần nữa để không tin vào phía gửi.
  static DeskNotice? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final at = json['hienLuc'] ?? json['at'];
    if (id is! String || id.isEmpty || id.length > 64 || at is! num ||
        !at.isFinite || at < 0 || at > 8640000000000000) {
      return null;
    }
    final title = _clean(json['tieuDe'] ?? json['title'], 60);
    if (title.isEmpty) return null;
    final count = json['soLan'] ?? json['count'];
    return DeskNotice(
      id: id,
      source: _clean(json['nguon'] ?? json['source'], 32),
      urgent: (json['muc'] ?? (json['urgent'] == true ? 'gap' : 'thuong')) == 'gap',
      title: title,
      body: _clean(json['noiDung'] ?? json['body'], 300),
      at: at.toInt(),
      count: count is int && count > 0 ? count : 1,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'source': source,
        'urgent': urgent,
        'title': title,
        'body': body,
        'at': at,
        'count': count,
      };
}

/// Hộp "Thông báo từ PC": lấy tin từ Z Desk, lưu trên máy (7 ngày), hiện thành thông báo Android.
/// Không đẩy lên Drive, không gửi cho AI. Dùng chung tệp giữa app và việc nền, nên luôn đọc lại tệp trước khi sửa.
class DeskNotices extends ChangeNotifier {
  static final instance = DeskNotices._();
  DeskNotices._()
      : store = const SecureRemoteDesktopStore(),
        testRoot = null,
        _command = null,
        _show = null,
        _testLoopback = false,
        _now = DateTime.now;

  @visibleForTesting
  DeskNotices.forTesting({
    required this.store,
    required this.testRoot,
    this._command,
    this._show,
    DateTime Function()? now,
  })  : _testLoopback = true,
        _now = now ?? DateTime.now;

  static const native = MethodChannel('petserve/transfers');
  static const keep = Duration(days: 7);
  static const maxKept = 200;
  static const maxPerFetch = 50;
  static const maxShown = 5;

  final RemoteDesktopStore store;
  final Directory? testRoot;
  final Future<Map<String, dynamic>> Function(String, Map<String, Object?>)? _command;
  final Future<void> Function(DeskNotice, {String? summary})? _show;
  final bool _testLoopback;
  final DateTime Function() _now;
  late final ZDeskClient _client = ZDeskClient(store: store, allowLoopbackForTesting: _testLoopback);

  List<DeskNotice> items = <DeskNotice>[];
  bool _busy = false;

  Future<File> _file() async {
    final dir = testRoot ?? await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File(p.join(dir.path, 'desk-notices.json'));
  }

  /// Đọc lại tệp, bỏ tin quá 7 ngày. Dùng khi mở màn danh sách.
  Future<void> reload() async {
    items = await _read();
    notifyListeners();
  }

  Future<List<DeskNotice>> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return <DeskNotice>[];
      final json = jsonDecode(await file.readAsString());
      final rows = json is Map ? json['notices'] : null;
      final cutoff = _now().subtract(keep).millisecondsSinceEpoch;
      final list = <DeskNotice>[
        for (final row in rows is List ? rows : const <Object?>[])
          if (DeskNotice.tryParse(row) case final n? when n.at >= cutoff) n,
      ]..sort((a, b) => a.at.compareTo(b.at));
      return list.length > maxKept ? list.sublist(list.length - maxKept) : list;
    } on Object {
      return <DeskNotice>[];
    }
  }

  Future<void> _write(List<DeskNotice> list) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(<String, Object?>{'v': 1, 'notices': list.map((n) => n.toJson()).toList()}), flush: true);
    await tmp.rename(file.path);
  }

  Future<void> remove(String id) async {
    final list = await _read();
    await _write(list.where((n) => n.id != id).toList());
    await reload();
  }

  Future<void> clear() async {
    await _write(<DeskNotice>[]);
    await reload();
  }

  Future<Map<String, dynamic>> _call(PairedPeer peer, String action, Map<String, Object?> params) async {
    if (_command != null) return _command(action, params);
    final r = await _client.command(peer, action, extra: <String, Object?>{'params': params});
    if (!r.ok) throw StateError(r.message ?? 'Z Desk chưa phản hồi.');
    return Map<String, dynamic>.from(r.result! as Map);
  }

  Future<bool> _stillPaired(PairedPeer peer) async {
    final state = await store.load();
    return state.role == RemoteRole.main && state.desk?.peerKey == peer.peerKey;
  }

  /// Hỏi Z Desk tin mới, lưu, hiện thông báo rồi báo đã nhận. Không bao giờ ném lỗi: lỗi mạng chờ lần sau.
  /// Trả về số tin mới. Chưa ghép máy tính thì không hỏi gì.
  Future<int> fetch() async {
    if (_busy) return 0;
    _busy = true;
    try {
      final state = await store.load();
      final peer = state.desk;
      if (peer == null || state.role != RemoteRole.main) return 0;
      final previous = await _read();
      // Lùi 1 phút so với tin mới nhất đã có; tin lặp được loại theo mã.
      final since = previous.isEmpty ? 0 : math.max(0, previous.last.at - 60000);
      final reply = await _call(peer, 'notice.list', <String, Object?>{'since': since});
      final rows = reply['notices'];
      if (rows is! List || rows.isEmpty || !await _stillPaired(peer)) return 0;
      // Trong khi chờ PC, người dùng có thể đã xóa tin hoặc việc nền đã lưu tin mới.
      final kept = await _read();
      final cutoff = _now().subtract(keep).millisecondsSinceEpoch;
      final known = {for (final n in previous) n.id, for (final n in kept) n.id};
      final ackIds = <String>[];
      final fresh = <DeskNotice>[];
      for (final row in rows.take(maxPerFetch)) {
        final n = DeskNotice.tryParse(row);
        if (n == null) continue;
        ackIds.add(n.id);
        if (n.at >= cutoff && known.add(n.id)) fresh.add(n);
      }
      if (fresh.isNotEmpty) {
        final all = <DeskNotice>[...kept, ...fresh]..sort((a, b) => a.at.compareTo(b.at));
        await _write(all.length > maxKept ? all.sublist(all.length - maxKept) : all);
        items = await _read();
        notifyListeners();
        await _notify(fresh);
      }
      if (ackIds.isNotEmpty && await _stillPaired(peer)) {
        try {
          await _call(peer, 'notice.ack', <String, Object?>{'ids': ackIds});
        } on Object {
          // Chưa báo nhận được thì lần sau Z Desk gửi lại, tin trùng mã bị bỏ.
        }
      }
      return fresh.length;
    } on Object {
      return 0;
    } finally {
      _busy = false;
    }
  }

  Future<void> _notify(List<DeskNotice> fresh) async {
    final shown = fresh.reversed.take(maxShown).toList().reversed.toList();
    for (final n in shown) {
      await _post(n);
    }
    final rest = fresh.length - shown.length;
    if (rest > 0) {
      await _post(
        DeskNotice(id: 'more-${_now().millisecondsSinceEpoch}', source: 'z-desk', urgent: false, title: 'Còn $rest thông báo từ máy tính', body: 'Mở Máy tính › Thông báo từ PC để xem.', at: _now().millisecondsSinceEpoch),
      );
    }
  }

  Future<void> _post(DeskNotice n) async {
    try {
      if (_show != null) {
        await _show(n);
        return;
      }
      await native.invokeMethod<void>('notice', <String, Object?>{'id': n.id, 'title': n.title, 'body': n.body, 'urgent': n.urgent});
    } on Object {
      // Thiếu quyền thông báo hay không phải Android: tin vẫn nằm trong danh sách.
    }
  }
}
