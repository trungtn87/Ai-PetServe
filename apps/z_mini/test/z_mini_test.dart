import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve_station/petserve_station.dart';
import 'package:z_mini/z_mini_app.dart';

class _FakePlatform extends StationPlatform {
  _FakePlatform({this.autostart = false});

  final bool autostart;
  int started = 0;
  int stopped = 0;

  @override
  bool get supported => false;

  @override
  Future<bool> wantsAutostart() async => autostart;

  @override
  Future<void> startKeepAlive() async => started++;

  @override
  Future<void> stopKeepAlive() async => stopped++;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;
}

class _FakeWatch implements AppWatchPlatform {
  @override
  Future<List<InstalledApp>> installedApps() async => const <InstalledApp>[
    InstalledApp(package: 'com.example.autosms', label: 'Auto SMS'),
  ];

  @override
  Future<bool> hasUsageAccess() async => true;

  @override
  Future<void> openUsageAccessSettings() async {}

  @override
  Future<bool> hasSmsAccess() async => true;

  @override
  Future<void> requestSmsAccess() async {}

  @override
  Future<AppActivity> appActivity(String package) async =>
      const AppActivity(installed: true, stopped: false);

  @override
  Future<SentSmsSummary> sentSms(String package, int sinceMs) async =>
      const SentSmsSummary(count: 0, fromAppOnly: true);
}

StationRuntime _runtime(
  _FakePlatform platform,
  InMemoryRemoteDesktopStore store,
) {
  return StationRuntime.forTesting(() async => '127.0.0.1')
    ..store = store
    ..platform = platform
    ..watch = _FakeWatch();
}

void main() {
  test('không có IP Tailscale thì không mở cổng trên LAN', () async {
    for (final address in [null, '0.0.0.0', '192.168.1.10']) {
      final platform = _FakePlatform(autostart: true);
      final runtime = StationRuntime.forTesting(() async => address)
        ..store = InMemoryRemoteDesktopStore()
        ..platform = platform;
      await startStation(runtime);
      expect(runtime.running, isFalse);
      expect(platform.started, 0);
      await runtime.stop();
      expect(runtime.waitingForTailscale, isFalse);
    }
  });

  test('khi khởi động máy, chờ VPN có IP rồi tự bật lại trạm', () async {
    String? address;
    final runtime = StationRuntime.forTesting(() async => address, retryDelay: Duration.zero)
      ..store = InMemoryRemoteDesktopStore()
      ..platform = _FakePlatform(autostart: true);
    addTearDown(runtime.stop);
    final ready = Completer<void>();
    runtime.addListener(() => ready.complete());
    await startStation(runtime);
    expect(runtime.running, isFalse);
    expect(runtime.waitingForTailscale, isTrue);
    address = '127.0.0.1';
    await ready.future.timeout(const Duration(seconds: 3));
    expect(runtime.station?.host, address);
    expect(runtime.waitingForTailscale, isFalse);
  });

  test('Tailscale đổi IP khi trạm đang chạy thì mở lại cổng trên IP mới', () async {
    String? address = '127.0.0.1';
    final platform = _FakePlatform(autostart: true);
    // Kiểm bằng tay để test không phụ thuộc đồng hồ.
    final runtime = StationRuntime.forTesting(() async => address, watchInterval: const Duration(hours: 1))
      ..store = InMemoryRemoteDesktopStore()
      ..platform = platform;
    addTearDown(runtime.stop);
    await startStation(runtime);
    final first = runtime.station!;
    expect(first.host, '127.0.0.1');

    // Mất IP tạm thời: giữ cổng cũ.
    address = null;
    await runtime.checkAddress();
    expect(runtime.station, same(first));
    expect(first.running, isTrue);

    // IP mới chưa mở được cổng: đóng cổng cũ, trạm báo tắt và lần kiểm sau thử lại.
    address = '100.64.0.1';
    await runtime.checkAddress();
    expect(first.running, isFalse);
    expect(runtime.running, isFalse);

    address = '127.0.0.1';
    await runtime.checkAddress();
    expect(runtime.running, isTrue);
    expect(runtime.station, isNot(same(first)));
    expect(runtime.station!.host, '127.0.0.1');
  });

  test('tắt trạm thì không còn tự mở lại cổng khi IP đổi', () async {
    String? address = '127.0.0.1';
    final runtime = StationRuntime.forTesting(() async => address, watchInterval: const Duration(hours: 1))
      ..store = InMemoryRemoteDesktopStore()
      ..platform = _FakePlatform(autostart: true);
    await startStation(runtime);
    expect(runtime.running, isTrue);
    await runtime.stop();
    address = '127.0.0.1';
    await runtime.checkAddress();
    expect(runtime.running, isFalse);
  });

  test(
    'mở lần đầu: đặt vai trò trạm, chưa bật trạm khi Owner chưa bật',
    () async {
      final store = InMemoryRemoteDesktopStore();
      final platform = _FakePlatform();
      final runtime = _runtime(platform, store);
      await startStation(runtime);
      expect((await store.load()).role, RemoteRole.station);
      expect(runtime.running, isFalse);
      expect(platform.started, 0);
    },
  );

  test(
    'Owner đã bật trạm: mở lại hay máy khởi động lại thì trạm tự chạy',
    () async {
      final store = InMemoryRemoteDesktopStore();
      final platform = _FakePlatform(autostart: true);
      final runtime = _runtime(platform, store);
      await startStation(runtime);
      expect(runtime.running, isTrue);
      expect(platform.started, 1);
      await runtime.stop();
      expect(platform.stopped, 1);
    },
  );

  testWidgets('màn hình Z mini chỉ có phần trạm', (tester) async {
    final store = InMemoryRemoteDesktopStore();
    final runtime = _runtime(_FakePlatform(), store);
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ZMiniApp(runtime: runtime, ready: Future<void>.value()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Z mini'), findsOneWidget);
    expect(find.text('Bật trạm'), findsOneWidget);
    expect(find.text('Ghép điện thoại chính'), findsOneWidget);
    // Thẻ theo dõi đọc kho và quyền bằng Future thật.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Theo dõi app tự gửi SMS'), findsOneWidget);
    expect(
      find.textContaining('Bật Trợ năng cho Z mini'),
      findsNothing,
    ); // chỉ hiện khi đã chọn app
    expect(find.textContaining('Chat', findRichText: true), findsNothing);
  });
}
