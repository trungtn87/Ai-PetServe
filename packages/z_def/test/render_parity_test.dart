import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/mech_painter.dart';

import 'boss_acts_test.dart' show encounter;
import 'herds_art_test.dart' show board;
import 'visual_fixture.dart';

/// Chạy cùng đầu vào trên hai bản độc lập. Chỉ một bản được vẽ ra màn hình.
void main() {
  loadVisualFixture();
  const size = Size(350, 700);

  test('Vẽ năm trùm không đổi nhịp nạp đòn, máu và sát thương', () {
    for (var zone = 0; zone < 5; zone++) {
      final plain = encounter(zone), shown = encounter(zone);
      for (final game in [plain, shown]) {
        final core = game.mother!.core;
        core.distance = 5 * units;
        core.hp = core.maxHp * 70 ~/ 100;
        game.step();
        expect(game.mother!.casting, isTrue);
      }
      for (var i = 0; i < 8 * hz; i++) {
        plain.step();
        shown.step();
        if (i % 7 == 0) {
          board(shown).paint(TestRecordingCanvas(), size);
        }
        Object state(Game g) {
          final m = g.mother!;
          return (
            g.tick,
            g.wall,
            g.energy,
            g.totalDamage,
            m.core.hp,
            m.act,
            m.castLeft,
            m.stagger,
            m.blocked,
            m.attackAt,
          );
        }

        expect(state(shown), state(plain), reason: 'Khu $zone, nhịp $i');
      }
      expect(shown.progress.encode(), plain.progress.encode());
    }
  });

  test('Sinh tồn giữ điểm và bản lưu đầu đợt khi vẽ', () {
    AreaRun setup() {
      final area = Area.fromSnapshot(
        17,
        Progress(),
        weapons: const [TowerType.gun, TowerType.cannon, TowerType.ice],
        strength: .1,
      );
      final run = AreaRun(area, effects: true);
      for (final slot in area.seats) {
        if (run.tray.isEmpty) break;
        expect(run.put(0, slot), isTrue);
      }
      expect(run.begin(), isTrue);
      return run;
    }

    final plain = setup(), shown = setup();
    while (plain.board.fighting && !plain.done) {
      plain.step();
      shown.step();
      if (shown.ticks % 17 == 0) {
        board(shown.board).paint(TestRecordingCanvas(), size);
      }
    }
    expect(shown.ticks, greaterThan(0));
    expect(shown.board.phase, plain.board.phase);
    expect(shown.score.total, plain.score.total);
    expect(shown.checkpoint(), plain.checkpoint());
  });

  test('Bốn máy giữ giáp, món nhặt và kết quả khi đổi cách vẽ', () {
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
    for (final rig in Rig.values) {
      PilotRun start() => PilotRun(floor: 7, level: 11, seed: 3, rig: rig);
      final plain = start(), shown = start();
      final a = PilotBot(plain, 1, 5), b = PilotBot(shown, 1, 5);
      while (!plain.over) {
        a.think();
        b.think();
        plain.step();
        shown.step();
        if (plain.tick % 30 == 0) {
          MechPainter(
            shown,
            labels,
            still: plain.tick % 60 == 0,
          ).paint(TestRecordingCanvas(), size);
        }
      }
      Object result(PilotRun r) => (
        r.tick,
        r.armor,
        r.shield,
        r.kills,
        r.charge,
        r.surges,
        r.won,
        r.lost,
      );
      expect(result(shown), result(plain), reason: rig.name);
      expect(shown.gifts, plain.gifts);
    }
  });
}
