import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/squad.dart';

import 'helpers.dart';

class _Save implements ZDefStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async => value = data;
  @override
  Future<void> deleteSave() async => value = null;
}

void main() {
  testWidgets('Trinh sát mở luật, bóng đen không tiết lộ tên', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TileGrid(
            children: [HerdTile(Herd.crab), HerdTile(Herd.ghost, known: false)],
          ),
        ),
      ),
    );
    expect(find.text('Chưa gặp'), findsOneWidget);
    expect(find.text(Herd.ghost.label), findsNothing);
    expect(find.textContaining('Sợ '), findsOneWidget);
    expect(find.textContaining('Chịu '), findsOneWidget);
    await tester.tap(find.text(Herd.crab.label));
    await tester.pump();
    expect(find.textContaining(Herd.crab.tip), findsOneWidget);
  });
  testWidgets('Thẻ gặp lần đầu tự tắt sau 4 giây và giữ được qua lần lưu', (
    tester,
  ) async {
    final save = _Save();
    final p = Progress()..chapter = 12;
    for (int i = 1; i <= 55; i++) {
      p.stars[i] = 2;
    }
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          campaign: Campaign(save, p),
          level: 56,
          scenario: const Scenario(
            [
              [
                (tick: 0, column: 2, type: RobotType.soldier),
                (tick: 300, column: 3, type: RobotType.soldier),
              ],
            ],
            10,
            {},
            herdShare: 100,
          ),
          loadout: Loadout.trial,
        ),
      ),
    );
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    state.game.start();
    state.advance(200000);
    await tester.pump();
    expect(find.textContaining(Herd.bomb.tip.toLowerCase()), findsOneWidget);
    expect(Progress.decode(save.value).herds, {'bomb'});
    final tick = state.game.tick;
    state.advance(200000);
    expect(state.game.tick, greaterThan(tick));
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining(Herd.bomb.tip.toLowerCase()), findsNothing);
    state.advance(10000000);
    await tester.pump();
    expect(find.textContaining(Herd.bomb.tip.toLowerCase()), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Sổ quan sát đổi khu và chỉ mở con đã gặp', (tester) async {
    final p = Progress()..herds.add('bomb');
    final store = _Save()..value = p.encode();
    await tester.pumpWidget(
      MaterialApp(
        home: ZDefHome(
          storage: store,
          levels: loadChapter(),
          chapters: loadTemplates(paths: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sổ quan sát'));
    await tester.tap(find.text('Sổ quan sát'));
    await tester.pumpAndSettle();
    final next = find.byTooltip('Khu sau');
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    expect(find.text(Herd.bomb.label), findsOneWidget);
    expect(find.text(Herd.eater.label), findsNothing);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text(Herd.bomb.label), findsNothing);
    expect(find.byType(HerdTile), findsNWidgets(2));
    expect(
      tester.widgetList<HerdTile>(find.byType(HerdTile)).map((t) => t.herd),
      Herd.zones[1],
    );
  });
}
