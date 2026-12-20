import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/app_watch.dart';
import 'package:petserve/features/remote_desktop/home_station.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/watch_monitor.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';

const int _hour = 60 * 60 * 1000;
const int _now = 1765700000000;

class _FakeWatch implements AppWatchPlatform {
  bool usage = true;
  bool sms = true;
  bool installed = true;
  bool stopped = false;
  int? lastActiveAt = _now - _hour;
  bool? serviceRunning = true;
  int count = 12;
  int? lastSentAt = _now - 10 * 60 * 1000;
  bool fromAppOnly = true;
  int? askedSince;
  int usageOpened = 0;
  int smsRequested = 0;

  @override
  Future<List<InstalledApp>> installedApps() async => const <InstalledApp>[
        InstalledApp(package: 'com.example.autosms', label: 'Auto SMS'),
        InstalledApp(package: 'com.example.notes', label: 'Ghi chú'),
      ];

  @override
  Future<bool> hasUsageAccess() async => usage;

  @override
  Future<void> openUsageAccessSettings() async => usageOpened++;

  @override
  Future<bool> hasSmsAccess() async => sms;

  @override
  Future<void> requestSmsAccess() async => smsRequested++;

  @override
  Future<AppActivity> appActivity(String package) async =>
      AppActivity(installed: installed, stopped: stopped, lastActiveAt: lastActiveAt, serviceRunning: serviceRunning);

  @override
  Future<SentSmsSummary> sentSms(String package, int sinceMs) async {
    askedSince = sinceMs;
    return SentSmsSummary(count: count, lastSentAt: lastSentAt, fromAppOnly: fromAppOnly);
  }
}

class _FakeNotifier implements WatchNotifier {
  final List<(String, String)> shown = <(String, String)>[];

  @override
  Future<void> notify(String title, String body) async => shown.add((title, body));
}

RemoteDesktopState _stateWith(int start) => RemoteDesktopState(
      deviceId: 'phone-$start',
      keys: DeviceKeys(
        signSeed: List<int>.generate(32, (i) => (start + i) & 0xff),
        agreeSeed: List<int>.generate(32, (i) => (start + 50 + i) & 0xff),
      ),
    );

RemoteDesktopState _watching() => _stateWith(10)
  ..role = RemoteRole.station
  ..watchPackage = 'com.example.autosms'
  ..watchLabel = 'Auto SMS'
  ..watchSilentMinutes = 180;

void main() {
  group('Xét tình trạng app tự gửi SMS', () {
    test('chưa chọn app thì chưa biết', () async {
      final report = await buildWatchReport(_stateWith(1), _FakeWatch(), _now);
      expect(report.configured, isFalse);
      expect(evaluateWatch(report, _now).level, WatchLevel.unknown);
    });

    test('app chạy và vừa gửi tin thì bình thường', () async {
      final fake = _FakeWatch();
      final report = await buildWatchReport(_watching(), fake, _now);
      expect(evaluateWatch(report, _now).level, WatchLevel.ok);
      expect(report.smsCount, 12);
      // Đếm ít nhất 1 ngày, dù mốc im lặng chỉ 3 giờ.
      expect(fake.askedSince, _now - 24 * _hour);
    });

    test('quá mốc không gửi tin thì báo, kèm giờ', () async {
      final fake = _FakeWatch()..lastSentAt = _now - 5 * _hour;
      final health = evaluateWatch(await buildWatchReport(_watching(), fake, _now), _now);
      expect(health.level, WatchLevel.warn);
      expect(health.summary, contains('5 giờ'));
    });

    test('không có tin nào trong ngày thì báo', () async {
      final fake = _FakeWatch()
        ..count = 0
        ..lastSentAt = null;
      final health = evaluateWatch(await buildWatchReport(_watching(), fake, _now), _now);
      expect(health.reasons.single, contains('Chưa gửi tin nào'));
    });

    test('app bị buộc dừng hoặc không chạy lâu thì báo', () async {
      final stopped = _FakeWatch()..stopped = true;
      expect(evaluateWatch(await buildWatchReport(_watching(), stopped, _now), _now).summary, contains('buộc dừng'));

      final idle = _FakeWatch()
        ..serviceRunning = false
        ..lastActiveAt = _now - 30 * _hour
        ..sms = false;
      final health = evaluateWatch(await buildWatchReport(_watching(), idle, _now), _now);
      expect(health.level, WatchLevel.warn);
      expect(health.summary, contains('30 giờ'));
    });

    test('app bị gỡ thì báo', () async {
      final gone = _FakeWatch()..installed = false;
      expect(evaluateWatch(await buildWatchReport(_watching(), gone, _now), _now).summary, contains('không còn'));
    });

    test('chưa cấp quyền nào thì chưa biết, không giả là ổn', () async {
      final none = _FakeWatch()
        ..usage = false
        ..sms = false;
      final report = await buildWatchReport(_watching(), none, _now);
      expect(report.lastActiveAt, isNull);
      expect(report.smsCount, isNull);
      expect(evaluateWatch(report, _now).level, WatchLevel.unknown);
    });

    test('báo cáo đi qua JSON không mất gì, gói lạ bị bỏ', () async {
      final report = await buildWatchReport(_watching(), _FakeWatch(), _now);
      final back = WatchReport.fromJson(jsonDecode(jsonEncode(report.toJson())))!;
      expect(back.toJson(), report.toJson());
      expect(WatchReport.fromJson(<String, Object?>{'configured': 'yes'}), isNull);
      expect(WatchReport.fromJson('x'), isNull);
    });

    test('trạm nhớ app đang theo dõi', () async {
      final store = InMemoryRemoteDesktopStore(_watching());
      final state = await store.load();
      expect(state.watchPackage, 'com.example.autosms');
      expect(state.watchSilentMinutes, 180);
      expect(RemoteDesktopState.fresh().watchSilentMinutes, defaultWatchSilent);
    });
  });

  group('Điện thoại chính hỏi trạm', () {
    late InMemoryRemoteDesktopStore stationStore;
    late InMemoryRemoteDesktopStore phoneStore;
    late _FakeWatch watch;
    late HomeStation station;
    late ZDeskClient client;
    late int now;

    setUp(() async {
      now = _now;
      stationStore = InMemoryRemoteDesktopStore(_watching());
      phoneStore = InMemoryRemoteDesktopStore(_stateWith(20));
      watch = _FakeWatch();
      station = HomeStation(store: stationStore, watch: watch, now: () => now);
      await station.start(address: InternetAddress.loopbackIPv4, port: 0);
      client = ZDeskClient(store: phoneStore, now: () => now, allowLoopbackForTesting: true);
      final code = await station.openPairing(host: '127.0.0.1', name: 'Tram');
      final paired = await client.pair(code, phoneName: 'Dien thoai');
      expect(paired.ok, isTrue, reason: '${paired.code} ${paired.message}');
    });

    tearDown(() async {
      client.close();
      await station.dispose();
    });

    test('nhận báo cáo có chữ ký, không có nội dung tin hay số', () async {
      final peer = (await phoneStore.load()).station!;
      final (report, result) = await client.watchStatus(peer);
      expect(result.ok, isTrue, reason: result.message);
      expect(report!.label, 'Auto SMS');
      expect(report.smsCount, 12);
      final keys = report.toJson().keys.toSet();
      expect(keys.intersection(<String>{'body', 'address', 'number', 'text'}), isEmpty);
    });

    test('trạm không theo dõi app thì từ chối rõ ràng', () async {
      final plain = HomeStation(store: stationStore, now: () => now);
      await plain.start(address: InternetAddress.loopbackIPv4, port: 0);
      final peer = (await phoneStore.load()).station!;
      final other = PairedPeer(name: peer.name, host: peer.host, port: plain.port!, peerKey: peer.peerKey);
      final (report, result) = await client.watchStatus(other);
      await plain.dispose();
      expect(report, isNull);
      expect(result.code, 'UNKNOWN_ACTION');
    });

    test('báo một lần khi app im lặng, báo lại sau khi đã ổn', () async {
      final notifier = _FakeNotifier();
      final monitor = WatchMonitor(store: phoneStore, notifier: notifier, client: (s) => ZDeskClient(store: s, now: () => now, allowLoopbackForTesting: true), now: () => now);
      expect((await monitor.check())!.health.level, WatchLevel.ok);
      expect(notifier.shown, isEmpty);

      watch.lastSentAt = now - 4 * _hour;
      await monitor.check();
      now += 15 * 60 * 1000;
      await monitor.check();
      expect(notifier.shown, hasLength(1));
      expect(notifier.shown.single.$1, contains('Auto SMS'));
      expect(monitor.latest.value!.health.level, WatchLevel.warn);

      watch.lastSentAt = now - 60 * 1000;
      await monitor.check();
      watch.lastSentAt = now - 5 * _hour;
      await monitor.check();
      expect(notifier.shown, hasLength(2));
    });

    test('trạm không trả lời hai lần liền thì báo', () async {
      final notifier = _FakeNotifier();
      final monitor = WatchMonitor(
        store: phoneStore,
        notifier: notifier,
        client: (s) => ZDeskClient(store: s, now: () => now, allowLoopbackForTesting: true, timeout: const Duration(seconds: 2)),
        now: () => now,
      );
      await station.stop();
      await monitor.check();
      expect(notifier.shown, isEmpty);
      await monitor.check();
      expect(notifier.shown.single.$1, contains('trạm'));
      expect(monitor.latest.value!.report, isNull);
    });
  });
}
