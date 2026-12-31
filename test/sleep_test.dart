import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as w;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/health/health_screen.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _vn = 7 * 3600000;

/// Giờ ngủ giả, tính theo giờ Việt Nam.
Map<String, Object> _sleep(
  int id,
  DateTime start,
  DateTime end, {
  bool manual = false,
  bool partial = false,
  int offset = _vn,
}) => {
  'id': id,
  'startedAt': start.millisecondsSinceEpoch - offset,
  'endedAt': end.millisecondsSinceEpoch - offset,
  'offset': offset,
  'manual': manual,
  'partial': partial,
};

class _Phone {
  String state = 'on';
  String answer = 'on';
  bool renews = true;
  bool broken = false;
  bool saves = true;
  List<Map<String, Object>> sleeps = [];
  final calls = <String>[];
  Map<Object?, Object?>? saved;

  Object? call(MethodCall call) {
    if (broken) throw PlatformException(code: 'sleep');
    if (call.method != 'read' && call.method != 'renew') calls.add(call.method);
    switch (call.method) {
      case 'read':
        return {'state': state, 'sleeps': sleeps};
      case 'renew':
        return renews;
      case 'enable':
        if (answer == 'on') state = 'on';
        return answer;
      case 'disable':
        state = 'off';
      case 'clear':
        sleeps = [];
      case 'delete':
        sleeps = [
          for (final s in sleeps)
            if (s['id'] != call.arguments) s,
        ];
      case 'save':
        saved = call.arguments as Map<Object?, Object?>;
        return saves;
    }
    return null;
  }
}

void main() {
  late _Phone phone;
  final settings = <Object?>[];

  setUp(() {
    phone = _Phone();
    settings.clear();
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/sleep'),
      (call) async => phone.call(call),
    );
    messenger.setMockMethodCallHandler(const MethodChannel('petserve/steps'), (
      call,
    ) async {
      return {'state': 'ok', 'days': <Object>[]};
    });
    messenger.setMockMethodCallHandler(const MethodChannel('petserve/rides'), (
      call,
    ) async {
      if (call.method == 'settings') settings.add(call.arguments);
      return switch (call.method) {
        'status' => {
          'state': 'idle',
          'distance': 0.0,
          'duration': 0,
          'waiting': false,
          'short': null,
        },
        'list' => <Object>[],
        _ => null,
      };
    });
  });

  Future<void> open(
    WidgetTester tester, {
    ThemeData? theme,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: w.TextScaler.linear(scale)),
          child: child!,
        ),
        home: HealthScreen(now: () => DateTime(2026, 12, 24, 9)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> openNights(WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('sleep-card')));
    await tester.pumpAndSettle();
  }

  final week = [
    _sleep(
      1,
      DateTime.utc(2026, 12, 23, 23, 40),
      DateTime.utc(2026, 12, 24, 6, 45),
    ),
    _sleep(
      2,
      DateTime.utc(2026, 12, 23, 0, 10),
      DateTime.utc(2026, 12, 23, 6, 45),
      manual: true,
    ),
    _sleep(
      3,
      DateTime.utc(2026, 12, 23, 13),
      DateTime.utc(2026, 12, 23, 13, 40),
    ),
    _sleep(
      4,
      DateTime.utc(2026, 11, 30, 23),
      DateTime.utc(2026, 12, 1, 6),
      partial: true,
    ),
  ];

  test('đêm tính theo ngày dậy, giấc dài nhất là giấc đêm', () {
    final nights = groupNights([
      for (final row in week) Sleep.fromMap(row),
      // Ca đêm: ngủ ngày dài hơn chợp mắt buổi tối.
      Sleep.fromMap(
        _sleep(
          5,
          DateTime.utc(2026, 12, 20, 8),
          DateTime.utc(2026, 12, 20, 14),
        ),
      ),
      Sleep.fromMap(
        _sleep(6, DateTime.utc(2026, 12, 20, 1), DateTime.utc(2026, 12, 20, 2)),
      ),
      // Múi giờ khác vẫn giữ giờ địa phương lúc ngủ.
      Sleep.fromMap(
        _sleep(
          7,
          DateTime.utc(2026, 12, 18, 23),
          DateTime.utc(2026, 12, 19, 6),
          offset: 9 * 3600000,
        ),
      ),
    ]);
    expect(nights[DateTime(2026, 12, 23)]!.main.id, 2);
    expect(nights[DateTime(2026, 12, 23)]!.naps.single.id, 3);
    expect(nights[DateTime(2026, 12, 20)]!.main.id, 5);
    expect(formatTime(nights[DateTime(2026, 12, 19)]!.main.start), '23:00');
    expect(nights[DateTime(2026, 12, 22)], isNull);
  });

  test(
    'giấc máy đoán quá 14 giờ không thành đêm, giấc tự sửa thì vẫn tính',
    () {
      Night? night(DateTime start, DateTime end, {bool manual = false}) =>
          groupNights([
            Sleep.fromMap(_sleep(1, start, end, manual: manual)),
            Sleep.fromMap(
              _sleep(
                2,
                DateTime.utc(2026, 12, 23, 20),
                DateTime.utc(2026, 12, 23, 21),
              ),
            ),
          ])[DateTime(2026, 12, 23)];
      final start = DateTime.utc(2026, 12, 22, 22);
      expect(night(start, DateTime.utc(2026, 12, 23, 12))!.main.id, 1);
      // Giấc hợp lệ khác cùng ngày vẫn dùng được.
      final kept = night(start, DateTime.utc(2026, 12, 23, 12, 1))!;
      expect(kept.main.id, 2);
      expect(kept.naps, isEmpty);
      expect(
        night(start, DateTime.utc(2026, 12, 23, 14), manual: true)!.main.id,
        1,
      );
    },
  );

  test('giờ ngủ lùi về hôm trước khi sau giờ dậy', () {
    final day = DateTime(2027);
    final night = sleepSpan(
      day,
      from: (hour: 23, minute: 30),
      to: (hour: 6, minute: 0),
    );
    expect(night.start, DateTime.utc(2026, 12, 31, 23, 30));
    expect(night.end, DateTime.utc(2027, 1, 1, 6));
    final late = sleepSpan(
      day,
      from: (hour: 1, minute: 0),
      to: (hour: 8, minute: 0),
    );
    expect(late.start, DateTime.utc(2027, 1, 1, 1));
  });

  testWidgets('thẻ hiện đêm qua, 7 cột và trung bình không tính ngủ trưa', (
    tester,
  ) async {
    phone.sleeps = week;
    await open(tester);
    expect(find.text('7 giờ 5 phút'), findsOneWidget);
    expect(find.text('23:40 đến 06:45 · ước đoán'), findsOneWidget);
    expect(
      find.text('Trung bình 6 giờ 50 phút · 2 đêm có số liệu'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('T4 23/12/2026: 6 giờ 35 phút'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('giấc đoán quá dài không vào trung bình, có dòng nhắc để sửa', (
    tester,
  ) async {
    phone.sleeps = [
      ...week.skip(1),
      _sleep(8, DateTime.utc(2026, 12, 23, 9), DateTime.utc(2026, 12, 24, 5)),
      _sleep(
        9,
        DateTime.utc(2026, 12, 22, 0, 5),
        DateTime.utc(2026, 12, 22, 15),
      ),
      _sleep(
        10,
        DateTime.utc(2026, 12, 22, 21),
        DateTime.utc(2026, 12, 22, 22),
      ),
    ];
    await open(tester);
    expect(
      find.text('Máy đoán đêm qua có vẻ sai. Chạm để sửa.'),
      findsOneWidget,
    );
    // 6 giờ 35 phút và 1 giờ.
    expect(
      find.text('Trung bình 3 giờ 47 phút · 2 đêm có số liệu'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('sleep-card')));
    await tester.pumpAndSettle();
    expect(find.text('T5 24/12/2026'), findsOneWidget);
    expect(
      find.text('09:00 đến 05:00 · Có vẻ đoán sai, chạm để sửa'),
      findsOneWidget,
    );
    expect(find.text('T3 22/12/2026 · 1 giờ'), findsOneWidget);
    expect(find.byKey(const Key('sleep-wrong-9')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep-day-12-24')));
    await tester.pumpAndSettle();
    expect(find.text('Sửa giờ ngủ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep-save')));
    await tester.pumpAndSettle();
    expect(phone.saved!['id'], 8);
    await tester.tap(find.byKey(const Key('sleep-wrong-9')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sleep-wrong-9')), findsNothing);
    expect(phone.calls, ['save', 'delete']);
    await close(tester);
  });

  testWidgets('chưa có đêm nào thì không hiện số 0', (tester) async {
    await open(tester);
    expect(find.text('Chưa có số liệu đêm qua.'), findsOneWidget);
    expect(find.byKey(const Key('sleep-average')), findsNothing);
    expect(find.textContaining('0 phút'), findsNothing);
    await close(tester);
  });

  testWidgets('bật, tắt rồi xóa hết', (tester) async {
    phone.state = 'off';
    await open(tester);
    expect(find.byKey(const Key('sleep-open')), findsNothing);
    await tester.tap(find.byKey(const Key('sleep-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sleep-card')), findsOneWidget);
    phone.sleeps = week;
    await tester.tap(find.byKey(const Key('health-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tắt ghi giờ ngủ'));
    await tester.pumpAndSettle();
    // Tắt vẫn còn các đêm cũ.
    expect(find.text('Bật'), findsOneWidget);
    expect(find.byKey(const Key('sleep-open')), findsOneWidget);
    for (final (choice, left) in [('Giữ lại', 4), ('Xóa hết', 0)]) {
      await tester.tap(find.byKey(const Key('health-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Tắt ghi giờ ngủ'), findsNothing);
      await tester.tap(find.text('Xóa hết giờ ngủ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(phone.sleeps.length, left);
    }
    expect(find.byKey(const Key('sleep-open')), findsNothing);
    expect(phone.calls, ['enable', 'disable', 'clear']);
    await close(tester);
  });

  for (final (answer, text) in [
    ('denied', 'Z cần quyền Hoạt động thể chất để đoán giờ ngủ.'),
    ('error', 'Dịch vụ của Google chưa nhận. Bạn thử lại sau nhé.'),
  ]) {
    testWidgets('không bật được: $answer', (tester) async {
      phone
        ..state = 'off'
        ..answer = answer;
      await open(tester);
      await tester.tap(find.byKey(const Key('sleep-action')));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
      expect(find.text('Bật'), findsOneWidget);
      // Phần khác vẫn dùng được.
      expect(find.text('Chưa có số liệu hôm nay.'), findsOneWidget);
      if (answer == 'denied') {
        await tester.tap(find.text('Mở cài đặt'));
        await tester.pump();
        expect(settings, ['app']);
      }
      await close(tester);
    });
  }

  testWidgets('mất quyền, mất dịch vụ và máy không hỗ trợ đều nói rõ', (
    tester,
  ) async {
    phone.state = 'denied';
    await open(tester);
    expect(find.text('Cho phép'), findsOneWidget);
    await close(tester);
    phone.state = 'unsupported';
    await open(tester);
    expect(find.textContaining('không hỗ trợ'), findsOneWidget);
    expect(find.byKey(const Key('sleep-action')), findsNothing);
    await close(tester);
    phone
      ..state = 'on'
      ..renews = false;
    await open(tester);
    expect(find.byKey(const Key('sleep-lost')), findsOneWidget);
    phone.renews = true;
    await tester.tap(find.byKey(const Key('sleep-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sleep-lost')), findsNothing);
    await close(tester);
    phone.broken = true;
    await open(tester);
    expect(find.text('Chưa đọc được giờ ngủ.'), findsOneWidget);
    phone.broken = false;
    await tester.tap(find.byKey(const Key('sleep-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sleep-card')), findsOneWidget);
    await close(tester);
  });

  testWidgets('sửa một đêm giữ đúng múi giờ và mã giấc', (tester) async {
    phone.sleeps = week;
    await openNights(tester);
    expect(find.text('T4 23/12/2026 · 6 giờ 35 phút'), findsOneWidget);
    expect(find.text('00:10 đến 06:45 · bạn đã sửa'), findsOneWidget);
    expect(find.text('Giấc phụ · 40 phút'), findsOneWidget);
    expect(find.text('Không có số liệu'), findsWidgets);
    await tester.tap(find.byKey(const Key('sleep-day-12-24')));
    await tester.pumpAndSettle();
    expect(find.text('Sửa giờ ngủ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep-save')));
    await tester.pumpAndSettle();
    expect(phone.saved, {
      'id': 1,
      'startedAt': week[0]['startedAt'],
      'endedAt': week[0]['endedAt'],
      'offset': _vn,
    });
    phone.saves = false;
    await tester.tap(find.byKey(const Key('sleep-day-12-24')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trùng giờ'), findsOneWidget);
    await close(tester);
  });

  testWidgets('thêm đêm thiếu, chọn giờ, chặn giờ chưa tới', (tester) async {
    await openNights(tester);
    await tester.tap(find.byKey(const Key('sleep-day-12-24')));
    await tester.pumpAndSettle();
    expect(find.text('Thêm giờ ngủ'), findsOneWidget);
    expect(find.text('7 giờ 30 phút'), findsOneWidget);
    expect(find.byKey(const Key('sleep-delete')), findsNothing);
    Future<void> pick(String key, String hour, String minute) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, hour);
      await tester.enterText(fields.last, minute);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    // Bây giờ là 09:00.
    await pick('sleep-to', '10', '00');
    expect(find.text('Giờ dậy này chưa tới.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('sleep-save')))
          .onPressed,
      isNull,
    );
    await pick('sleep-to', '07', '00');
    await pick('sleep-from', '07', '00');
    expect(find.textContaining('trùng nhau'), findsOneWidget);
    await pick('sleep-from', '01', '30');
    expect(find.text('5 giờ 30 phút'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep-save')));
    await tester.pumpAndSettle();
    expect(phone.saved!['id'], isNull);
    expect(
      phone.saved!['startedAt'],
      DateTime(2026, 12, 24, 1, 30).millisecondsSinceEpoch,
    );
    expect(
      phone.saved!['endedAt'],
      DateTime(2026, 12, 24, 7).millisecondsSinceEpoch,
    );
    await close(tester);
  });

  testWidgets('xóa một giấc phụ, giấc đêm còn nguyên', (tester) async {
    phone.sleeps = week;
    await openNights(tester);
    await tester.tap(find.byKey(const Key('sleep-nap-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep-delete')));
    await tester.pumpAndSettle();
    expect(phone.calls, ['delete']);
    expect(find.textContaining('Giấc phụ'), findsNothing);
    expect(find.text('T4 23/12/2026 · 6 giờ 35 phút'), findsOneWidget);
    await close(tester);
  });

  testWidgets('màn nhỏ, nền tối, chữ lớn không tràn', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 667));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    phone.sleeps = week;
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final state in ['on', 'off', 'denied', 'unsupported']) {
        phone.state = state;
        await open(tester, theme: theme, scale: 1.6);
        expect(tester.takeException(), isNull);
        final button = find.byKey(
          Key(state == 'on' ? 'sleep-card' : 'sleep-open'),
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sleep-day-12-24')));
        await tester.pumpAndSettle();
        expect(find.text('Sửa giờ ngủ'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      }
    }
  });
}
