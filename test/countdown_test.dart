import 'dart:async';

import 'package:petserve/features/actions/plan.dart';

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
          child: CountdownScreen(
            platform: native,
            now: () => DateTime.now().copyWith(hour: 11, minute: 10, second: 0),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('offline interval commands stay together', () {
    for (final entry in {
      'đếm ngược 20 phút lặp lại 6 lần': (1200, 6, 0),
      'hẹn 20p lặp lại 6 lần liên tục': (1200, 6, 0),
      'hẹn giờ 20p lặp 6 lần': (1200, 6, 0),
      'đếm ngược 25 phút x4': (1500, 4, 0),
      'đếm ngược 25 phút 4 lượt': (1500, 4, 0),
      'đếm ngược 5p nghỉ 30s làm 3 lượt': (300, 3, 30),
      'đếm ngược 5p nghỉ 30s rồi lại đếm ngược 5p. Làm 3 lượt': (300, 3, 30),
      'đếm ngược 5 phút, nghỉ 30 giây, lặp lại 3 lần': (300, 3, 30),
      'dem nguoc 5p nghi 30s lam ba hiep': (300, 3, 30),
      'đếm ngược 5p ba vòng': (300, 3, 0),
      'đếm ngược 5p ba set': (300, 3, 0),
    }.entries) {
      final step = Planner.parse(entry.key, 1, DateTime.now())!.steps.single;
      expect(step.kind, Kind.countdown, reason: entry.key);
      expect(
        (step.data['seconds'], step.data['rounds'], step.data['restSeconds']),
        entry.value,
        reason: entry.key,
      );
    }
    for (final tail in [
      '20 phút lặp lại',
      '5p nghỉ 30s',
      '5p nghỉ 30s rồi đếm ngược 10p, làm 3 lượt',
      '5p lặp lại 0 lần',
      '5p lặp lại 200 lần',
      '5s x2',
      '5p nghỉ 3s x2',
    ]) {
      expect(
        Planner.parse('đếm ngược $tail', 1, DateTime.now())!.steps.single.stage,
        Stage.clarify,
        reason: tail,
      );
    }
    expect(OfflineCommands.read('Hẹn 3 giờ chiều gặp Lan'), isNull);
    expect(
      Planner.parse(
        'Mở nhạc rồi đếm ngược 5 phút',
        1,
        DateTime.now(),
      )!.steps.length,
      2,
    );
    expect(OfflineCommands.read('tắt chuông'), isNull);
    expect(OfflineCommands.read('tắt chuông hẹn giờ')!.data['silence'], true);
  });
  for (final phase in ['setup', 'work', 'rest']) {
    testWidgets('series $phase', (tester) async {
      final n = Native();
      if (phase == 'setup') {
        SharedPreferences.setMockInitialValues({
          'countdown.last': 300,
          'countdown.rounds': 3,
          'countdown.rest': 30,
        });
      } else {
        n.timer = {
          ...sample('running'),
          'rounds': 3,
          'round': phase == 'rest' ? 1 : 2,
          'phase': phase,
          'allEndsAt': DateTime(2031, 1, 2, 11, 26).millisecondsSinceEpoch,
          'remainingMillis': phase == 'rest' ? 12000 : 190000,
          'totalSeconds': phase == 'rest' ? 30 : 300,
        };
      }
      await mount(tester, n);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/linux/countdown_$phase.png'),
      );
    });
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
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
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
