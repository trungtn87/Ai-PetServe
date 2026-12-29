import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as w;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/health/health_question.dart';
import 'package:petserve/features/health/health_screen.dart';
import 'package:petserve/features/health/health_summary.dart';
import 'package:petserve/features/health/ride_map.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/steps.dart';
import 'package:petserve/features/personal_insights/activity.dart';
import 'package:petserve/features/personal_insights/insight.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health_chat_test.dart' show prepare, capture;

/// Ảnh 1x1 giả. Test không gọi máy chủ bản đồ thật.
class _FakeTiles extends TileProvider {
  final asked = <TileCoordinates>[];
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    asked.add(coordinates);
    return MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      ),
    );
  }
}

class _Phone {
  String state = 'idle';
  double distance = 0;
  int duration = 0;
  bool waiting = false;
  Map<String, Object>? short;
  String startAnswer = 'recording';
  List<Map<String, Object>> rides = [];
  bool local = false;
  String steps = 'ok';
  String stepsAfterRequest = 'ok';
  Map<String, int> days = {};
  bool broken = false;
  final calls = <String>[];

  Object? ride(MethodCall call) {
    if (broken) throw PlatformException(code: 'rides');
    if (call.method != 'status' && call.method != 'list') {
      calls.add('${call.method} ${call.arguments ?? ''}'.trim());
    }
    switch (call.method) {
      case 'status':
        return {
          'state': state,
          'distance': distance,
          'duration': duration,
          'waiting': waiting,
          'short': short,
        };
      case 'list':
        return rides;
      case 'start':
        if (startAnswer == 'recording') state = 'recording';
        return startAnswer;
      case 'finish':
        state = 'idle';
        rides = [ride1(id: 9, start: DateTime.utc(2026, 12, 23, 1)), ...rides];
        return 'done';
      case 'keep' || 'delete':
        if (short?['id'] == call.arguments) short = null;
        rides = [
          for (final r in rides)
            if (call.method == 'keep' || r['id'] != call.arguments) r,
        ];
        return null;
      case 'points':
        return {
          'place': Float64List.fromList([0, 0, 0, .01, .01, .02, .01, .03]),
          'segment': Int32List.fromList([0, 0, 1, 1]),
        };
    }
    return null;
  }

  Object? step(MethodCall call) {
    if (call.method != 'read') calls.add('steps ${call.method}');
    if (call.method == 'request') steps = stepsAfterRequest;
    if (call.method != 'read') return true;
    return {
      'state': steps,
      if (local) 'local': true,
      if (local && steps == 'ok') 'firstDay': true,
      if (steps == 'ok')
        'days': [
          for (final e in days.entries) {'day': e.key, 'steps': e.value},
        ],
    };
  }
}

Map<String, Object> ride1({
  int id = 1,
  required DateTime start,
  double distance = 14200,
  int minutes = 52,
  int segments = 1,
}) => {
  'id': id,
  'startedAt': start.millisecondsSinceEpoch,
  'endedAt': start.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
  'offset': 7 * 3600000,
  'duration': minutes * 60000,
  'distance': distance,
  'segments': segments,
  'state': 'done',
};

void main() {
  late _Phone phone;
  late _FakeTiles tiles;

  setUp(() {
    phone = _Phone();
    tiles = _FakeTiles();
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/rides'),
      (call) async => phone.ride(call),
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/steps'),
      (call) async => phone.step(call),
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/sleep'),
      (call) async => {'state': 'off', 'sleeps': <Object>[]},
    );
  });

  Future<void> open(
    WidgetTester tester, {
    ThemeData? theme,
    double scale = 1,
    // Màn dài để thấy cả danh sách chuyến đạp dưới các thẻ.
    Size size = const Size(400, 1200),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: w.TextScaler.linear(scale)),
          child: child!,
        ),
        home: HealthScreen(now: () => DateTime(2026, 12, 23, 9), tiles: tiles),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  for (final (state, note, label, command) in [
    (
      'activity',
      'Cho Z đếm bước chân trên máy này.',
      'Bật đếm bước',
      'request',
    ),
    (
      'blocked',
      'Z chưa có quyền Hoạt động thể chất nên chưa đếm được.',
      'Mở cài đặt',
      'settings',
    ),
    (
      'playServices',
      'Cần cập nhật Google Play services để đếm bước.',
      'Cập nhật',
      'install',
    ),
    ('counting', 'Đang đếm. Đi vài bước rồi mở lại.', null, null),
    ('ok', 'Z đếm từ hôm nay nên số có thể thiếu.', null, null),
  ]) {
    test('Chat và Phân tích dùng lời cho máy tự đếm · $state', () {
      final now = DateTime(2026, 12, 23);
      final summary = summarizeHealth(
        HealthData(states: {HealthPart.steps: state}),
        now,
      );
      expect(summary.notice, isNot(contains('Health Connect')));
      expect(summary.text, isEmpty);
      final insight = stepInsight(
        Period.weekEnding(now),
        StepsResult(state, const {}, true),
        null,
      );
      expect(
        [insight.summary, insight.value, insight.explanation].join(),
        isNot(contains('Health Connect')),
      );
    });

    for (final dark in [false, true]) {
      testWidgets('đếm trên máy $state, tối $dark', (tester) async {
        phone
          ..local = true
          ..steps = state
          ..days = {'2026-12-23': 4210};
        final scale = dark ? 1.6 : 1.0;
        await prepare(tester, scale: scale);
        await open(
          tester,
          size: const Size(375, 667),
          scale: scale,
          theme: dark ? AppTheme.dark() : AppTheme.light(),
        );
        await tester.pumpAndSettle();
        expect(find.text(note), findsOneWidget);
        expect(find.textContaining('Health Connect'), findsNothing);
        if (state == 'ok') expect(find.text('4.210'), findsOneWidget);
        await capture(tester, 'steps-$state${dark ? '-dark' : ''}');
        final action = find.byKey(const Key('steps-action'));
        if (label == null) {
          expect(action, findsNothing);
        } else {
          expect(
            find.descendant(of: action, matching: find.text(label)),
            findsOneWidget,
          );
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(phone.calls, ['steps $command']);
          if (state == 'activity') expect(find.text('4.210'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }
  }

  testWidgets('12 tháng báo khi chưa xem được Sheets, không xin đăng nhập', (
    tester,
  ) async {
    phone
      ..local = true
      ..days = {'2026-12-23': 4210};
    await prepare(tester, scale: 1.4);
    await open(tester, size: const Size(375, 667), scale: 1.4);
    await tester.tap(find.text('12 tháng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google Sheets'), findsOneWidget);
    expect(phone.calls.where((e) => e.startsWith('steps ')), isEmpty);
    expect(tester.takeException(), isNull);
    await capture(tester, 'steps-offline');
    await close(tester);
  });

  test('định dạng số kiểu Việt Nam', () {
    expect(formatDistance(850), '850 m');
    expect(formatDistance(14230), '14,2 km');
    expect(formatDuration(const Duration(minutes: 145)), '2 giờ 25 phút');
    expect(formatDuration(const Duration(seconds: 40)), '40 giây');
    expect(formatClock(const Duration(seconds: 3725)), '1:02:05');
    expect(formatSpeed(14200, const Duration(minutes: 52)), '16,4 km/giờ');
    expect(formatSpeed(10, Duration.zero), isNull);
    expect(formatSteps(4210), '4.210');
    expect(formatSteps(980), '980');
    expect(formatSteps(1234567), '1.234.567');
    expect(lastDays(DateTime(2026, 3, 2), 3), [
      DateTime(2026, 2, 28),
      DateTime(2026, 3),
      DateTime(2026, 3, 2),
    ]);
  });

  test('giờ chuyến đạp giữ theo múi giờ lúc bắt đầu', () {
    // 23:30 ngày 31/12 ở Việt Nam là 16:30 UTC.
    final ride = Ride.fromMap(ride1(start: DateTime.utc(2026, 12, 31, 16, 30)));
    expect(formatDay(ride.start), 'T5 31/12/2026');
    expect(formatTime(ride.start), '23:30');
    expect(formatTime(ride.end), '00:22');
  });

  test('đoạn thiếu tách riêng, không nối liền', () {
    final lines = rideLines(const [
      RidePoint(0, 0, 0),
      RidePoint(0, 1, 0),
      RidePoint(0, 5, 1),
      RidePoint(0, 6, 1),
    ]);
    expect(lines.solid.map((l) => l.length), [2, 2]);
    expect(lines.gaps.single.map((p) => p.longitude), [1, 5]);
    expect(rideLines(const []).solid, isEmpty);
  });

  testWidgets('tổng tháng này, danh sách và bước chân', (tester) async {
    phone.rides = [
      ride1(id: 2, start: DateTime.utc(2026, 12, 20, 9, 40)),
      ride1(
        id: 1,
        start: DateTime.utc(2026, 12, 11, 23, 5),
        distance: 11000,
        minutes: 43,
        segments: 2,
      ),
      ride1(id: 3, start: DateTime.utc(2026, 11, 30, 5), distance: 99000),
    ];
    phone.days = {'2026-12-23': 4210, '2026-12-22': 6000, '2026-12-01': 9000};
    await open(tester);
    expect(find.text('25,2 km'), findsOneWidget);
    expect(find.text('2 chuyến · 1 giờ 35 phút'), findsOneWidget);
    expect(find.text('4.210'), findsOneWidget);
    // 23:05 UTC ngày 11 là 06:05 ngày 12 ở Việt Nam.
    expect(find.text('T7 12/12/2026 · 11,0 km'), findsOneWidget);
    expect(find.textContaining('có đoạn thiếu'), findsOneWidget);
    expect(find.bySemanticsLabel('T3 22/12/2026: 6.000 bước'), findsOneWidget);
    expect(
      find.bySemanticsLabel('T2 21/12/2026: chưa có số liệu'),
      findsOneWidget,
    );
    await tester.tap(find.text('30 ngày'));
    await tester.pump();
    expect(find.bySemanticsLabel('T3 1/12/2026: 9.000 bước'), findsOneWidget);
    await close(tester);
  });

  testWidgets('chưa có dữ liệu thì không hiện số 0', (tester) async {
    await open(tester);
    expect(find.text('Chưa có số liệu hôm nay.'), findsOneWidget);
    expect(find.text('Chưa có chuyến nào.'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    await close(tester);
  });

  testWidgets('đặt, sửa và bỏ mục tiêu bước', (tester) async {
    phone.days = {'2026-12-23': 4210};
    await open(tester);
    Future<void> enter(String text) async {
      await tester.tap(find.byKey(const Key('health-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mục tiêu bước chân'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('steps-goal')), text);
      await tester.tap(find.byKey(const Key('steps-goal-save')));
      await tester.pumpAndSettle();
    }

    await enter('0');
    expect(find.textContaining('Nhập từ 1'), findsOneWidget);
    await tester.tap(find.text('Thôi'));
    await tester.pumpAndSettle();
    await enter('6000');
    expect(find.text('4.210 / 6.000'), findsOneWidget);
    expect(await const StepsStore().goal(), 6000);
    await enter('');
    expect(find.text('4.210'), findsOneWidget);
    expect(await const StepsStore().goal(), isNull);
    await close(tester);
  });

  testWidgets('quyền bước chân: hỏi, từ chối rồi mở Health Connect', (
    tester,
  ) async {
    phone.steps = 'denied';
    phone.stepsAfterRequest = 'denied';
    await open(tester);
    expect(find.text('Cho phép'), findsOneWidget);
    // Phần đạp xe vẫn dùng được.
    expect(find.byKey(const Key('ride-start')), findsOneWidget);
    await tester.tap(find.byKey(const Key('steps-action')));
    await tester.pumpAndSettle();
    expect(find.text('Mở Health Connect'), findsOneWidget);
    // Owner bật quyền trong Health Connect rồi quay lại.
    phone
      ..steps = 'ok'
      ..days = {'2026-12-23': 1200};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('1.200'), findsOneWidget);
    expect(phone.calls, ['steps request']);
    await close(tester);
  });

  for (final (state, text) in [
    ('install', 'Mở Play Store'),
    ('unsupported', 'Máy này không dùng được Health Connect.'),
    ('error', 'Thử lại'),
  ]) {
    testWidgets('bước chân ở trạng thái $state', (tester) async {
      phone.steps = state;
      await open(tester);
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const Key('ride-start')), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('bắt đầu, xem km chạy rồi kết thúc', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('ride-start')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    phone
      ..distance = 1234
      ..duration = 305000;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('1,2 km · 05:05'), findsOneWidget);
    phone.waiting = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Đang chờ GPS'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ride-finish')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ride-9')), findsOneWidget);
    expect(find.byKey(const Key('ride-start')), findsOneWidget);
    expect(phone.calls, ['start', 'finish']);
    await close(tester);
  });

  testWidgets('kết thúc từ thông báo thì màn tự cập nhật', (tester) async {
    phone.state = 'recording';
    await open(tester);
    expect(find.byKey(const Key('ride-live')), findsOneWidget);
    phone
      ..state = 'idle'
      ..rides = [ride1(start: DateTime.utc(2026, 12, 23, 1))];
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ride-1')), findsOneWidget);
    await close(tester);
  });

  for (final (answer, text) in [
    ('denied', 'Z cần quyền vị trí để ghi chuyến đạp.'),
    ('coarse', 'Z cần vị trí chính xác để đo km.'),
    ('gps', 'GPS đang tắt.'),
  ]) {
    testWidgets('không bắt đầu được: $answer', (tester) async {
      phone
        ..startAnswer = answer
        ..days = {'2026-12-23': 50};
      await open(tester);
      await tester.tap(find.byKey(const Key('ride-start')));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      expect(find.byKey(const Key('ride-start')), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      await tester.tap(find.text('Mở cài đặt'));
      await tester.pump();
      expect(phone.calls.last, answer == 'gps' ? 'settings gps' : 'settings app');
      await close(tester);
    });
  }

  testWidgets('chuyến ngắn hỏi lưu hay bỏ', (tester) async {
    phone.short = ride1(
      id: 5,
      start: DateTime.utc(2026, 12, 23, 1),
      distance: 120,
      minutes: 1,
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Chuyến này mới 120 m'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ride-short-drop')));
    await tester.pumpAndSettle();
    expect(phone.calls, ['delete 5']);
    expect(find.text('Chuyến này mới 120 m'), findsNothing);
    await close(tester);
  });

  testWidgets('bị ngắt giữa chừng: ghi tiếp hoặc kết thúc', (tester) async {
    phone
      ..state = 'interrupted'
      ..distance = 5000
      ..duration = 600000;
    await open(tester);
    expect(find.text('Chuyến đạp bị ngắt'), findsOneWidget);
    expect(find.byKey(const Key('ride-finish')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ride-resume')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byKey(const Key('ride-live')), findsOneWidget);
    await close(tester);
  });

  testWidgets('không mở được dữ liệu thì cho thử lại', (tester) async {
    phone.broken = true;
    await open(tester);
    await tester.pump();
    expect(find.text('Chưa mở được dữ liệu chuyến đạp.'), findsOneWidget);
    phone.broken = false;
    await tester.tap(find.byKey(const Key('rides-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ride-start')), findsOneWidget);
    await close(tester);
  });

  testWidgets('chi tiết có bản đồ, ghi nguồn, đoạn thiếu và xóa', (
    tester,
  ) async {
    phone.rides = [
      ride1(start: DateTime.utc(2026, 12, 20, 9, 40), segments: 2),
    ];
    await open(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('ride-1')), 200);
    await tester.tap(find.byKey(const Key('ride-1')));
    await tester.pumpAndSettle();
    expect(find.text('16:40 đến 17:32'), findsOneWidget);
    expect(find.text('16,4 km/giờ'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.byKey(const Key('ride-gap')), findsOneWidget);
    expect(tiles.asked, isNotEmpty);
    expect(tiles.asked.length, lessThan(40));
    await tester.tap(find.byKey(const Key('ride-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giữ lại'));
    await tester.pumpAndSettle();
    expect(phone.calls.where((c) => c.startsWith('delete')), isEmpty);
    await tester.tap(find.byKey(const Key('ride-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ride-delete-confirm')));
    await tester.pumpAndSettle();
    expect(phone.calls.last, 'delete 1');
    expect(find.byKey(const Key('ride-1')), findsNothing);
    await close(tester);
  });

  testWidgets('màn nhỏ, nền tối, chữ lớn không tràn', (tester) async {
    const size = Size(375, 667);
    phone
      ..days = {'2026-12-23': 14210}
      ..rides = [ride1(start: DateTime.utc(2026, 12, 20, 9, 40), segments: 2)];
    SharedPreferences.setMockInitialValues({'health_step_goal': 100000});
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final state in ['idle', 'recording', 'interrupted']) {
        phone.state = state;
        await open(tester, theme: theme, scale: 1.6, size: size);
        expect(tester.takeException(), isNull);
        await close(tester);
      }
      phone.state = 'idle';
      await open(tester, theme: theme, scale: 1.6, size: size);
      await tester.scrollUntilVisible(find.byKey(const Key('ride-1')), 200);
      await tester.ensureVisible(find.byKey(const Key('ride-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ride-1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });
}
