import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'boss_acts_test.dart' show encounter;
import 'helpers.dart';
import 'herds_art_test.dart' show board;
import 'ui_test.dart' show MemorySave, tap;
import 'visual_fixture.dart';

void main() {
  loadVisualFixture();
  for (int z = 0; z < 5; z++) {
    testWidgets('Ba hồi · khu $z', (tester) async {
      phone(tester);
      final level = 60 + z * 5, p = Progress()..chapter = chapterOf(level);
      for (var n = 1; n < level; n++) {
        p.stars[n] = 3;
      }
      const team = [
        TowerType.gun,
        TowerType.cannon,
        TowerType.beam,
        TowerType.ice,
      ];
      for (final t in team) {
        p.towers[t] = 7;
      }
      final s = Scenario(
        const [
          [(tick: 9000, column: 3, type: RobotType.heavy)],
        ],
        10,
        const {},
        boss: true,
        bossKind: BossKind.at(z),
        hpPercent: 300,
        layout: MapLayout.funnel,
      );
      await tester.pumpWidget(
        testApp(
          PlayScreen(
            campaign: Campaign(MemorySave(), p),
            scenario: s,
            level: level,
            loadout: Loadout(
              towers: team,
              skills: [Skill.strike, Skill.repair],
            ),
          ),
        ),
      );
      final state = tester.state<PlayScreenState>(find.byType(PlayScreen)),
          g = state.game..energy = 5000;
      for (final (i, slot) in g.seats.indexed) {
        expect(g.build(slot, team[i % team.length]), isTrue);
      }
      await tap(tester, 'Bắt đầu');
      state.advance(1000);
      state.advance(2200000);
      final m = g.mother!, r = m.core;
      if (m.mad) expect(sheetsFor(g), contains('mob_mad'));
      for (final part in [r, ...m.pods]) {
        part.distance = (z == 2 ? 9 : 5) * units;
      }
      for (int i = 0; i < 18; i++) {
        g.robots.add(
          Robot(
            100 + i,
            [RobotType.soldier, RobotType.runner, RobotType.heavy][i % 3],
            1 + i % 7,
            health: 10000,
          )..distance = (i * 1.6 % 10 * units).round(),
        );
      }
      g.machine!.charges = 2;
      Future<void> capture(String name) async {
        state.advance(35000);
        await tester.pump();
        await shot('boss_$name');
      }

      if (z == 0) await capture('mad');
      r.hp = r.maxHp * 70 ~/ 100;
      g.hurt(r, 1);
      m.castLeft = 5 * hz;
      await capture('cast_$z');
      if (z == 0) {
        g.hurt(r, r.hp - m.castGoal);
        expect(m.blocked, 1);
        await capture('blocked');
        m.stagger = 0;
        g.hurt(r, r.hp - r.maxHp * 35 ~/ 100);
        m.castLeft = 1;
        g.step();
        g.tick += 22;
        await capture('third');
      }
    });
  }
  test('160 quái và Cỗ máy điên nạp đòn', () {
    final g = encounter(0), m = g.mother!;
    m.core.distance = 5 * units;
    for (var i = 0; i < 160; i++) {
      g.robots.add(
        Robot(100 + i, RobotType.heavy, 1 + i % 7, health: 100000)
          ..distance = 7 * units
          ..bound = 2000,
      );
    }
    g.hurt(m.core, 1500);
    g.steps(10);
    final timer = Stopwatch()..start();
    g.steps(180);
    timer.stop();
    expect(m.casting, true);
    final canvas = TestRecordingCanvas();
    board(g).paint(canvas, const Size(364, 700));
    final us = timer.elapsedMicroseconds / 180,
        calls = canvas.invocations.length;
    // ignore: avoid_print
    print('160 + trùm · $us μs · $calls lệnh');
    expect(us, lessThan(1000));
    expect(calls, lessThanOrEqualTo(900));
  });
}
