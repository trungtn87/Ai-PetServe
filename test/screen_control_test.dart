import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/home_station.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/screen_control.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';

const int _now = 1765700000000;
const String _gate = 'com.example.smsgate';

/// Trạm giả: không có Android, chỉ ghi lại các thao tác.
class _FakeScreen implements ScreenControlPlatform {
  bool enabled = true;
  String foreground = _gate;
  String? lockError;
  Completer<void>? holdNextCapture;
  String? foregroundAfterCapture;
  final List<String> calls = <String>[];
  final List<(double, double)> taps = <(double, double)>[];

  String? _check(String package) {
    if (!enabled) return 'OFF';
    if (lockError != null) return lockError;
    if (foreground != package) return 'OTHER_APP';
    return null;
  }

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> openSettings() async => calls.add('settings');

  @override
  Future<String?> openApp(String package) async {
    if (!enabled) return 'OFF';
    calls.add('open $package');
    foreground = package;
    return null;
  }

  @override
  Future<(ScreenCapture?, String?)> capture(String package) async {
    final problem = _check(package);
    if (problem != null) return (null, problem);
    calls.add('capture $package');
    final hold = holdNextCapture;
    holdNextCapture = null;
    if (hold != null) await hold.future;
    foreground = foregroundAfterCapture ?? foreground;
    return (
      ScreenCapture(
        jpeg: Uint8List.fromList(<int>[0xff, 0xd8, 1, 2, 3, 0xff, 0xd9]),
        width: 360,
        height: 800,
      ),
      null,
    );
  }

  @override
  Future<(List<ScreenButton>, String?)> buttons(String package) async {
    final problem = _check(package);
    if (problem != null) return (const <ScreenButton>[], problem);
    return (
      const <ScreenButton>[
        ScreenButton(text: 'Bật gateway', x: 0.5, y: 0.4),
        ScreenButton(text: 'Tạm dừng', x: 0.5, y: 0.5),
      ],
      null,
    );
  }

  @override
  Future<String?> tap(String package, double x, double y) async {
    final problem = _check(package);
    if (problem != null) return problem;
    taps.add((x, y));
    return null;
  }

  @override
  Future<String?> press(String package, String text) async {
    final problem = _check(package);
    if (problem != null) return problem;
    if (text != 'Bật gateway' && text != 'Tạm dừng') return 'NO_BUTTON';
    calls.add('press $text');
    return null;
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
  group('Trạm điều khiển app đang theo dõi (R2)', () {
    late InMemoryRemoteDesktopStore stationStore;
    late InMemoryRemoteDesktopStore phoneStore;
    late _FakeScreen screen;
    late HomeStation station;
    late ZDeskClient client;
    late List<StationEvent> events;

    setUp(() async {
      stationStore = InMemoryRemoteDesktopStore(
        _stateWith(10)
          ..role = RemoteRole.station
          ..watchPackage = _gate
          ..watchLabel = 'SMS Gate',
      );
      phoneStore = InMemoryRemoteDesktopStore(_stateWith(20));
      screen = _FakeScreen();
      station = HomeStation(
        store: stationStore,
        screen: screen,
        openSettle: Duration.zero,
        tapSettle: Duration.zero,
        now: () => _now,
      );
      events = <StationEvent>[];
      station.events.listen(events.add);
      await station.start(address: InternetAddress.loopbackIPv4, port: 0);
      client = ZDeskClient(store: phoneStore, now: () => _now, allowLoopbackForTesting: true);
      final code = await station.openPairing(host: '127.0.0.1', name: 'Tram');
      expect((await client.pair(code, phoneName: 'Dien thoai')).ok, isTrue);
    });

    tearDown(() async {
      client.close();
      await station.dispose();
    });

    Future<PairedPeer> peer() async => (await phoneStore.load()).station!;

    test('xem màn hình: nhận ảnh và các nút, có chữ ký', () async {
      final (frame, result) = await client.screen(await peer(), 'screen.view');
      expect(result.ok, isTrue, reason: result.message);
      expect(frame!.width, 360);
      expect(frame.jpeg.first, 0xff);
      expect(frame.buttons.map((b) => b.text), <String>[
        'Bật gateway',
        'Tạm dừng',
      ]);
    });

    test(
      'screen.view ghi đúng một việc trên trạm, kể cả khi bị từ chối chụp',
      () async {
        final p = await peer();
        await client.screen(p, 'screen.view');
        expect(events.single.action, 'screen');
        expect(events.single.detail, 'Xem màn hình SMS Gate');
        expect(events.single.from, 'Dien thoai');
        expect(events.single.ok, isTrue);

        screen.foreground = 'com.example.other';
        final (frame, result) = await client.screen(p, 'screen.view');
        expect(frame, isNull);
        expect(result.code, 'OTHER_APP');
        expect(events, hasLength(2));
        expect(events.last.detail, 'Xem màn hình SMS Gate');
        expect(events.last.ok, isFalse);
      },
    );

    test(
      'đổi app giữa lúc chụp và đọc nút thì bỏ ảnh và trả khóa R2',
      () async {
        final p = await peer();
        screen.foregroundAfterCapture = 'com.example.other';
        final (frame, result) = await client.screen(p, 'screen.view');
        expect(frame, isNull);
        expect(result.code, 'OTHER_APP');
        expect(events.single.ok, isFalse);

        screen
          ..foreground = _gate
          ..foregroundAfterCapture = null;
        expect((await client.screen(p, 'screen.view')).$2.ok, isTrue);
      },
    );

    test(
      'screen.view trả BUSY khi screen.tap chưa nhận xong ảnh mới',
      () async {
        final p = await peer();
        final hold = Completer<void>();
        screen.holdNextCapture = hold;
        final tapped = station.events.first;
        final tap = client.screen(
          p,
          'screen.tap',
          extra: <String, Object?>{'x': 0.25, 'y': 0.75},
        );
        await tapped;
        try {
          final (frame, result) = await client.screen(p, 'screen.view');
          expect(frame, isNull);
          expect(result.code, 'BUSY');
        } finally {
          hold.complete();
          expect((await tap).$2.ok, isTrue);
        }
        expect(screen.calls, ['capture $_gate']);
        expect((await client.screen(p, 'screen.view')).$2.ok, isTrue);
        expect(screen.calls, ['capture $_gate', 'capture $_gate']);
      },
    );

    test('chạm trên ảnh: trạm chạm đúng điểm, ghi lại việc đã làm', () async {
      final (frame, result) = await client.screen(
        await peer(),
        'screen.tap',
        extra: <String, Object?>{'x': 0.25, 'y': 0.75},
      );
      expect(result.ok, isTrue, reason: result.message);
      expect(frame, isNotNull);
      expect(screen.taps.single, (0.25, 0.75));
      expect(events.single.action, 'screen');
      expect(events.single.title, contains('25% ngang, 75% dọc'));
      expect(events.single.from, 'Dien thoai');
    });

    test('bấm nút theo chữ, nút không có thì báo rõ', () async {
      final (_, ok) = await client.screen(
        await peer(),
        'screen.press',
        extra: <String, Object?>{'text': 'Tạm dừng'},
      );
      expect(ok.ok, isTrue);
      expect(screen.calls, contains('press Tạm dừng'));
      final (frame, missing) = await client.screen(
        await peer(),
        'screen.press',
        extra: <String, Object?>{'text': 'Xóa hết'},
      );
      expect(frame, isNull);
      expect(missing.code, 'NO_BUTTON');
      expect(events.last.ok, isFalse);
    });

    test(
      'app khác đang ở trên: không chụp, không chạm, gợi ý Mở app',
      () async {
        screen.foreground = 'com.example.bank';
        final (frame, result) = await client.screen(
          await peer(),
          'screen.view',
        );
        expect(frame, isNull);
        expect(result.code, 'OTHER_APP');
        expect(result.message, contains('SMS Gate'));
        final (_, tapped) = await client.screen(
          await peer(),
          'screen.tap',
          extra: <String, Object?>{'x': 0.5, 'y': 0.5},
        );
        expect(tapped.code, 'OTHER_APP');
        expect(screen.taps, isEmpty);
        expect(screen.calls.where((c) => c.startsWith('capture')), isEmpty);

        final (opened, openResult) = await client.screen(
          await peer(),
          'screen.open',
        );
        expect(openResult.ok, isTrue, reason: openResult.message);
        expect(opened, isNotNull);
        expect(screen.calls, contains('open $_gate'));
      },
    );

    test('chỉ mở đúng app đang theo dõi, không nhận tên app từ lệnh', () async {
      await client.screen(
        await peer(),
        'screen.open',
        extra: <String, Object?>{'package': 'com.example.bank'},
      );
      expect(screen.calls.where((c) => c.startsWith('open')), <String>[
        'open $_gate',
      ]);
    });

    test(
      'chưa bật Trợ năng, màn hình khóa mã, hay chưa chọn app thì báo rõ',
      () async {
        screen.enabled = false;
        final (_, disabled) = await client.screen(await peer(), 'screen.view');
        expect(disabled.code, 'SCREEN_OFF');
        expect(disabled.message, contains('Trợ năng cho Z mini'));
        screen
          ..enabled = true
          ..lockError = 'LOCKED';
        expect(
          (await client.screen(await peer(), 'screen.view')).$2.code,
          'SCREEN_LOCKED',
        );

        final state = await stationStore.load();
        state.watchPackage = null;
        await stationStore.save(state);
        expect(
          (await client.screen(await peer(), 'screen.view')).$2.code,
          'NO_APP',
        );
      },
    );

    test('không xác minh được app sau màn hình khóa thì báo mở trực tiếp', () async {
      screen.lockError = 'UNVERIFIED_LOCK';
      final (frame, result) = await client.screen(await peer(), 'screen.view');
      expect(frame, isNull);
      expect(result.code, 'SCREEN_LOCKED');
      expect(result.message, contains('Mở khóa trực tiếp trên trạm'));
      expect(events.single.ok, isFalse);
    });

    test('điểm chạm sai hay thiếu tên nút thì từ chối', () async {
      final (_, out) = await client.screen(
        await peer(),
        'screen.tap',
        extra: <String, Object?>{'x': 1.5, 'y': 0.2},
      );
      expect(out.code, 'BAD_REQUEST');
      final (_, none) = await client.screen(await peer(), 'screen.tap');
      expect(none.code, 'BAD_REQUEST');
      final (_, empty) = await client.screen(
        await peer(),
        'screen.press',
        extra: <String, Object?>{'text': ' '},
      );
      expect(empty.code, 'BAD_REQUEST');
      expect(screen.taps, isEmpty);
    });

    test('lỗi màn hình lặp lại không làm trạm khóa lệnh', () async {
      screen.foreground = 'com.example.other';
      for (var i = 0; i < 12; i++) {
        await client.screen(await peer(), 'screen.view');
      }
      screen.foreground = _gate;
      final (frame, result) = await client.screen(await peer(), 'screen.view');
      expect(result.ok, isTrue, reason: result.message);
      expect(frame, isNotNull);
    });

    test('điện thoại chưa ghép thì không điều khiển được', () async {
      final stranger = ZDeskClient(
        allowLoopbackForTesting: true,
        store: InMemoryRemoteDesktopStore(_stateWith(90)),
        now: () => _now,
      );
      final (frame, result) = await stranger.screen(
        await peer(),
        'screen.tap',
        extra: <String, Object?>{'x': 0.5, 'y': 0.5},
      );
      stranger.close();
      expect(frame, isNull);
      expect(result.code, 'UNKNOWN_DEVICE');
      expect(screen.taps, isEmpty);
    });

    test('trạm không có phần điều khiển thì từ chối', () async {
      final plain = HomeStation(store: stationStore, now: () => _now);
      await plain.start(address: InternetAddress.loopbackIPv4, port: 0);
      final p = await peer();
      final (_, result) = await client.screen(
        PairedPeer(
          name: p.name,
          host: p.host,
          port: plain.port!,
          peerKey: p.peerKey,
        ),
        'screen.view',
      );
      await plain.dispose();
      expect(result.code, 'UNKNOWN_ACTION');
    });
  });

  test('ảnh đi qua JSON không mất gì, gói lạ bị bỏ', () {
    final frame = ScreenFrame(
      jpeg: Uint8List.fromList(<int>[1, 2, 3]),
      width: 10,
      height: 20,
      buttons: const <ScreenButton>[ScreenButton(text: 'A', x: 0.1, y: 0.2)],
      at: _now,
    );
    final back = ScreenFrame.fromJson(frame.toJson())!;
    expect(back.jpeg, frame.jpeg);
    expect(back.buttons.single.text, 'A');
    expect(
      ScreenFrame.fromJson(<String, Object?>{
        'jpeg': '!!',
        'width': 1,
        'height': 1,
        'at': 1,
      }),
      isNull,
    );
    expect(
      ScreenFrame.fromJson(<String, Object?>{
        'jpeg': 'AQID',
        'width': 0,
        'height': 1,
        'at': 1,
      }),
      isNull,
    );
  });
}
