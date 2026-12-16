import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/app_watch.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_screen.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/watch_monitor.dart';
import 'package:petserve/features/remote_desktop/watch_widgets.dart';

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

class _SilentNotifier implements WatchNotifier {
  @override
  Future<void> notify(String title, String body) async {}
}

void main() {
  testWidgets('trạm: chọn app, cấp quyền, xem tình trạng', (tester) async {
    final store = InMemoryRemoteDesktopStore(RemoteDesktopState.fresh()..role = RemoteRole.station);
    final watch = _FakeWatch()
      ..usage = false
      ..sms = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: WatchSetupCard(store: store, platform: watch, now: () => _now))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Chưa chọn app'), findsOneWidget);

    await tester.tap(find.text('Chọn app'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'auto');
    await tester.pumpAndSettle();
    expect(find.text('Ghi chú'), findsNothing);
    await tester.tap(find.text('Auto SMS'));
    await tester.pumpAndSettle();
    expect((await store.load()).watchPackage, 'com.example.autosms');

    await tester.tap(find.text('Cấp quyền'));
    await tester.tap(find.text('Cho phép'));
    expect(watch.usageOpened, 1);
    expect(watch.smsRequested, 1);
    expect(find.text('Trạm chưa được cấp quyền xem app và tin đã gửi.'), findsOneWidget);
  });

  testWidgets('điện thoại chính đã ghép trạm thì có thẻ app gửi SMS', (tester) async {
    final state = RemoteDesktopState.fresh()
      ..station = const PairedPeer(name: 'Tram', host: '127.0.0.1', port: 9, peerKey: 'x');
    final store = InMemoryRemoteDesktopStore(state);
    final monitor = WatchMonitor(store: store, notifier: _SilentNotifier());
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: store, monitor: monitor)));
    await tester.pumpAndSettle();
    expect(find.text('App gửi SMS ở nhà'), findsOneWidget);
    monitor.stop();
  });
}
