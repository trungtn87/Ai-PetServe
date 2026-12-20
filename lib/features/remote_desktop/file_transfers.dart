import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../music/local_music.dart';
import 'remote_desktop_store.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

typedef Transfer = Map<String, dynamic>;
const _block = 1024 * 1024;

class DeskTransfers extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = DeskTransfers._();
  DeskTransfers._() : _testLoopback = false;

  @visibleForTesting
  DeskTransfers.forTesting() : _testLoopback = true;

  final bool _testLoopback;
  static const native = MethodChannel('petserve/transfers');
  final store = const SecureRemoteDesktopStore();
  late final client = ZDeskClient(store: store, allowLoopbackForTesting: _testLoopback);
  final transport = http.Client();
  final items = <String, Transfer>{};
  String status = '';
  bool _running = false, _active = true;
  Timer? _timer;
  Future<void>? _init;
  late Directory root;
  final cancelled = <String>{};

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _timer ??= Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(sync()),
    );
    unawaited(sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) unawaited(sync());
  }

  Future<void> _load() async {
    root = await Directory(
      p.join((await getApplicationSupportDirectory()).path, 'desk-transfers'),
    ).create(recursive: true);
    await for (final dir in root.list()) {
      if (dir is! Directory) continue;
      final meta = File(p.join(dir.path, 'job.json'));
      if (await meta.exists()) {
        final e = jsonDecode(await meta.readAsString()) as Transfer;
        items[e['id'] as String] = e;
      }
    }
  }

  Future<void> ready() => _init ??= _load();
  Directory folder(String id) => Directory(p.join(root.path, id));
  Future<void> save(Transfer e) async {
    final id = e['id'] as String;
    final dir = await folder(id).create(recursive: true);
    final tmp = File(p.join(dir.path, '${const Uuid().v4()}.tmp'));
    await tmp.writeAsString(jsonEncode(e), flush: true);
    await tmp.rename(p.join(dir.path, 'job.json'));
    items[id] = e;
    notifyListeners();
  }

  Future<String> music(String url, {String? id}) async {
    await ready();
    final peer = (await store.load()).desk;
    if (peer == null) return 'Hãy ghép đôi điện thoại với Z Desk trước.';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !{
          'youtube.com',
          'www.youtube.com',
          'm.youtube.com',
          'music.youtube.com',
          'youtu.be',
        }.contains(uri.host)) {
      return 'Cần link HTTPS của một video YouTube.';
    }
    final videoId = uri.host == 'youtu.be'
        ? uri.pathSegments.firstOrNull
        : uri.path == '/watch'
        ? uri.queryParameters['v']
        : uri.pathSegments.length == 2 &&
              ['shorts', 'live'].contains(uri.pathSegments.first)
        ? uri.pathSegments.last
        : null;
    if (videoId == null || !RegExp(r'^[\w-]{11}$').hasMatch(videoId)) {
      return 'Cần link của một video YouTube cụ thể.';
    }
    final canonical = 'https://www.youtube.com/watch?v=$videoId';
    for (final old in items.values) {
      if (old['url'] != canonical ||
          old['peer'] != peer.peerKey ||
          old['state'] == 'cancelled') {
        continue;
      }
      if (old['state'] == 'done' &&
          (old['target'] == null ||
              !await LocalMusic.targetExists(old['target']))) {
        continue;
      }
      if (old['state'] == 'failed') {
        await retry(old);
      }
      return old['state'] == 'done'
          ? 'Bài này đã có trong Nhạc trên máy.'
          : 'Bài này đã có trong hàng chuyển.';
    }
    final jobId = id ?? const Uuid().v4();
    if (!items.containsKey(jobId)) {
      await save({
        'id': jobId,
        'peer': peer.peerKey,
        'name': 'Nhạc YouTube',
        'kind': 'music',
        'url': canonical,
        'state': 'request',
        'offset': 0,
      });
    }
    unawaited(sync());
    return 'Đã xếp hàng tải nhạc trên Z Desk. Xem tiến độ trong Chuyển tệp.';
  }

  Future<void> _outbox(PairedPeer peer) async {
    final dir = Directory((await native.invokeMethod<String>('outbox'))!);
    await for (final d in dir.list()) {
      final id = p.basename(d.path);
      if (d is! Directory || !_validId(id)) continue;
      if (items.containsKey(id)) continue;
      final link = File(p.join(d.path, 'youtube'));
      if (await link.exists()) {
        final message = await music(await link.readAsString(), id: id);
        if (!items.containsKey(id)) {
          status = message;
          await d.delete(recursive: true);
        }
        continue;
      }
      final file = File(p.join(d.path, 'data'));
      final raw = await File(p.join(d.path, 'name')).readAsString();
      var name = raw
          .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
          .replaceFirst(RegExp(r'[. ]+$'), '');
      if (name.length > 170) name = name.substring(0, 170).trimRight();
      if (name.isEmpty ||
          RegExp(
            r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
            caseSensitive: false,
          ).hasMatch(name)) {
        name = 'Tệp_$name';
      }
      await save({
        'id': id,
        'peer': peer.peerKey,
        'kind': 'upload',
        'state': 'request',
        'source': file.path,
        'name': name,
        'size': await file.length(),
        'sha': (await sha256.bind(file.openRead()).first).toString(),
        'offset': 0,
      });
    }
  }

  bool _validId(String id) => RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id);
  Future<Transfer> _command(
    PairedPeer peer,
    String action,
    Transfer params,
  ) async {
    final r = await client.command(peer, action, extra: {'params': params});
    if (!r.ok) throw StateError(r.message ?? 'Z Desk chưa phản hồi.');
    return Map<String, dynamic>.from(r.result as Map);
  }

  Future<Uint8List> _chunk(
    RemoteDesktopState state,
    PairedPeer peer,
    String id,
    int offset, [
    Uint8List? bytes,
  ]) async {
    final rid = newRequestId();
    final sig = await signEnvelope(state.keys, {
      'v': 1,
      'kind': 'command',
      'id': rid,
      'deviceId': state.deviceId,
      'issuedAt': DateTime.now().millisecondsSinceEpoch,
      'action': bytes == null ? 'file.read' : 'file.write',
      'params': {
        'id': id,
        'offset': offset,
        if (bytes != null) 'sha': sha256.convert(bytes).toString(),
      },
    });
    final response = await transport
        .post(
          peer.baseUri.replace(path: '/v1/file'),
          headers: {
            'x-zdesk-command': b64url(utf8.encode(jsonEncode(sig.toJson()))),
            'content-type': 'application/octet-stream',
          },
          body: bytes ?? Uint8List(0),
        )
        .timeout(const Duration(seconds: 45));
    final header = response.headers['x-zdesk-result'];
    final json = header == null
        ? jsonDecode(utf8.decode(response.bodyBytes))
        : jsonDecode(utf8.decode(fromB64url(header)));
    final envelope = Envelope.tryParse(json);
    final data = envelope == null
        ? null
        : await openEnvelope(envelope, peer.peerKey);
    if (data == null || data['re'] != rid || data['ok'] != true) {
      throw StateError('Z Desk chưa xác nhận phần tệp.');
    }
    final result = data['result'] as Map;
    if (bytes == null &&
        (header == null ||
            result['sha'] != sha256.convert(response.bodyBytes).toString() ||
            response.bodyBytes.isEmpty ||
            response.bodyBytes.length > _block)) {
      throw StateError('Dữ liệu nhận bị lỗi.');
    }
    if (bytes != null && result['offset'] != offset + bytes.length) {
      throw StateError('Vị trí nhận không khớp.');
    }
    return response.bodyBytes;
  }

  Future<void> sync() async {
    if (_running || !_active) return;
    _running = true;
    try {
      await ready();
      final state = await store.load(), peer = state.desk;
      if (peer == null || state.role != RemoteRole.main) {
        status = 'Hãy ghép đôi với Z Desk trong mục Máy tính.';
        return;
      }
      await _outbox(peer);
      final list = await _command(peer, 'file.list', {});
      status = 'Đã kết nối ${peer.name}';
      for (final row in list['entries'] as List) {
        final id = row['id'] as String;
        if (!_validId(id) ||
            items.containsKey(id) ||
            row['direction'] != 'offer') {
          continue;
        }
        await save({
          'id': id,
          'peer': peer.peerKey,
          'kind': 'offer',
          'name': p.basename(row['name'] as String),
          'state': 'offered',
          'offset': 0,
          'size': row['size'],
          'sha': row['sha'],
        });
      }
      for (final e in items.values.toList()) {
        if (!_active ||
            e['peer'] != peer.peerKey ||
            [
              'done',
              'offered',
              'failed',
              'cancelled',
              'save',
            ].contains(e['state'])) {
          continue;
        }
        try {
          await _step(state, peer, e, list['entries'] as List);
        } on SocketException {
          rethrow;
        } on TimeoutException {
          rethrow;
        } catch (error) {
          status = error.toString();
          e['error'] = status;
          await save(e);
        }
      }
    } catch (error) {
      status = error.toString();
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  Future<void> _step(
    RemoteDesktopState state,
    PairedPeer peer,
    Transfer e,
    List rows,
  ) async {
    final id = e['id'] as String;
    e.remove('error');
    if (e['state'] == 'cancel' || cancelled.contains(id)) {
      await _command(peer, 'file.cancel', {'id': id}).catchError((Object err) {
        if (err.toString().contains('Không tìm thấy')) {
          return <String, dynamic>{};
        }
        throw err;
      });
      e['state'] = 'cancelled';
      await save(e);
      await _clean(e);
      return;
    }
    if (e['state'] == 'ack') {
      await _command(peer, 'file.ack', {'id': id, 'sha': e['sha']});
      e['state'] = 'done';
      await save(e);
      await _clean(e);
      return;
    }
    if (e['kind'] == 'upload') {
      final start = await _command(peer, 'file.create', {
        'id': id,
        'name': e['name'],
        'size': e['size'],
        'sha': e['sha'],
      });
      if (start['state'] != 'done') {
        final f = await File(e['source'] as String).open();
        try {
          var offset = start['offset'] as int;
          await f.setPosition(offset);
          while (offset < e['size'] && _active && !cancelled.contains(id)) {
            final data = await f.read(_block);
            if (data.isEmpty) throw StateError('Tệp nguồn bị thiếu.');
            await _chunk(state, peer, id, offset, data);
            offset += data.length;
            e['offset'] = offset;
            notifyListeners();
          }
          if (!_active || cancelled.contains(id)) return;
        } finally {
          await f.close();
        }
        await _command(peer, 'file.finish', {'id': id});
      }
      e['state'] = 'done';
      await save(e);
      await _clean(e);
      return;
    }
    if (e['kind'] == 'music' && e['state'] != 'receive') {
      final row = rows.where((v) => v['id'] == id).firstOrNull;
      final r = row == null || e['state'] == 'request'
          ? await _command(peer, 'file.music', {'id': id, 'url': e['url']})
          : row;
      if (r['state'] == 'failed') {
        e['state'] = 'failed';
        e['error'] = r['error'];
        await save(e);
        return;
      }
      if (r['state'] != 'ready') {
        if (e['state'] != 'queued') {
          e['state'] = 'queued';
          await save(e);
        }
        return;
      }
      e.addAll({
        'name': p.basename(r['name'] as String),
        'sha': r['sha'],
        'size': r['size'],
        'state': 'receive',
      });
      await save(e);
    }
    final part = File(p.join(folder(id).path, 'part'));
    if (e['target'] != null &&
        await LocalMusic.targetExists(e['target']) &&
        !await part.exists()) {
      e['state'] = 'ack';
      await save(e);
      return;
    }
    final out = await part.open(mode: FileMode.append);
    try {
      var offset = await out.length();
      while (offset < e['size'] && _active && !cancelled.contains(id)) {
        final block = await _chunk(state, peer, id, offset);
        if (offset + block.length > e['size']) {
          throw StateError('Kích thước không khớp.');
        }
        await out.writeFrom(block);
        offset += block.length;
        e['offset'] = offset;
        notifyListeners();
      }
    } finally {
      await out.close();
    }
    if (!_active || cancelled.contains(id)) return;
    if ((await sha256.bind(part.openRead()).first).toString() != e['sha']) {
      await part.delete();
      throw StateError('Tệp sai mã kiểm tra, đang tải lại.');
    }
    if (e['kind'] == 'music') {
      final uri = Platform.isAndroid
          ? await LocalMusic.publicChannel.invokeMethod<String>('publish', {
              'id': id,
              'name': e['name'],
              'size': e['size'],
            })
          : null;
      if (uri != null) {
        e['target'] = uri;
        e['state'] = 'ack';
        e.remove('error');
        await save(e);
        await LocalMusic.instance.includeTracks([
          MusicTrack(uri, e['name'], Uri.parse(uri)),
        ]);
        return;
      }
      final library = await LocalMusic.library();
      var file = File(p.join(library.path, p.basename(e['name'])));
      var n = 2;
      while (await file.exists()) {
        file = File(
          p.join(
            library.path,
            '${p.basenameWithoutExtension(e['name'])} (${n++})${p.extension(e['name'])}',
          ),
        );
      }
      e['target'] = file.path;
      await save(e);
      await part.rename(file.path);
      await LocalMusic.instance.includeImported([file]);
      e['state'] = 'ack';
    } else {
      e['state'] = 'save';
    }
    await save(e);
  }

  Future<void> _clean(Transfer e) async {
    final part = File(p.join(folder(e['id']).path, 'part'));
    if (await part.exists()) await part.delete();
    final out = await native.invokeMethod<String>('outbox');
    if (out != null) {
      final d = Directory(p.join(out, e['id']));
      if (await d.exists()) await d.delete(recursive: true);
    }
  }

  Future<void> receive(Transfer e) async {
    e['state'] = 'receive';
    await save(e);
    await sync();
  }

  Future<void> retry(Transfer e) async {
    e['state'] = 'request';
    e.remove('error');
    await save(e);
    await sync();
  }

  Future<void> cancel(Transfer e) async {
    cancelled.add(e['id']);
    e['state'] = 'cancel';
    await save(e);
    await sync();
  }

  Future<void> export(Transfer e) async {
    if (await native.invokeMethod<bool>('save', {
          'id': e['id'],
          'name': e['name'],
        }) ==
        true) {
      e['state'] = 'ack';
      await save(e);
      await sync();
    }
  }
}
