import 'package:z_def/core/evolution_bot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bot_labels.dart';

import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/evolution.dart';

import 'helpers.dart';

// Hai Phá tường đánh vào khoảng trống. Dùng Không kích ở đợt 2.
// Đối chứng chọn Xả tụ nhưng không quá tải, hoặc chọn Trinh sát sâu
// và không dời tháp khi đo riêng chi phí quá tải.
Game tact(Tactic t, int count, int delay, bool use) {
  final group = [
    for (int i = 0; i < count; i++)
      (
        tick: delay * hz,
        column: t == Tactic.scout ? 1 : 2,
        type: RobotType.soldier,
      ),
  ];
  const breach = (tick: 0, column: 4, type: RobotType.breaker);
  final s = Scenario(
    [
      [breach, breach],
      [(tick: 0, column: 2, type: RobotType.soldier)],
      group,
    ],
    10,
    {},
    parts: {RobotType.soldier: 1},
  );
  for (int seed = 0; seed < 100; seed++) {
    final g = Game(s, seed: 1, tacticSeed: seed);
    g.build(1, TowerType.gun);
    g.start();
    while (g.fighting) {
      g.step();
    }
    g.build(5, TowerType.cannon);
    g.build(6, TowerType.gun);
    g.build(7, TowerType.gun);
    g.start();
    for (int k = 0; k < 5; k++) {
      g.step();
    }
    g.strike(1);
    while (g.fighting) {
      g.step();
    }
    final control = t == Tactic.discharge ? Tactic.scout : Tactic.discharge;
    if (!g.choices.contains(t) || !g.choices.contains(control)) continue;
    g.choose(use ? t : control);
    if (t == Tactic.scout && g.forecast.isNotEmpty) {
      g.move(5, g.forecast.first.column + 1);
    }
    if (t == Tactic.energy) g.build(2, TowerType.cannon);
    g.start();
    while (!g.over && g.tick < 150 * hz) {
      g.step();
      if (t == Tactic.power && g.waveTick == 15 * hz) {
        g.build(2, TowerType.cannon);
      }
      if (t == Tactic.discharge && g.waveTick == 8 * hz) g.overload(1);
      if (t == Tactic.refresh && g.waveTick == hz) g.strike(1);
    }
    return g;
  }
  throw StateError(t.name);
}

Game drill(
  Mutation m,
  int rank,
  int count,
  RobotType type,
  int interval,
  int hp,
) {
  final p = Progress()
    ..samples[m] = 100
    ..stars[1] = 3;
  if (rank > 0) p.tech[m] = rank;
  final wave = [
    for (var i = 0; i < count; i++)
      (
        type: type,
        tick: i * interval,
        column: m == Mutation.scatter ? 2 + i % 2 : 2,
      ),
  ];
  final s = Scenario([wave], 10, {}, hpPercent: hp);
  final g = Game(s, seed: 1, progress: p, mutations: [m]);
  if (m == Mutation.resist) {
    g.build(1, TowerType.ice);
    g.build(3, TowerType.gun);
  } else if (m == Mutation.scatter) {
    g.build(3, TowerType.cannon);
    g.build(6, TowerType.gun);
  } else {
    g.build(1, TowerType.gun);
    g.build(3, TowerType.gun);
  }
  g.start();
  while (!g.over && g.tick < 150 * hz) {
    g.step();
  }
  return g;
}

Game flank(int rank, int count) {
  final p = Progress()..samples[Mutation.flank] = 100;
  if (rank > 0) p.tech[Mutation.flank] = rank;
  final wave = List<Spawn>.filled(count, (
    tick: 0,
    column: 7,
    type: RobotType.breaker,
  ));
  final s = Scenario(
    [
      [(tick: 0, column: 1, type: RobotType.soldier)],
      wave,
    ],
    10,
    {},
  );
  final g = Game(s, seed: 1, progress: p, mutations: [Mutation.flank]);
  for (int c in [1, 2, 3]) {
    g.build(c, TowerType.gun);
  }
  g.start();
  while (g.fighting) {
    g.step();
  }
  g.move(1, 7);
  g.move(2, 6);
  g.start();
  while (!g.over) {
    g.step();
  }
  return g;
}

void main() {
  test('Mệnh lệnh · 8 cặp trận cùng đội hình và seed giao chiến', () {
    for (final t in Tactic.values) {
      final count = t == Tactic.focus ? 14 : 12;
      final delay = t == Tactic.power ? 15 : 0;
      final a = tact(t, count, delay, false);
      final b = tact(t, count, delay, true);
      expect(a.choices, b.choices);
      expect(b.tactic, t);
      expect(a.over && b.over, isTrue);
      expect(
        b.stars > a.stars || (b.wall - a.wall) * 10 >= b.maxWall,
        isTrue,
        reason: t.label,
      );
      final copy = replay(b.scenario, record(b));
      expect(copy.wall, b.wall);
      expect(copy.tactic, b.tactic);
      expect(copy.kills, b.kills);
      expect(copy.durations, b.durations);
      expect(record(copy), record(b));
      // ignore: avoid_print
      print('${t.botLabel} | ${a.wall} → ${b.wall} / ${b.maxWall}');
    }
  });
  test('Công nghệ · bài thử từng biến đổi, cấp 0 và 3', () {
    for (final m in Mutation.values) {
      Game play(int rank) {
        if (m == Mutation.flank) return flank(rank, 12);
        return drill(
          m,
          rank,
          m == Mutation.divide ? 24 : 18,
          RobotType.soldier,
          m == Mutation.scatter ? hz : 0,
          switch (m) {
            Mutation.shield => 100,
            Mutation.scatter => 200,
            _ => 150,
          },
        );
      }

      final a = play(0), b = play(3);
      expect(a.plan.affected.containsKey(m), isTrue);
      expect(a.plan.waves, b.plan.waves);
      expect(a.over && b.over, isTrue);
      expect(
        (b.wall - a.wall) * 10,
        greaterThanOrEqualTo(b.maxWall),
        reason: m.label,
      );
      // ignore: avoid_print
      print(
        '${EvolutionReport.mutationLabel(m)} | ${a.wall} → ${b.wall} / ${b.maxWall}',
      );
    }
  });
  test('MOTHER-01 · cùng bốn Súng máy, hai Phòng không, chỉ đổi mục tiêu', () {
    final p = Progress();
    for (int n = 1; n <= 4; n++) {
      p.stars[n] = 3;
    }
    const gun = TowerType.gun, aa = TowerType.antiAir;
    p.towers.addAll({gun: 6, aa: 6});
    p.modules.addAll({'twin': 1, 'chain': 1});
    p.passives.addAll({
      Passive.battery: 3,
      Passive.wall: 2,
      Passive.generator: 2,
    });
    final kit = Loadout(
      towers: [gun, aa],
      skills: [Skill.strike, Skill.repair],
      modules: {gun: 'chain', aa: 'twin'},
    );
    final s = loadChapter().last;
    Game run(bool pods) => ChapterBot(catalog).play(
      s,
      p,
      kit,
      formation: [gun, gun, gun, gun, aa, aa],
      podsFirst: pods,
      number: 5,
    );
    final a = run(false), b = run(true);
    expect(
      b.mother!.pods.every(
        (pod) =>
            b.commands.any((c) => c.order == Order.aim && c.target == pod.id),
      ),
      isTrue,
    );
    expect(b.phase, Phase.won);
    expect((b.wall - a.wall) * 10, greaterThanOrEqualTo(b.maxWall));
    final copy = replay(s, record(b));
    expect(copy.wall, b.wall);
    expect(copy.partsFromKills, b.partsFromKills);
    expect(copy.mother?.produced, b.mother?.produced);
    expect(record(copy), record(b));
    // ignore: avoid_print
    print(
      'Lõi trước | Xưởng trước | Tường tối đa\n${a.wall} | ${b.wall} | ${b.maxWall}',
    );
  });
}
