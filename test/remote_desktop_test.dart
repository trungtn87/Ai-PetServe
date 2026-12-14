import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:petserve/features/remote_desktop/home_station.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/station_platform.dart';
import 'package:petserve/features/remote_desktop/wake_on_lan.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';

class _FakeSender implements WakeSender {
  final List<(String, String)> sent = <(String, String)>[];

  @override
  Future<int> send(String mac, String broadcast) async {
    sent.add((mac, broadcast));
    return 3;
  }
}

RemoteDesktopState _stateWith(int start) => RemoteDesktopState(
      deviceId: 'phone-$start',
      keys: DeviceKeys(
        signSeed: List<int>.generate(32, (i) => (start + i) & 0xff),
        agreeSeed: List<int>.generate(32, (i) => (start + 50 + i) & 0xff),
      ),
    );

void main() {
  group('Giao thức khớp với Z Desk (vector tạo bằng Node)', () {
    final vector = jsonDecode(File('test/fixtures/r1_protocol_vector.json').readAsStringSync()) as Map<String, dynamic>;
    final keys = DeviceKeys(
      signSeed: fromB64url(vector['phoneSignSeed'] as String),
      agreeSeed: fromB64url(vector['phoneAgreeSeed'] as String),
    );

    test('khóa công khai tính từ hạt giống giống hệt bên Node', () async {
      expect(await keys.signPublicKey(), vector['phoneSignPublic']);
      expect(await keys.agreePublicKey(), vector['phoneAgreePublic']);
    });

    test('chữ ký của điện thoại trùng chữ ký Node trên cùng các byte', () async {
      final payload = vector['commandPayload'] as String;
      final sig = await signEnvelope(keys, jsonDecode(utf8.decode(fromB64url(payload))) as Map<String, Object?>);
      // Dart và Node mã JSON giống nhau khi thứ tự khóa giống nhau.
      expect(sig.payload, payload);
      expect(sig.sig, vector['commandSigByNode']);
    });

    test('mở được câu trả lời và gói kín do Z Desk tạo', () async {
      final reply = Envelope.tryParse(vector['reply'])!;
      final data = await openEnvelope(reply, vector['deskKey'] as String);
      expect(data, isNotNull);
      expect(data!['re'], 'vector-1');
      final secret = ((data['result']! as Map)['secret']! as Map).cast<String, Object?>();
      final opened = jsonDecode(utf8.decode(await openSealed(keys, secret))) as Map;
      expect(opened['id'], '123 456 789');
      expect(opened['password'], 'ab12cd');
    });

    test('từ chối câu trả lời ký bằng khóa khác hoặc bị sửa', () async {
      final reply = Envelope.tryParse(vector['reply'])!;
      expect(await openEnvelope(reply, vector['phoneSignPublic'] as String), isNull);
      final tampered = Envelope(payload: '${reply.payload.substring(0, reply.payload.length - 2)}AA', sig: reply.sig);
      expect(await openEnvelope(tampered, vector['deskKey'] as String), isNull);
    });
  });

  group('Mã QR và Wake-on-LAN', () {
    test('đọc mã Z Desk có địa chỉ card mạng', () {
      final key = b64url(List<int>.filled(32, 7));
      final code = PairingCode.tryParse(jsonEncode(<String, Object?>{
        'v': 1, 't': 'petserve-zdesk', 'name': 'May nha', 'host': '100.101.102.103', 'port': 47231,
        'token': 'tok', 'deskKey': key, 'wake': <String, String>{'mac': 'aa-bb-cc-dd-ee-ff', 'broadcast': '192.168.1.255'},
      }));
      expect(code, isNotNull);
      expect(code!.isDesk, isTrue);
      expect(code.wakeMac, 'AA:BB:CC:DD:EE:FF');
      expect(code.wakeBroadcast, '192.168.1.255');
    });

    test('bỏ qua mã lạ, khóa sai độ dài và cổng sai', () {
      expect(PairingCode.tryParse('xin chào'), isNull);
      expect(PairingCode.tryParse(jsonEncode(<String, Object?>{'v': 1, 't': 'khac', 'host': 'a', 'port': 1, 'token': 't', 'deskKey': b64url(List<int>.filled(32, 1))})), isNull);
      expect(PairingCode.tryParse(jsonEncode(<String, Object?>{'v': 1, 't': 'petserve-zdesk', 'host': 'a', 'port': 1, 'token': 't', 'deskKey': b64url(List<int>.filled(16, 1))})), isNull);
      expect(PairingCode.tryParse(jsonEncode(<String, Object?>{'v': 1, 't': 'petserve-zdesk', 'host': 'a', 'port': 70000, 'token': 't', 'deskKey': b64url(List<int>.filled(32, 1))})), isNull);
    });

    test('gói bật máy có 6 byte FF và 16 lần MAC', () {
      final packet = magicPacket('01:23:45:67:89:AB');
      expect(packet.length, 102);
      expect(packet.sublist(0, 6), List<int>.filled(6, 0xFF));
      for (var r = 0; r < 16; r++) {
        expect(packet.sublist(6 + r * 6, 12 + r * 6), <int>[0x01, 0x23, 0x45, 0x67, 0x89, 0xAB]);
      }
      expect(() => magicPacket('01:23:45'), throwsFormatException);
    });

    test('nhận ra địa chỉ Tailscale', () {
      expect(isTailscaleAddress('100.64.0.1'), isTrue);
      expect(isTailscaleAddress('100.127.255.254'), isTrue);
      expect(isTailscaleAddress('100.128.0.1'), isFalse);
      expect(isTailscaleAddress('192.168.1.5'), isFalse);
    });
  });

  group('Trạm ở nhà', () {
    late InMemoryRemoteDesktopStore stationStore;
    late InMemoryRemoteDesktopStore phoneStore;
    late HomeStation station;
    late _FakeSender sender;
    late ZDeskClient client;
    late int now;

    setUp(() async {
      now = 1765700000000;
      stationStore = InMemoryRemoteDesktopStore(_stateWith(10));
      phoneStore = InMemoryRemoteDesktopStore(_stateWith(20));
      sender = _FakeSender();
      station = HomeStation(store: stationStore, sender: sender, now: () => now);
      await station.start(address: InternetAddress.loopbackIPv4, port: 0);
      client = ZDeskClient(store: phoneStore, now: () => now);
    });

    tearDown(() async {
      client.close();
      await station.dispose();
    });

    PairedPeer desk() => const PairedPeer(
          name: 'May nha', host: '100.100.100.100', port: 47231, peerKey: 'x', wakeMac: 'AA:BB:CC:DD:EE:FF', wakeBroadcast: '192.168.1.255');

    Future<PairedPeer> pairPhone() async {
      final code = await station.openPairing(host: '127.0.0.1', name: 'Tram');
      final result = await client.pair(code, phoneName: 'Dien thoai');
      expect(result.ok, isTrue, reason: result.message);
      return (await phoneStore.load()).station!;
    }

    test('ghép cặp bằng mã một lần rồi bật máy qua trạm', () async {
      final peer = await pairPhone();
      expect((await stationStore.load()).stationClients, hasLength(1));
      final result = await client.wakeViaStation(peer, desk());
      expect(result.ok, isTrue, reason: result.message);
      expect(sender.sent.single, ('AA:BB:CC:DD:EE:FF', '192.168.1.255'));
    });

    test('mã ghép cặp chỉ dùng được một lần và hết hạn sau 5 phút', () async {
      final code = await station.openPairing(host: '127.0.0.1', name: 'Tram');
      expect((await client.pair(code, phoneName: 'A')).ok, isTrue);
      final again = await client.pair(code, phoneName: 'A');
      expect(again.code, 'PAIRING_CLOSED');

      final late = await station.openPairing(host: '127.0.0.1', name: 'Tram');
      now += const Duration(minutes: 6).inMilliseconds;
      expect((await client.pair(late, phoneName: 'A')).code, isIn(<String>['PAIRING_CLOSED', 'STALE']));
    });

    test('từ chối điện thoại chưa ghép', () async {
      final peer = await pairPhone();
      final stranger = ZDeskClient(store: InMemoryRemoteDesktopStore(_stateWith(90)), now: () => now);
      final result = await stranger.wakeViaStation(peer, desk());
      stranger.close();
      expect(result.code, 'UNKNOWN_DEVICE');
      expect(sender.sent, isEmpty);
    });

    test('từ chối lệnh gửi lại lần hai và lệnh cũ', () async {
      final peer = await pairPhone();
      final state = await phoneStore.load();
      final envelope = await signEnvelope(state.keys, <String, Object?>{
        'v': 1, 'kind': 'command', 'id': 'cmd-1', 'deviceId': state.deviceId, 'issuedAt': now, 'action': 'wake',
        'wake': <String, String>{'mac': 'AA:BB:CC:DD:EE:FF', 'broadcast': '192.168.1.255'},
      });
      Future<Map<String, Object?>?> post(Envelope e) async {
        final res = await http.post(peer.baseUri.replace(path: '/v1/command'), body: jsonEncode(e.toJson()));
        return openEnvelope(Envelope.tryParse(jsonDecode(res.body))!, peer.peerKey);
      }

      expect((await post(envelope))!['ok'], isTrue);
      final replay = await post(envelope);
      expect((replay!['error']! as Map)['code'], 'REPLAY');
      expect(sender.sent, hasLength(1));

      final old = await signEnvelope(state.keys, <String, Object?>{
        'v': 1, 'kind': 'command', 'id': 'cmd-2', 'deviceId': state.deviceId, 'issuedAt': now - 10 * 60 * 1000, 'action': 'wake',
        'wake': <String, String>{'mac': 'AA:BB:CC:DD:EE:FF', 'broadcast': '192.168.1.255'},
      });
      expect(((await post(old))!['error']! as Map)['code'], 'STALE');
    });

    test('từ chối chữ ký bị sửa và hành động lạ', () async {
      final peer = await pairPhone();
      final state = await phoneStore.load();
      final good = await signEnvelope(state.keys, <String, Object?>{
        'v': 1, 'kind': 'command', 'id': 'cmd-3', 'deviceId': state.deviceId, 'issuedAt': now, 'action': 'wake',
        'wake': <String, String>{'mac': '11:22:33:44:55:66', 'broadcast': '192.168.1.255'},
      });
      final forged = Envelope(payload: good.payload, sig: b64url(List<int>.filled(64, 1)));
      final res = await http.post(peer.baseUri.replace(path: '/v1/command'), body: jsonEncode(forged.toJson()));
      final reply = await openEnvelope(Envelope.tryParse(jsonDecode(res.body))!, peer.peerKey);
      expect((reply!['error']! as Map)['code'], 'BAD_SIGNATURE');
      expect(sender.sent, isEmpty);

      final shutdown = await client.command(peer, 'power.shutdown');
      expect(shutdown.code, 'UNKNOWN_ACTION');
    });

    test('điện thoại không tin câu trả lời ký bằng khóa khác', () async {
      final peer = await pairPhone();
      final wrong = PairedPeer(name: peer.name, host: peer.host, port: peer.port, peerKey: await _stateWith(99).keys.signPublicKey());
      final result = await client.command(wrong, 'status');
      expect(result.code, 'BAD_REPLY');
    });

    test('báo rõ khi không nối được', () async {
      const nowhere = PairedPeer(name: 'x', host: '127.0.0.1', port: 9, peerKey: 'x');
      final other = ZDeskClient(store: phoneStore, timeout: const Duration(seconds: 2));
      final result = await other.command(nowhere, 'status');
      other.close();
      expect(result.code, 'UNREACHABLE');
    });
  });

  group('Nhớ ID', () {
    test('lưu và đọc lại ID, quên khi bỏ ghép', () {
      final state = RemoteDesktopState.fresh()..rememberRemoteId('ultraviewer', '123 456 789', 1700000000000);
      final json = jsonDecode(jsonEncode(state.toJson())) as Map<String, Object?>;
      expect(json.containsKey('password'), isFalse);
      final back = RemoteDesktopState.fromJson(json)!;
      expect(back.lastRemoteId, '123 456 789');
      expect(back.lastRemoteProvider, 'ultraviewer');
      expect(back.lastRemoteAt, 1700000000000);
      back.forgetRemoteId();
      expect(back.toJson().containsKey('lastRemoteId'), isFalse);
    });
  });
}
