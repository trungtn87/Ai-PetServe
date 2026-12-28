import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

Game encounter(
  int zone, {
  MapLayout layout = MapLayout.straight,
  bool acts = true,
}) => Game(
  Scenario(
    const [
      [(tick: 90 * hz, column: 2, type: RobotType.soldier)],
    ],
    10,
    const {},
    boss: true,
    bossKind: BossKind.at(zone),
    layout: layout,
  ),
  seed: 1,
  level: 60 + 5 * zone,
  bossActs: acts,
  zoneMachines: true,
)..start();

void main() {
  test('Hai mốc và chặn sát ngưỡng, choáng đứng yên', () {
    final g = encounter(0), m = g.mother!, r = m.core;
    expect(r.maxHp, 4560);
    r.distance = end;
    g.hurt(r, r.maxHp * 30 ~/ 100 - 1);
    expect(m.act, 1);
    g.hurt(r, 1);
    expect(m.castLeft, 7 * hz);
    g.hurt(r, r.hp - m.castGoal - 1);
    expect(m.casting, isTrue);
    g.hurt(r, 1);
    expect([m.blocked, m.stagger], [1, 3 * hz]);
    final hp = r.hp;
    g.hurt(r, 10);
    expect(r.hp, hp - 15);
    g.steps(3 * hz - 1);
    expect(g.wall, g.maxWall);
    expect(m.clock, 0);
    g.step();
    g.hurt(r, r.hp - r.maxHp * 35 ~/ 100);
    expect([m.act, m.castLeft, m.phase], [3, 7 * hz, BossPhase.exposed]);
    g.hurt(r, 10000);
    g.steps(8 * hz);
    expect(m.attackAt, isNegative);
    expect(m.casting, isFalse);
  });
  test('Một phát xuyên hai mốc vẫn nạp theo thứ tự', () {
    final g = encounter(0), m = g.mother!;
    g.hurt(m.core, 3300);
    expect(m.act, 2);
    g.steps(7 * hz);
    expect(m.attackAt, 7 * hz - 1);
    g.step();
    expect(m.act, 3);
    g.steps(8 * hz);
    expect(m.casting, isFalse);
    expect(g.wall, g.maxWall * 64 ~/ 100);
  });
  test('Cụm máy không giết thân, không màng, lao mỗi 6 giây', () {
    final g = encounter(0), m = g.mother!, r = m.core;
    expect(m.kind, BossKind.queen);
    expect(m.mad, isTrue);
    expect(BossKind.values, hasLength(4));
    expect(BossKind.queen.isMad(3), isFalse);
    expect(BossKind.queen.isMad(16), isFalse);
    expect(m.pods.map((p) => p.column), [3, 5]);
    g.hurt(m.pods.first, 10000);
    expect([r.hp, m.stagger], [r.maxHp - r.maxHp * 6 ~/ 100, 2 * hz]);
    g.steps(2 * hz);
    g.hurt(r, 1200);
    expect([r.shield, m.pause, m.casting], [0, 0, true]);
    g.steps(7 * hz + 6 * hz - 1);
    final at = r.distance;
    g.step();
    expect(r.distance - at, greaterThanOrEqualTo(units));
    expect(m.abilityIndex, 0);
    r.hp = 1;
    g.hurt(m.pods.last, 10000);
    expect(r.hp, 1);
    expect(m.stagger, greaterThanOrEqualTo(2 * hz));
    final p = Progress()..felled(m.kind);
    expect(p.beaten(BossKind.queen), 1);
  });
  test('Hai cổng, trừ khiên trước khi trừ đúng cổng', () {
    final g = encounter(0, layout: MapLayout.twoGates);
    final r = g.mother!.core..gate = 1;
    g.phase = Phase.choice;
    g.choices = [Tactic.barrier];
    expect(g.choose(Tactic.barrier), true);
    g.phase = Phase.battle;
    expect(g.barrier, 150);
    g.hurt(r, r.maxHp ~/ 3);
    g.steps(7 * hz);
    expect(g.barrier, 0);
    expect(g.gateWalls, [
      g.gateMaxWalls.first,
      g.gateMaxWalls.last - g.maxWall * 18 ~/ 100 + 150,
    ]);
  });
  for (int z = 0; z < 5; z++) {
    test('Đòn lớn khu $z · không trễ khi trói, đông', () {
      final g = encounter(z), m = g.mother!, r = m.core;
      for (final slot in [1, 2, 3, 5]) {
        g.towers.add(
          Tower(slot, TowerType.gun)
            ..damage = slot * 10
            ..reload = 999,
        );
      }
      r.hp = r.maxHp * 70 ~/ 100;
      g.hurt(r, 1);
      r.frozen = r.bound = 500;
      expect(m.castLeft, 7 * hz);
      expect(r.shield, z == 4 ? r.maxHp * 50 : 0);
      g.steps(7 * hz - 1);
      expect(m.attackAt, isNegative);
      expect(r.distance, 0);
      expect(g.wall, g.maxWall);
      g.step();
      final at = m.attackAt;
      expect(at, isNonNegative);
      expect(g.maxWall - g.wall, g.maxWall * const [18, 0, 9, 18, 0][z] ~/ 100);
      final targets = switch (z) {
        1 => [5, 3, 2],
        2 => [5, 3],
        _ => <int>[],
      };
      expect(m.locked, targets);
      for (final t in g.towers) {
        expect(t.offline, targets.contains(t.slot) ? 4 * hz : 0);
      }
      final called = g.robots.where((r) => r.summoned);
      if (z == 1) {
        expect(called.where((r) => r.type == RobotType.flying), hasLength(6));
      }
      if (z == 3) {
        expect(
          called.where((r) => r.type == RobotType.runner).map((r) => r.column),
          [2, 3, 5, 6],
        );
      }
      if (z == 4) {
        expect(called.where((r) => r.type == RobotType.larva), hasLength(16));
        expect(
          called.where((r) => r.type == RobotType.heavy).map((r) => r.column),
          [2, 6],
        );
      }
      g.steps(hz);
      expect(m.attackAt, at);
    });
    test('Khu $z · phát lại luật 15 và giữ máu luật 14', () {
      final old = encounter(z, acts: false);
      expect(
        old.mother!.core.maxHp,
        old.bossKind.parts(old.scenario.bossHealth).body,
      );
      expect(old.mother!.mad, isFalse);
      final s = Scenario(
        const [[]],
        10,
        const {},
        boss: true,
        bossKind: BossKind.at(z),
        hpPercent: 30,
      );
      final deputy = Deputy(Progress(), s, 60 + 5 * z),
          plan = deputy.plans.first;
      final g = deputy.open(plan), c = Deputy.command(g, plan)..think();
      g.start();
      while (!g.over && g.tick < 600 * hz) {
        c.think();
        g.step();
      }
      expect(g.over, true);
      final data = record(g);
      expect(jsonDecode(data)['rules'], 15);
      final copy = replay(s, data);
      expect(
        [copy.wall, copy.stars, copy.mother!.blocked],
        [g.wall, g.stars, g.mother!.blocked],
      );
    });
  }
}
