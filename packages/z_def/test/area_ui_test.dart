import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/area_screen.dart';
import 'package:z_def/ui/board_painter.dart';

AreaRun _run(Progress p) => AreaRun(
  Area.fromSnapshot(
    17,
    p,
    weapons: const [
      TowerType.gun,
      TowerType.cannon,
      TowerType.spore,
      TowerType.ice,
      TowerType.mortar,
    ],
    strength: .1,
  ),
);

Widget _screen(AreaRun run) => AreaScreen(
  progress: run.board.progress,
  initial: (run, const AreaMarks(17, 100000, 100, 8, 1)),
);

final _board = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is BoardPainter,
);

Offset _seat(WidgetTester tester, int slot) {
  final rect = tester.getRect(_board);
  return rect.topLeft +
      Offset(
        rect.width * (slotColumn(slot) - .5) / columns,
        rect.height * (slotRow(slot) - .5) / wallRow,
      );
}

Future<void> _press(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pump();
}

void main() {
  testWidgets('Trùm ra mắt dừng nhịp trận, bỏ qua để đánh tiếp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress();
    final run = AreaRun(Area.fromSnapshot(17, p, boss: true))..wave = 6;
    await tester.pumpWidget(MaterialApp(home: _screen(run)));
    expect(find.byKey(const Key('area-card-5')), findsOneWidget);
    for (int i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('area-card-0')));
      await tester.pump();
      await _press(tester, 'Bỏ súng');
    }
    await _press(tester, 'Gộp 1');
    await _press(tester, 'Đánh đợt 6');
    await tester.pump(const Duration(milliseconds: 80));
    expect(run.ticks, 0);
    await tester.tap(find.byKey(const Key('boss-intro')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(run.ticks, greaterThan(0));
  });

  testWidgets('Đổi hai súng cấp 3, kéo quá nhanh phải xác nhận, nhớ ×3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..reduced = true;
    final original = p.encode();
    final area = Area(7, p);
    final run = AreaRun(area)..chips = 4;
    for (final i in [0, 1]) {
      run.put(0, area.seats[i]);
      run.upgrade(area.seats[i]);
      run.upgrade(area.seats[i]);
    }
    final first = run.board.at(area.seats.first)!;
    await tester.pumpWidget(
      MaterialApp(
        home: AreaScreen(
          progress: p,
          initial: (run, const AreaMarks(7, 1000, 100, 8, 1)),
        ),
      ),
    );
    Offset seat(int i) => _seat(tester, area.seats[i]);
    Future<void> press(String text) => _press(tester, text);

    await tester.tapAt(seat(0));
    await tester.pump();
    await press('Đổi chỗ');
    await tester.tapAt(seat(1));
    await tester.pump();
    expect(run.board.at(area.seats[1]), same(first));
    final drag = await tester.startGesture(seat(1));
    await drag.moveTo(seat(0));
    await drag.up();
    await tester.pump();
    expect(run.chips, 0);
    await press('Ghép');
    expect(run.chips, 2);
    await press('Đánh đợt 1');
    await press('×3');
    await tester.pump(const Duration(milliseconds: 50));
    expect(run.ticks, 4);
    await press('Dừng');
    await press('Chốt ván?');
    await press('Đánh lại cùng súng');
    await tester.tap(find.byKey(const Key('area-card-0')));
    await tester.pump();
    await press('Bỏ súng');
    await press('Đánh đợt 1');
    await tester.pump(const Duration(milliseconds: 50));
    final painter = tester.widget<CustomPaint>(_board).painter as BoardPainter;
    expect(painter.game.tick, 4);
    await press('Dừng');
    await press('Chốt ván?');
    expect(p.encode(), original);
  });

  testWidgets('Túi súng, quái chính và tầm thật khi thả cả 13 tháp', (
    tester,
  ) async {
    final p = Progress()..modules[Module.spores.name] = 2;
    final run = _run(p), game = run.board;
    final s = run.area.seats;
    await tester.pumpWidget(MaterialApp(home: _screen(run)));
    expect(find.textContaining(run.area.lead.label), findsOneWidget);
    expect(
      tester
          .widgetList<TowerIcon>(find.byType(TowerIcon))
          .map((i) => i.type)
          .take(5),
      run.area.kinds,
    );
    final start = _seat(tester, s[0]), end = _seat(tester, s[4]);
    Future<void> check(String label) async {
      final drag = await tester.startGesture(start);
      await drag.moveTo(end);
      await tester.pump();
      final painter =
          tester.widget<CustomPaint>(_board).painter as BoardPainter;
      final preview = painter.rangePreview!;
      final cells = game.coverage(preview).toList();
      expect(find.textContaining(label), findsOneWidget);
      expect(find.textContaining('· ${cells.length} ô đường'), findsOneWidget);
      await drag.up();
      await tester.pump();
      final actual = game.at(s[4])!;
      expect(preview.type, actual.type);
      expect(preview.battleLevel, actual.battleLevel);
      expect(preview.module, actual.module);
      expect(cells, game.coverage(actual), reason: actual.label);
    }

    Tower place(TowerType type, int rank, {bool target = false}) {
      final t = game.preview(target ? s[4] : s[0], type);
      game.towers.add(t);
      run.chips = rank - 1;
      for (var i = 1; i < rank; i++) {
        expect(run.upgrade(t.slot), isTrue);
      }
      return t;
    }

    for (final type in TowerType.values) {
      for (final rank in [1, 3]) {
        game.towers.clear();
        place(type, rank);
        await check('Đặt ·');
      }
    }
    for (final (a, b, label) in [
      (2, 1, 'Nâng lên cấp 3'),
      (3, 1, 'Đổi chỗ'),
      (1, 3, 'Đổi chỗ'),
    ]) {
      game.towers.clear();
      place(TowerType.spore, a);
      place(TowerType.spore, b, target: true);
      await check(label);
    }
    game.towers.clear();
    place(TowerType.cannon, 3);
    final keep = place(TowerType.spore, 3, target: true);
    await check('+2 lượt nâng');
    expect(game.at(s[4]), same(keep));
    expect(keep.absorbed, TowerType.cannon);
  });

  testWidgets('Dừng cần chạm lại trong 3 giây cả lúc xếp và lúc đánh', (
    tester,
  ) async {
    for (final fight in [false, true]) {
      final run = _run(Progress())..discard(0);
      await tester.pumpWidget(
        MaterialApp(home: _screen(run), key: UniqueKey()),
      );
      if (fight) await _press(tester, 'Đánh đợt 1');
      await _press(tester, 'Dừng');
      expect(run.done, isFalse);
      await tester.pump(const Duration(milliseconds: 2999));
      expect(find.text('Chốt ván?'), findsOneWidget);
      if (fight) expect(run.ticks, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Dừng'), findsOneWidget);
      await _press(tester, 'Dừng');
      expect(run.done, isFalse);
      await _press(tester, 'Chốt ván?');
      expect(run.done, isTrue);
      expect(find.text('Điểm từ đâu'), findsOneWidget);
    }
  });

  testWidgets('Quay lại phải hỏi trước khi bỏ ván đang xếp hoặc đang đánh', (
    tester,
  ) async {
    final run = _run(Progress())..discard(0);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => _screen(run)),
            ),
            child: const Text('Vào khu'),
          ),
        ),
      ),
    );
    await _press(tester, 'Vào khu');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bỏ ván này?'), findsOneWidget);
    await _press(tester, 'Chơi tiếp');
    await tester.pumpAndSettle();
    await _press(tester, 'Đánh đợt 1');
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bỏ ván này?'), findsOneWidget);
    await _press(tester, 'Bỏ ván');
    await tester.pumpAndSettle();
    expect(find.text('Vào khu'), findsOneWidget);
    expect(find.byType(AreaScreen), findsNothing);
  });

  testWidgets('Khung chậm 500 ms chỉ bù một nhịp, hết lượt trả Gộp về 1', (
    tester,
  ) async {
    final run = _run(Progress());
    for (final s in run.area.seats) {
      run.board.towers.add(
        run.board.preview(s, TowerType.gun)..battleLevel = 3,
      );
    }
    run.tray.clear();
    await tester.pumpWidget(MaterialApp(home: _screen(run)));
    await _press(tester, 'Gộp 1');
    await _press(tester, 'Đánh đợt 1 và 2, điểm ×1,5');
    await _press(tester, '×3');
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.ticks, 6);
    for (var i = 0; i < 10; i++) {
      final before = run.ticks;
      await tester.pump(const Duration(microseconds: 16667));
      expect(run.ticks - before, inInclusiveRange(1, 2));
    }
    while (run.board.fighting) {
      run.step();
    }
    await tester.pump(const Duration(milliseconds: 50));
    expect(run.wave, 3);
    expect(find.text('Gộp 1'), findsOneWidget);
    expect(find.text('Đánh đợt 3'), findsOneWidget);
  });
}
