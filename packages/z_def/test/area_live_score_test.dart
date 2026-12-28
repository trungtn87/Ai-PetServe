import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/area_map.dart';
import 'package:z_def/ui/area_rank.dart';
import 'package:z_def/ui/area_screen.dart';

import 'ui_test.dart' show MemorySave;

void main() {
  testWidgets('Qua khu giữa ván, xem điểm tạm rồi chốt và giữ kỷ lục cũ', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Progress()..reduced = true;
    final store = MemorySave();
    final campaign = Campaign(store, p);
    final book = p.areas;
    await t.pumpWidget(
      MaterialApp(
        home: AreaMap(
          campaign: campaign,
          seed: 71,
          clock: () => DateTime(2026, 12, 27),
          rater: (seed, snapshot, region, boss) async =>
              AreaMarks(seed, 1000, 450, 8, 1, region: region, boss: boss),
        ),
      ),
    );
    await t.pumpAndSettle();
    final tile = find.byKey(const ValueKey('area-1'));
    Future<void> tap(Finder finder) async {
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    await tap(tile);
    await tap(find.text('Vào khu'));
    AreaScreen run() => t.widget(find.byType(AreaScreen));
    final game = run().initial.$1;
    game.score.above = 1105;
    run().session!.checkPass(game);
    await back();
    expect(book.entries[1]!.top, isEmpty);
    expect(Progress.decode(store.value).areas.score, 1105);
    expect(
      find.descendant(of: tile, matching: find.text('Đang chơi')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile, matching: find.text('1.105')),
      findsOneWidget,
    );
    expect(
      t
          .widget<AreaMedal>(
            find.descendant(of: tile, matching: find.byType(AreaMedal)),
          )
          .rank,
      2,
    );
    await tap(tile);
    expect(find.text('Đang chơi · 1.105'), findsOneWidget);
    await tap(find.text('Xếp hạng'));
    expect(
      find.descendant(of: find.byType(AreaRank), matching: find.text('1.105')),
      findsOneWidget,
    );
    expect(book.entries[1]!.top, isEmpty);
    await back();
    await tap(find.text('Chơi tiếp'));
    await tap(find.text('Dừng'));
    await tap(find.text('Chốt ván?'));
    await back();
    await tap(tile);
    expect(book.current, isNull);
    expect(book.entries[1]!.best, 1105);
    expect(find.text('Kỷ lục · 1.105'), findsOneWidget);
    await tap(find.text('Vào khu'));
    run().initial.$1.score.above = 2222;
    await back();
    await tap(tile);
    expect(book.score, 2222);
    expect(find.text('Kỷ lục · 1.105'), findsOneWidget);
    expect(
      find.descendant(of: tile, matching: find.text('1.105')),
      findsOneWidget,
    );
    expect(
      t
          .widget<AreaMedal>(
            find.descendant(of: tile, matching: find.byType(AreaMedal)),
          )
          .rank,
      2,
    );
    expect(find.text('Đang chơi'), findsNothing);
  });
}
