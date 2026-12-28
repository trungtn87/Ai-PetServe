import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/alarm/domain/countdown_tool.dart';
import 'package:petserve/features/alarm/presentation/countdown_screen.dart';
import 'package:petserve/features/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Native extends AlarmPlatform {
  Map? timer;
  final changes = StreamController<void>.broadcast();
  final calls = <String>[];
  Map<String, bool> flags = {};
  @override
  bool get supported => true;
  @override
  Stream<void> get countdownChanges => changes.stream;
  @override
  Future<Map<String, bool>> permissions() async => flags;
  @override
  Future<T?> invoke<T>(String method, [Map<String, dynamic>? args]) async {
    calls.add(method);
    return method == 'getCountdown' ? timer as T? : null;
  }
}

Map sample(String state) => {
  'state': state,
  'id': 'abc',
  'remainingMillis': 504000,
  'seconds': 504,
  'totalSeconds': 600,
  'endsAt': DateTime(2031, 1, 2, 11, 32).millisecondsSinceEpoch,
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('BeVietnamPro')
          ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-SemiBold.ttf'))
          ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Bold.ttf')))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> mount(
    WidgetTester tester,
    Native native, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: CountdownScreen(platform: native),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final state in ['picker', 'running', 'ringing', 'large']) {
    testWidgets('countdown $state', (tester) async {
      final n = Native();
      if (state != 'picker') {
        n.timer = sample(state == 'large' ? 'paused' : state);
      }
      await mount(tester, n, scale: state == 'large' ? 2 : 1);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/linux/countdown_$state.png'),
      );
    });
  }
  testWidgets('quick select, permission and live changes', (tester) async {
    final n = Native()..flags = {'notification': false, 'exactAlarm': true};
    await mount(tester, n);
    expect(find.text('Cài đặt'), findsOneWidget);
    await tester.tap(find.text('10 phút'));
    await tester.pumpAndSettle();
    expect(n.calls, ['getCountdown']);
    await tester.tap(find.text('BẮT ĐẦU'));
    await tester.pumpAndSettle();
    expect(n.calls, contains('startCountdown'));
    n.timer = sample('running');
    n.changes.add(null);
    await tester.pumpAndSettle();
    final reads = n.calls.length;
    await tester.pump(const Duration(seconds: 2));
    expect(n.calls.length, reads);
    n.timer = sample('paused');
    n.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.text('CHẠY TIẾP'), findsOneWidget);
    n.timer = sample('ringing');
    n.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.text('DỪNG CHUÔNG'), findsOneWidget);
  });
  testWidgets('small landscape and 200 percent', (tester) async {
    final n = Native();
    await mount(tester, n, size: const Size(320, 240), scale: 2);
    n.timer = sample('running');
    n.changes.add(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('old card has no controls', (tester) async {
    final n = Native()..timer = sample('running');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownCard(platform: n, id: 'old'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('+1 phút'), findsNothing);
  });
  testWidgets('open once and return to the existing route', (tester) async {
    final routes = AppRoutes();
    final messenger = tester.binding.defaultBinaryMessenger;
    final channel = AlarmPlatform.instance.channel;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel,null));
    await tester.pumpWidget(
      MaterialApp(navigatorObservers: [routes], home: const Scaffold()),
    );
    routes.openCountdown();
    await tester.pumpAndSettle();
    routes.openCountdown();
    await tester.pumpAndSettle();
    expect(find.byType(CountdownScreen, skipOffstage: false), findsOneWidget);
  });
  test('chat status and silence', () async {
    final n = Native()..timer = sample('paused');
    Future<String?> run(String action) => CountdownTool.execute(
      n,
      {'action': action},
      current: () async => true,
      confirm: (_) async => false,
      directStart: true,
    );
    expect(await run('status'), 'Bộ đếm còn 8 phút 24 giây, đang tạm dừng.');
    n.timer = sample('ringing');
    expect(await run('status'), 'Đã hết giờ, chuông đang reo.');
    expect(await run('cancel'), 'Đã tắt chuông đếm ngược.');
    expect(n.calls.last, 'cancelCountdown');
  });
}
