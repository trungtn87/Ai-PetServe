import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/hub.dart';
import 'package:z_def/ui/hub_life.dart';
import 'package:z_def/ui/moments.dart';
import 'package:z_def/ui/pieces.dart';
import 'package:z_def/ui/steel.dart';

import 'command_ui_test.dart' show sample;
import 'helpers.dart';
import 'ui_test.dart' show MemorySave;
import 'visual_fixture.dart';

Future<Campaign> _open(WidgetTester tester, Progress p) async {
  final campaign = Campaign(MemorySave(), p);
  await tester.pumpWidget(
    testApp(
      Base(
        campaign: campaign,
        items: catalog,
        levels: loadChapter(),
        chapters: loadTemplates(paths: true),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return campaign;
}

HubLifeState _life(WidgetTester tester) =>
    tester.state(find.byType(HubLife, skipOffstage: false));

void main() {
  loadVisualFixture();
  setUp(() => HubLife.frozen = false);
  tearDown(() => HubLife.frozen = true);

  testWidgets('Căn cứ sống 30 hình mỗi giây, bị che hay ra nền thì dừng', (
    tester,
  ) async {
    phone(tester);
    await _open(tester, sample());
    final life = _life(tester);
    expect(life.running, isTrue);
    var beats = 0;
    life.clock.addListener(() => beats++);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(beats, inInclusiveRange(28, 31));

    // Bảng cài đặt che lên thì dừng, đóng lại thì chạy tiếp.
    await tester.tap(find.byTooltip('Hiệu ứng trận đấu'));
    await tester.pumpAndSettle();
    expect(life.running, isFalse);
    Navigator.of(tester.element(find.byType(HubView))).pop();
    await tester.pump(const Duration(milliseconds: 500));
    expect(life.running, isTrue);

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(life.running, isFalse);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(life.running, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Giảm rung và nhấp nháy thì Căn cứ đứng yên', (tester) async {
    phone(tester);
    await _open(tester, sample()..reduced = true);
    final life = _life(tester);
    expect(life.running, isFalse);
    expect(life.clock.value, 2);
    // Không còn gì chuyển động nên màn yên ngay.
    await tester.pumpAndSettle();
  });

  test('Robot đi đúng đường, đi chở hàng, về tay không', () {
    for (final e in LifePainter.errands) {
      final leg = e.length / Errand.speed, zero = -e.late;
      expect((e.spot(zero).at - e.stops.first).distance, lessThan(.01));
      expect(e.spot(zero + leg / 2).loaded, isTrue);
      expect((e.spot(zero + leg + .1).at - e.stops.last).distance, 0);
      expect(e.spot(zero + leg + .1).moving, isFalse);
      expect(e.spot(zero + leg + Errand.rest + leg / 2).loaded, isFalse);
      var last = e.spot(0).at;
      for (var t = .1; t < 60; t += .1) {
        final now = e.spot(t).at;
        expect((now - last).distance, lessThan(Errand.speed * .1 + .01));
        last = now;
      }
    }
  });

  test('Tháp gác là bốn tháp cấp cao nhất đang có', () {
    final p = Progress();
    expect(HubView.guards(p), hasLength(p.opened.length));
    final late = sample()..towers[TowerType.beam] = 10;
    final guards = HubView.guards(late);
    expect(guards, hasLength(4));
    expect(guards.first.type, TowerType.beam);
  });

  testWidgets('Nút lún xuống khi giữ, chạm nhanh vẫn thấy lún', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      testApp(
        Center(
          child: SteelTap(onTap: () => taps++, child: const Text('Nâng')),
        ),
      ),
    );
    double press() => tester.widget<SteelPlate>(find.byType(SteelPlate)).press;
    expect(press(), 0);
    final hold = await tester.startGesture(tester.getCenter(find.text('Nâng')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 80));
    expect(press(), 1);
    await hold.up();
    await tester.pumpAndSettle();
    expect(press(), 0);
    expect(taps, 1);

    await tester.tap(find.text('Nâng'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(press(), greaterThan(.3));
    await tester.pumpAndSettle();
    expect(press(), 0);
    expect(taps, 2);
  });

  for (final reduced in [false, true]) {
    testWidgets('Nâng tháp thì tháp nảy, số chạy · giảm $reduced', (
      tester,
    ) async {
      phone(tester);
      final p = sample()..reduced = reduced;
      await _open(tester, p);
      await tester.tap(find.text('Cây tiến hóa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final t = TowerType.values.first, was = p.level(t), parts = p.parts;
      final buy = find.byKey(ValueKey('tree-tower-${t.name}'));
      await tester.tap(find.byKey(ValueKey('node-tower-${t.name}')));
      await tester.pumpAndSettle();
      double scale() => tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(Punch).first,
              matching: find.byType(Transform),
            ),
          )
          .first
          .transform
          .getMaxScaleOnAxis();
      await tester.tap(buy);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(p.level(t), was + 1);
      expect(p.parts, lessThan(parts));
      expect(scale(), reduced ? 1 : greaterThan(1.03));
      expect(find.text('${p.parts}'), reduced ? findsOneWidget : findsNothing);
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(find.text('${p.parts}'), findsOneWidget);
    });
  }

  testWidgets('Chuẩn bị vừa một màn 412 × 915, đội tháp đứng trên quái', (
    tester,
  ) async {
    phone(tester);
    final p = sample();
    for (var n = 1; n <= 505; n++) {
      p.stars[n] = 3;
    }
    for (final s in Skill.values) {
      p.skills[s] = 3;
    }
    await _open(tester, p);
    final base = tester.state(find.byType(Base)) as dynamic;
    final over = <int, double>{};
    for (final c in [1, 2, 5, 6, 12, 14, 20, 23, 33, 41, 60, 100]) {
      for (var n = c * 5 - 4; n <= c * 5; n++) {
        p.stars.remove(n);
        base.advance(n);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const Key('scout-more')), findsOneWidget);
        final view = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        if (view.maxScrollExtent > 0) over[n] = view.maxScrollExtent;
        expect(
          tester.getBottomLeft(find.byKey(const ValueKey('pick-gun'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const Key('scout-more'))).dy),
        );
        p.stars[n] = 3;
      }
    }
    expect(over, isEmpty);
  });
}
