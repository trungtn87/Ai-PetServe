import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:petserve/features/health/steps.dart';
import 'package:petserve/features/personal_insights/activity.dart';
import 'package:petserve/features/personal_insights/insight.dart';
import 'package:petserve/features/personal_insights/personal_insights_screen.dart';
import 'package:petserve/features/personal_insights/source.dart';
import 'package:petserve/features/personal_insights/spending.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 4, 11);
const _book = (id: 'a', name: 'Cá nhân');
const _other = (id: 'b', name: 'Gia đình');

LedgerSummary _fixture(int today) {
  Charge row(int day, int amount) => (
    transaction: '$day',
    day: DateTime.utc(2026, 4, day),
    amount: amount,
    category: 'Ăn uống',
  );
  final data = summarizeBook(
    books: [_book],
    book: _book,
    today: _now,
    firstDay: DateTime.utc(2025),
    charges: [
      for (var d = -2; d <= 2; d++) row(d, 200000),
      row(9, 1250000),
      row(11, today),
    ],
    budgets: [
      (
        name: 'Ăn uống',
        category: 'Ăn uống',
        target: 4000000,
        customPeriod: null,
      ),
    ],
  );
  return LedgerSummary(
    data.books,
    selected: data.selected,
    spentToday: data.spentToday,
    cards: [...data.cards, data.cards.first],
  );
}

class _Device extends InsightsSource {
  final reads = <String>[];
  bool denied = false;
  bool tracking = true;
  Future<LedgerSummary> Function(String? id) load = (_) async =>
      _fixture(87900);

  @override
  Future<LedgerSummary> ledger(DateTime now, String? bookId) {
    reads.add('book/${bookId ?? '-'}');
    return load(bookId);
  }

  @override
  Future<Insight> health(InsightRule rule, DateTime now) async {
    reads.add(rule.name);
    final period = Period.weekEnding(DateTime.utc(2026, 4, 10));
    if (rule == InsightRule.steps) {
      return stepInsight(
        period,
        StepsResult(denied ? 'denied' : 'ok', {
          for (var d = 4; d <= 7; d++) DateTime(2026, 4, d): 8000,
          DateTime(2026, 4, 9): 3000,
        }),
        7000,
      );
    }
    if (rule == InsightRule.rides) {
      return rideInsight(period, [
        for (final day in [1, 6, 8])
          Ride(
            id: day,
            start: DateTime.utc(2026, 4, day, 8),
            end: DateTime.utc(2026, 4, day, 8, 35),
            duration: const Duration(minutes: 35),
            meters: 8450,
            segments: day == 8 ? 2 : 1,
          ),
      ]);
    }
    if (!tracking) return unavailable(rule, period, 'off');
    return sleepInsight(
      period,
      SleepData('on', [
        for (var day = -3; day <= 10; day++)
          Sleep(
            id: day + 4,
            start: DateTime.utc(2026, 4, day - 1, 23),
            end: DateTime.utc(2026, 4, day, 6, day >= 4 ? 20 : 0),
            offset: Duration.zero,
            manual: day == 7,
            partial: false,
          ),
      ]),
    );
  }
}

Widget _screen(
  _Device device, {
  GlobalKey? capture,
  bool dark = false,
  double scale = 1,
}) => MaterialApp(
  theme: dark ? AppTheme.dark() : AppTheme.light(),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: RepaintBoundary(
        key: capture,
        child: PersonalInsightsScreen(source: device, now: () => _now),
      ),
    ),
  ),
);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, _Device device) async {
  await tester.pumpWidget(_screen(device));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Hiện số tiền'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Mặc định không đọc, khi ẩn không còn số tiền, tên sổ hay nhãn trợ năng',
    (tester) async {
      final device = _Device();
      await tester.pumpWidget(_screen(device));
      await tester.pumpAndSettle();
      void hidden() {
        expect(find.textContaining('₫', skipOffstage: false), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp(r'87\.900|₫|Ăn uống|Cá nhân')),
          findsNothing,
        );
      }

      expect(device.reads, isEmpty);
      hidden();
      await _tap(tester, find.text('Hiện số tiền'));
      expect(device.reads, ['book/-']);
      expect(find.text('Chi ròng 87.900 ₫'), findsOneWidget);
      expect(find.bySemanticsLabel('Chi ròng 87.900 ₫'), findsOneWidget);
      await _tap(tester, find.text('Vì sao?').first);
      expect(find.textContaining('1.650.000 ₫ ÷ 10 ngày'), findsOneWidget);
      await _tap(tester, find.byTooltip('Ẩn số tiền'));
      hidden();
      await _tap(tester, find.text('Hiện số tiền'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      hidden();
      expect(device.reads, hasLength(2));
    },
  );

  testWidgets('Ba thẻ mỗi lượt, gộp mã trùng kỳ và nhớ lựa chọn ẩn', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final device = _Device();
    await _show(tester, device);
    expect(find.text('Vì sao?'), findsNWidgets(3));
    expect(find.text('Chi tiêu tháng này'), findsNothing);
    await _tap(tester, find.text('Xem nhận xét tiếp theo'));
    expect(find.text('Chi tiêu tháng này'), findsOneWidget);
    expect(find.text('Vì sao?'), findsOneWidget);
    await _tap(tester, find.byTooltip('Chọn nhận xét'));
    await _tap(tester, find.text('Ngân sách'));
    await _tap(tester, find.text('Áp dụng'));
    expect(find.text('Ngân sách'), findsNothing);
    expect(find.text('Vì sao?'), findsNWidgets(3));
    await tester.pumpWidget(const SizedBox());
    await _show(tester, device);
    expect(find.text('Ngân sách'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(prefs.getKeys().single), ['budget']);
  });

  testWidgets('Chờ chọn sổ, đọc lại khi lỗi, không in chi tiết ngoại lệ', (
    tester,
  ) async {
    final device = _Device()
      ..load = (id) async {
        if (id == null) return const LedgerSummary([_book, _other]);
        throw StateError('Chi tiết riêng 87.900 ₫');
      };
    await _show(tester, device);
    expect(find.text('Chọn sổ MoneyFlow'), findsOneWidget);
    expect(find.textContaining('₫'), findsNothing);
    await _tap(tester, find.text('Gia đình'));
    expect(find.textContaining('₫'), findsNothing);
    device.load = (id) async =>
        const LedgerSummary([_book, _other], selected: _other, spentToday: 0);
    await _tap(tester, find.text('Thử lại'));
    expect(device.reads, ['book/-', 'book/b', 'book/b']);
    expect(find.text('Chi ròng 0 ₫'), findsOneWidget);
  });

  testWidgets('Hai lần làm mới đảo thứ tự và trả về trễ sau khi chuyển mục', (
    tester,
  ) async {
    final device = _Device();
    await _show(tester, device);
    final slow = Completer<LedgerSummary>();
    device.load = (_) => slow.future;
    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pump();
    device.load = (_) async => _fixture(11111);
    await _tap(tester, find.byTooltip('Làm mới'));
    slow.complete(_fixture(99999));
    await tester.pumpAndSettle();
    expect(find.text('Chi ròng 11.111 ₫'), findsOneWidget);
    final late = Completer<LedgerSummary>();
    device.load = (_) => late.future;
    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pump();
    await _tap(tester, find.text('Sức khỏe'));
    late.complete(_fixture(12345));
    await tester.pumpAndSettle();
    expect(find.textContaining('₫'), findsNothing);
    expect(find.textContaining('4/5 ngày'), findsOneWidget);
    device.denied = true;
    await _tap(tester, find.byTooltip('Làm mới'));
    expect(find.textContaining('4/5 ngày'), findsNothing);
    expect(find.text('Không có quyền đọc'), findsOneWidget);
    expect(device.reads.where((e) => e == 'steps'), hasLength(2));
    await _tap(tester, find.text('Tài chính'));
    expect(find.text('Hiện số tiền'), findsOneWidget);
    expect(find.textContaining('₫'), findsNothing);
  });

  testWidgets('Chữ lớn, giao diện tối và không đọc nguồn sức khỏe đã ẩn', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'personal_insights.hidden_rules': ['steps', 'rides'],
    });
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final device = _Device()..tracking = false;
    await tester.pumpWidget(_screen(device, dark: true, scale: 1.6));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Sức khỏe'));
    expect(device.reads, ['sleep']);
    expect(find.text('Chưa bật theo dõi'), findsOneWidget);
    await _tap(tester, find.text('Tài chính'));
    await _tap(tester, find.text('Hiện số tiền'));
    expect(find.text('Chi ròng 87.900 ₫'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final out = Platform.environment['Z_INSIGHTS_PREVIEW'];
  if (out != null) {
    testWidgets('Chụp màn hình hai mục với dữ liệu giả', (tester) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        Future<ByteData> load(String path) async =>
            ByteData.sublistView(await File(path).readAsBytes());
        await (FontLoader('BeVietnamPro')
              ..addFont(load('assets/fonts/BeVietnamPro-Regular.ttf'))
              ..addFont(load('assets/fonts/BeVietnamPro-SemiBold.ttf'))
              ..addFont(load('assets/fonts/BeVietnamPro-Bold.ttf')))
            .load();
        await (FontLoader('MaterialIcons')..addFont(
              load('build/unit_test_assets/fonts/MaterialIcons-Regular.otf'),
            ))
            .load();
      });
      final capture = GlobalKey();
      await tester.pumpWidget(_screen(_Device(), capture: capture));
      await tester.pumpAndSettle();
      for (final (key, button) in [
        ('cover', ''),
        ('finance', 'Hiện số tiền'),
        ('health', 'Sức khỏe'),
      ]) {
        if (button.isNotEmpty) await _tap(tester, find.text(button));
        await tester.runAsync(() async {
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/$key.png').writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
