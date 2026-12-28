import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

const soldier = (tick: 0, column: 2, type: RobotType.soldier);
const last = (tick: 3, column: 1, type: RobotType.heavy);
const original = Scenario(
  [
    [soldier],
    [soldier],
    [soldier],
    [last],
  ],
  10,
  {},
  leader: 3,
);

void main() {
  test('Chỉ lật hai đợt trước đợt cuối, giữ lịch gốc và đầu đàn', () {
    for (final n in [1, 6, 15, 16, 55, 56, 300, 301, 600]) {
      final s = original.campaign(n);
      if (n < 16) {
        expect(s, same(original));
        continue;
      }
      final m = n < 56
          ? 2
          : n <= 300
          ? 6
          : 3.4;
      expect(s.waves.length, 6);
      expect(s.original.waves, original.waves);
      expect(s.campaign(n), same(s));
      expect(s.waves[3].single, (tick: 0, column: 6, type: soldier.type));
      expect(s.waves[4].single, (tick: 3, column: 7, type: last.type));
      expect(s.waves.last.single, last);
      expect(s.leaderHealth, (m * original.leaderHealth).round());
      expect(s.wavePower(3), 1);
      for (int i = 1; i <= 3; i++) {
        expect(s.wavePower(3 + i), closeTo(1 + i * (m - 1) / 3, 1e-8));
        final g = Game(s, seed: 1, freeFusion: true, level: n)
          ..wave = 2 + i
          ..start()
          ..steps(4);
        expect(g.leader != null, i == 3);
      }
      final old = Game(s, seed: 1, level: n)..extra = 1;
      expect(old.scenario.waves, original.waves);
      expect(old.extraHealth, Extra.health(n, 1));
      final g = Game(s, seed: 1, freeFusion: true, level: n)..extra = 1;
      final growth = n < 56
          ? 2
          : n <= 300
          ? 1.8
          : 2.1;
      expect(g.extraHealth, m * growth);
      g.extra = 2;
      expect(g.extraHealth, closeTo(m * growth * growth, 1e-8));
    }
  });

  test('Lưu v10 giữ sao, không cộng dồn lịch và không tăng quà kho', () {
    var p = Progress()..chapter = 4;
    for (int i = 1; i <= 16; i++) {
      p.stars[i] = 3;
    }
    p.prepare(loadTemplates(paths: true), loadChapter().last);
    final old = p.generated[16]!, worth = p.battleWorth(16, old);
    expect(thawScenario(freezeScenario(p.battle(16)!)).waves, old.waves);
    for (int i = 0; i < 3; i++) {
      p = Progress.decode(p.encode());
      expect(p.stars[16], 3);
      expect(p.generated[16]!.waves, old.waves);
      expect(p.battle(16)!.waves.length, old.waves.length + 2);
      expect(p.battleWorth(16, p.battle(16)!), worth);
    }
    int pay(Scenario s) => Progress.decode(p.encode())
        .finish(
          level: 16,
          earnedStars: 3,
          killsReward: s.waves.length * 150,
          waves: s.waves.length,
          stats: Game(s, seed: 1, freeFusion: true).matchStats,
        )
        .parts;
    expect(pay(p.battle(16)!), closeTo(pay(old), pay(old) * .05));
  });

  test('Quái nổi giận sau 60 giây, tăng tiếp ở giây 90, dừng khi mất máu', () {
    const s = Scenario(
      [
        [(tick: 0, column: 2, type: RobotType.flying)],
      ],
      1,
      {},
    );
    final g = Game(s, seed: 1, freeFusion: true, level: 16)
      ..start()
      ..step();
    final r = g.robots.single..frozen = 100 * hz;
    g.steps(59 * hz);
    expect(g.rage, 0);
    g.steps(hz);
    expect(g.rage, 1);
    g.steps(30 * hz);
    expect(g.rage, 2);
    r
      ..frozen = 0
      ..distance = 10 * units;
    g.energy = 1000;
    g.build(2, TowerType.gun);
    g.steps(hz);
    expect(g.rage, 0);
    final stuck = Game(s, seed: 1, freeFusion: true, level: 16)..start();
    for (int i = 0; i < 500 && !stuck.over; i++) {
      stuck.energy = 1000;
      stuck.cast(Skill.repair);
      stuck.steps(hz);
    }
    expect(stuck.phase, Phase.lost);
  });

  test('Trùm giữ máu và không nổi giận khi vẫn bị bắn', () {
    const boss = Scenario(
      [
        [soldier],
        [soldier],
      ],
      5,
      {},
      boss: true,
      bossKind: BossKind.eye,
      bossHp: 10000,
    );
    Game fight(Scenario s) => Game(s, seed: 1, level: 60, freeFusion: true)
      ..wave = s.waves.length - 1
      ..start();
    final g = fight(boss.campaign(60));
    final core = g.mother!.core;
    expect(core.maxHp, fight(boss).mother!.core.maxHp);
    core
      ..frozen = 100 * hz
      ..distance = 10 * units;
    g.energy = 1000;
    for (final c in g.positions) {
      g.build(c, TowerType.gun);
    }
    g.steps(65 * hz);
    expect(g.tick, 65 * hz);
    expect(core.hp, lessThan(core.maxHp));
    expect(g.rage, 0);
  });

  test(
    'Luật 13 phát lại ghép, module và Siêu tháp, luật 9–12 dùng lịch cũ',
    () {
      const base = Scenario(
        [
          [(tick: 100 * hz, column: 2, type: RobotType.soldier)],
          [soldier],
        ],
        10,
        {},
      );
      const gun = TowerType.gun;
      final p = Progress()
        ..modules.addAll({'pierce': 2, 'chain': 3})
        ..passives[Passive.battery] = 5;
      final field = base.campaign(16, power: 2.2);
      final g =
          Game(
              field,
              seed: 1,
              level: 16,
              freeFusion: true,
              battleModules: true,
              progress: p,
              loadout: Loadout(towers: [gun, TowerType.cannon], skills: []),
            )
            ..start()
            ..steps(80 * hz);
      for (final slot in [2, 3]) {
        expect(g.build(slot, slot == 2 ? gun : TowerType.cannon), isTrue);
        for (int i = 0; i < 2; i++) {
          expect(g.upgrade(slot), isTrue);
          g.steps(hz);
        }
      }
      expect(g.fuse(2, 3), isTrue);
      g.steps(hz);
      expect(g.switchModule(2, Module.pierce), isTrue);
      expect(g.build(6, gun), isTrue);
      for (int i = 0; i < 500 && !g.over; i++) {
        if (g.phase == Phase.rest) g.start();
        if (g.surgeOpen) expect(g.surge(2), isTrue);
        g.steps(hz);
      }
      expect(g.phase, Phase.won);
      expect(g.champion, isNotNull);
      final data = jsonDecode(record(g));
      expect([data['rules'], data['addedWaves'], data['M']], [13, 2, 2.2]);
      final copy = replay(base, record(g));
      expect(
        [copy.wall, copy.stars, copy.champion?.module, copy.champion?.absorbed],
        [g.wall, g.stars, Module.pierce, TowerType.cannon],
      );
      for (final rules in [9, 10, 11, 12]) {
        final old = Game(base, seed: 1, level: 16, battleModules: rules == 12)
          ..build(2, gun)
          ..start()
          ..steps(250 * hz);
        final source = jsonDecode(record(old))..['rules'] = rules;
        final replayed = replay(field, jsonEncode(source));
        expect(replayed.scenario.waves, base.waves);
        expect(
          [replayed.stars, replayed.wall, replayed.freeFusion],
          [old.stars, old.wall, false],
        );
      }
    },
  );
}
