import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/daily_dashboard/daily_board.dart';
import 'package:petserve/features/daily_dashboard/daily_dashboard_screen.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart';
import 'package:petserve/features/daily_dashboard/daily_gate.dart';
import 'package:petserve/features/pet_overlay/pet_menu_items.dart';
import 'package:petserve/features/pet_overlay/pet_overlay_view.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'capture.dart';
import 'fixtures.dart';

class _Bridge implements OverlayBridge {
  final sent = <OverlayMessage>[];
  @override
  Stream<OverlayMessage> get messages => const Stream.empty();
  @override
  Future<void> send(OverlayMessage message) async => sent.add(message);
  @override
  Future<void> dispose() async {}
}

Future<void> display(
  WidgetTester t,
  SampleSource source, {
  bool compact = true,
  Size size = const Size(332, 430),
  bool dark = false,
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    RepaintBoundary(
      key: const Key('capture'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: compact
            ? (dark ? AppTheme.overlayDark() : AppTheme.overlayLight())
            : (dark ? AppTheme.dark() : AppTheme.light()),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: DailyGate(
            source: source,
            overlay: compact,
            child: DailyBoard(source: source, onClose: compact ? () {} : null),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> screenEvent(WidgetTester t, String name) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    'petserve/daily',
    const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
    (_) {},
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadFonts();
  late FakePhone phone;
  setUp(() {
    phone = FakePhone()..install();
  });

  testWidgets(
    'two gestures from floating Z, close restores position, no task data sent',
    (t) async {
      final bridge = _Bridge();
      final calls = <Map>[];
      const overlay = MethodChannel('x-slayer/overlay_channel');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(overlay, (call) async {
        if (call.method == 'updateOverlay') calls.add(call.arguments);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(overlay, null));
      await t.binding.setSurfaceSize(const Size(332, 430));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final now = DateTime.now();
      for (final item in phone.active) {
        item['fire_at'] = now
            .subtract(Duration(minutes: int.parse(item['id'])))
            .millisecondsSinceEpoch;
      }
      await t.pumpWidget(
        MaterialApp(
          home: Material(
            child: PetOverlayView(
              bridge: bridge,
              musicStatus: () async => null,
              positionReader: () async => const OverlayPosition(-134, -300),
              screenSizeReader: () async => const OverlayPosition(390, 840),
              rendererBuilder: (_) => const PlaceholderPetRenderer(),
            ),
          ),
        ),
      );
      await t.longPress(find.byType(GestureDetector).first);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('pet-menu-zdef')), findsOneWidget);
      await t.tap(find.byKey(const Key('pet-menu-today')));
      await t.pumpAndSettle();
      expect(find.byTooltip('Xong'), findsNWidgets(3));
      expect(calls.last['width'], 332);
      expect(calls.last['height'], 430);
      expect(
        bridge.sent.map((e) => e.payload).toString(),
        isNot(contains('Gửi báo cáo')),
      );
      await t.tap(find.byTooltip('Thu gọn'));
      await t.pumpAndSettle();
      expect(calls.last['x'], -134);
      expect(calls.last['y'], -300);
      expect(calls.last['enableDrag'], isTrue);
      expect(find.byType(DailyBoard), findsNothing);
    },
  );

  testWidgets('count opt-in, slow book, three lines and actions work offline', (
    t,
  ) async {
    phone.install(count: true);
    final book = Completer<DailyMoney>();
    final source = SampleSource()..ledger = book.future;
    await display(t, source);
    expect(find.text('Hôm nay · Còn 4'), findsOneWidget);
    expect(find.text('Ghé thư viện'), findsNothing);
    expect(find.byTooltip('Xong'), findsNWidgets(3));
    expect(find.textContaining('Ghi chú'), findsNothing);
    expect(find.textContaining('MoneyFlow'), findsNothing);
    book.complete(exampleMoney());
    await t.pumpAndSettle();
    expect(find.text('MoneyFlow · 1 hạn hôm nay'), findsOneWidget);
    expect(find.textContaining('sổ riêng'), findsNothing);
    await capture(t, '02-Z-noi');
    await t.tap(find.byTooltip('Xong').first);
    await t.pumpAndSettle();
    expect(find.text('Hôm nay · Còn 3'), findsOneWidget);
    expect(phone.recorded, 1);
    await t.tap(find.byTooltip('Hoãn 15 phút').first);
    await t.pumpAndSettle();
    expect(find.textContaining('13:15'), findsOneWidget);
    await t.tap(find.text('Xem tất cả trong Việc'));
    await t.pumpAndSettle();
    expect(phone.opens, 1);
  });

  testWidgets(
    'small, dark, large type and rotated layouts; no money read by default',
    (t) async {
      final source = SampleSource();
      phone.active.first['title'] = 'Tiêu đề rất dài ' * 10;
      for (final size in [
        const Size(332, 430),
        const Size(265, 380),
        const Size(430, 265),
      ]) {
        await display(t, source, dark: true, size: size, scale: 1.65);
        expect(t.takeException(), isNull);
        expect(find.text('Hôm nay · Còn 4'), findsOneWidget);
      }
      expect(source.moneyCalls, 0);
      expect(find.textContaining('MoneyFlow'), findsNothing);
    },
  );

  testWidgets(
    'unverified, locked, queued alarm, then unlocked reload without stale title',
    (t) async {
      phone.unlocked = null;
      await display(t, SampleSource());
      expect(phone.reads, 0);
      phone.unlocked = true;
      phone.alarm = true;
      await screenEvent(t, 'recheck');
      expect(find.text('Gửi báo cáo'), findsNothing);
      phone.alarm = false;
      await screenEvent(t, 'recheck');
      expect(find.text('Gửi báo cáo'), findsOneWidget);
      phone.unlocked = false;
      await screenEvent(t, 'hide');
      expect(find.text('Gửi báo cáo'), findsNothing);
      phone.active.clear();
      phone.unlocked = true;
      await screenEvent(t, 'recheck');
      expect(find.text('Hôm nay bạn không còn việc nào.'), findsOneWidget);
      phone.error = true;
      await t.tap(find.byTooltip('Tải lại'));
      await t.pumpAndSettle();
      expect(find.textContaining('Chưa đọc được việc'), findsOneWidget);
      expect(find.text('Hôm nay bạn không còn việc nào.'), findsNothing);
    },
  );

  testWidgets(
    'blocked or ambiguous reminder opens Tasks without guessing a target',
    (t) async {
      phone.mode = 'blocked';
      await display(t, SampleSource());
      expect(find.byTooltip('Xong'), findsNothing);
      await t.tap(find.byTooltip('Mở Việc').first);
      await t.pumpAndSettle();
      expect(phone.opens, 1);
      phone.mode = 'exact';
      phone.active[1].remove('scheduled_at');
      await t.tap(find.byTooltip('Tải lại'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mở Việc'));
      await t.pumpAndSettle();
      expect(phone.opens, 2);
      expect(phone.recorded, 0);
    },
  );

  for (final concurrent in [false, true]) {
    testWidgets(
      'evening preview, cancel, confirm. Concurrent finish = $concurrent',
      (t) async {
        final source = SampleSource(now: DateTime(2026, 12, 27, 20, 10));
        await display(
          t,
          source,
          compact: false,
          dark: true,
          size: const Size(390, 844),
        );
        expect(find.text('Tổng kết tối'), findsOneWidget);
        expect(find.text('1 lượt hôm nay đã xong · Còn 4'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_forward), findsNWidgets(3));
        await t.tap(find.text('Gửi báo cáo').first);
        await t.pumpAndSettle();
        expect(find.textContaining('28/12 · 09:00'), findsOneWidget);
        await t.tap(find.text('Giữ nguyên'));
        await t.pumpAndSettle();
        expect(phone.changes, 0);
        await t.tap(find.text('Gửi báo cáo').first);
        await t.pumpAndSettle();
        if (concurrent) {
          phone.done.add(phone.active.removeAt(1));
        } else {
          await capture(t, '02-Tong-ket-toi');
        }
        await t.tap(find.text('Xác nhận dời'));
        await t.pumpAndSettle();
        expect(find.text('Hôm nay · Còn 3'), findsOneWidget);
        expect(phone.changes, concurrent ? 0 : 1);
        if (concurrent) {
          expect(find.textContaining('Đã bỏ qua'), findsOneWidget);
        } else {
          expect(phone.lastWrite!['at'], time(33));
          expect(phone.lastWrite!['id'], '1');
          expect(phone.lastWrite!['version'], 4);
        }
      },
    );
  }

  testWidgets('due dates route only to their own local MoneyFlow pages', (
    t,
  ) async {
    const app = MethodChannel('petserve/app');
    final messenger = t.binding.defaultBinaryMessenger;
    final opened = <String>[];
    messenger.setMockMethodCallHandler(app, (call) async {
      expect(call.method, 'openMoney');
      opened.add(call.arguments as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(app, null));
    phone.active.clear();
    phone.done.clear();
    final source = SampleSource()
      ..ledger = Future.value(
        DailyMoney((
          today: '2026-12-27',
          enabled: false,
          dues: [
            for (final page in MoneyPage.values)
              (
                date: ['2026-12-27', '2026-12-28', '2027-01-03'][page.index],
                name: 'Nội dung riêng',
                page: page,
              ),
          ],
        )),
      );
    await display(t, source, compact: false, size: const Size(360, 1050));
    expect(find.text('Hôm nay · Còn 0'), findsOneWidget);
    expect(find.textContaining('Nội dung riêng'), findsNothing);
    expect(find.byTooltip('Xong'), findsNothing);
    expect(find.text('Nhắc MoneyFlow đang tắt'), findsOneWidget);
    for (final date in ['27/12/2026', '28/12/2026', '03/01/2027']) {
      await t.tap(find.text(date));
      await t.pumpAndSettle();
    }
    expect(opened, MoneyPage.values.map((page) => page.path));
    expect(phone.changes, 0);
  });

  testWidgets(
    'disabling evening priority keeps manual preview available at 21h',
    (t) async {
      await const DailyPreferences().save(evening: false);
      final source = SampleSource(now: DateTime(2026, 12, 27, 21));
      await display(t, source, compact: false, size: const Size(390, 960));
      expect(
        t.getTopLeft(find.text('Tổng kết tối')).dy,
        greaterThan(t.getTopLeft(find.text('Gửi báo cáo')).dy),
      );
      expect(find.byIcon(Icons.arrow_forward), findsNothing);
      await t.tap(find.text('Tổng kết tối'));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.arrow_forward), findsNWidgets(3));
      expect(phone.changes, 0);
    },
  );

  testWidgets('public builder hooks exist only on the unlocked full screen', (
    t,
  ) async {
    phone.active.clear();
    phone.done.clear();
    phone.unlocked = false;
    await t.binding.setSurfaceSize(const Size(400, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: DailyDashboardScreen(
          memoryBuilder: (_) => const Text('Widget nhớ thử'),
          insightsBuilder: (_) => const Text('Widget phân tích thử'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Trí nhớ'), findsNothing);
    phone.unlocked = true;
    await screenEvent(t, 'recheck');
    expect(find.text('Phân tích'), findsOneWidget);
    await t.tap(find.text('Trí nhớ'));
    await t.pumpAndSettle();
    expect(find.text('Widget nhớ thử'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('Phân tích'));
    await t.pumpAndSettle();
    expect(find.text('Widget phân tích thử'), findsOneWidget);
  });

  test(
    'existing menu settings unchanged, all additional settings reversible',
    () async {
      const legacy = 'desk,chat,-voice,money,-music,-app,-ride,zdef';
      SharedPreferences.setMockInitialValues({PetMenuStore.key: legacy});
      const store = PetMenuStore();
      final (order, visible) = await store.readMenu();
      expect(visible, isFalse);
      final p = await const DailyPreferences().save(
        show: true,
        count: true,
        evening: false,
      );
      expect((await store.readMenu()).$1, order);
      expect((await store.readMenu()).$2, isTrue);
      expect(p.evening, isFalse);
      await p.save(show: false, count: false, evening: true);
      expect((await store.readMenu()).$2, isFalse);
      expect(
        (await SharedPreferences.getInstance()).getString(PetMenuStore.key),
        legacy,
      );
    },
  );
}
