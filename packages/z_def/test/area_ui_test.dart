import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/area_screen.dart';
import 'package:z_def/ui/board_painter.dart';

void main() {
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
    final board = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    Offset seat(int i) {
      final rect = tester.getRect(board), s = area.seats[i];
      return rect.topLeft +
          Offset(
            rect.width * (slotColumn(s) - .5) / columns,
            rect.height * (slotRow(s) - .5) / wallRow,
          );
    }

    Future<void> press(String text) async {
      await tester.tap(find.text(text));
      await tester.pump();
    }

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
    await press('Đánh lại cùng súng');
    await tester.tap(find.byKey(const Key('area-card-0')));
    await tester.pump();
    await press('Bỏ súng');
    await press('Đánh đợt 1');
    await tester.pump(const Duration(milliseconds: 50));
    final painter = tester.widget<CustomPaint>(board).painter as BoardPainter;
    expect(painter.game.tick, 4);
    await press('Dừng');
    expect(p.encode(), original);
  });
}
