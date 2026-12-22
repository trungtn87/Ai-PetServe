import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';

Game equipped(Module m, {int rank = 1, int level = 1, int ammo = 1}) {
  final p = Progress();
  p.towers[m.owner] = level;
  p.ammo[m.owner] = ammo;
  p.modules[m.name] = rank;
  return Game(
      const Scenario(
        [
          [(tick: 50 * hz, column: 2, type: RobotType.soldier)],
        ],
        10,
        {},
      ),
      progress: p,
      seed: 1,
      loadout: Loadout(
        towers: [m.owner],
        skills: [Skill.strike, Skill.emp],
        modules: {m.owner: m.name},
      ),
    )
    ..build(2, m.owner)
    ..start();
}

void main() {
  test('Đúng thứ tự mở tháp, kỹ năng và hai module của mỗi tháp', () {
    final p = Progress()
      ..towers.addAll({for (final t in TowerType.values) t: 6});
    for (var i = 0; i <= 5; i++) {
      final open = catalog.where((e) => e.unlocked(p));
      final towers = open
          .where((e) => e.category == Category.tower)
          .map((e) => e.id)
          .toList();
      expect(
        towers,
        TowerType.values.take([2, 3, 3, 4, 5, 5][i]).map((t) => t.name),
      );
      expect(
        open.where((u) => u.category == Category.active).map((u) => u.id),
        Skill.values.take([1, 1, 2, 2, 2, 3][i]).map((s) => s.name),
      );
      expect(
        open.where((u) => u.category == Category.module).length,
        towers.length * 2,
      );
      if (i < 5) {
        p.finish(level: i + 1, earnedStars: 1, killsReward: 0, waves: 1);
      }
    }
    expect(Module.values.map((m) => m.color).toSet(), hasLength(14));
    expect(p.available(6), isTrue);
    expect(p.available(7), isFalse);
  });
  test('Xuyên giáp, Điện chuỗi theo cấp, khiên và các đích riêng biệt', () {
    for (final n in [1, 2, 3]) {
      final g = equipped(Module.pierce, rank: n);
      final heavy = put(g, RobotType.heavy, 1);
      g.step();
      expect(heavy.hp, n == 1 ? 393 : 392);
      final chain = equipped(Module.chain, rank: n);
      final bots = [
        for (var i = 0; i < 5; i++) put(chain, RobotType.soldier, 2),
      ];
      bots.first.shield = 16000;
      chain.step();
      expect(bots.first.shield, 0);
      expect(bots.where((r) => r.hp == 52), hasLength(n));
    }
  });
  test('Chùm rải đúng số bom, Cháy đủ bốn giây kể cả sau bán', () {
    for (final n in [1, 2, 3]) {
      final g = equipped(Module.cluster, rank: n);
      final r = put(g, RobotType.heavy, 1);
      g.step();
      expect(r.hp, 355 - 5 * (2 * n + 1));
      final fire = equipped(Module.fire, rank: n);
      final victim = put(fire, RobotType.heavy, 2);
      fire.step();
      expect(victim.canRepair, isFalse);
      fire.sell(2);
      fire.steps(4 * hz);
      expect(victim.hp, 355 - 4 * [0, 5, 8, 12][n]);
      expect(victim.canRepair, isTrue);
      expect(fire.history.single.damage, 400 - victim.hp);
    }
  });
  test('Băng mở rộng, giữ chậm, đóng băng định kỳ, Giòn tăng sát thương', () {
    final g = equipped(Module.freeze, level: 10, rank: 2, ammo: 5);
    final r = put(g, RobotType.heavy, 4, y: 4);
    expect([g.slow, g.towers.first.depth, g.towers.first.width], [60, 9, 5]);
    g.steps(8 * hz - 1);
    expect(r.slowed, isTrue);
    expect(r.frozen, 0);
    g.step();
    expect(r.frozen, 44);
    final brittle = equipped(Module.brittle, rank: 2, level: 10);
    final heavy = put(brittle, RobotType.heavy, 2);
    brittle.step();
    brittle.sell(2);
    brittle.steps(45);
    expect(heavy.slowed, isTrue);
    expect(brittle.strike(heavy.row), isTrue);
    expect(heavy.hp, 307);
    brittle.step();
    expect(heavy.slowed, isFalse);
  });
  test('Tên lửa đôi, Nổ trên không, quá tải vào tối đa năm robot bay', () {
    final twin = equipped(Module.twin, rank: 3);
    final a = put(twin, RobotType.flying, 2);
    final b = put(twin, RobotType.flying, 3);
    twin.step();
    expect([a.hp, b.hp], [15, 8]);
    final burst = equipped(Module.burst, rank: 3);
    final air = put(burst, RobotType.flying, 2);
    final near = put(burst, RobotType.flying, 3);
    final ground = put(burst, RobotType.soldier, 2);
    burst.step();
    expect([air.hp, near.hp, ground.hp], [15, 15, 60]);
    final salvo = equipped(Module.twin);
    put(salvo, RobotType.soldier, 1);
    expect(salvo.overload(2), isFalse);
    final bots = [for (var i = 0; i < 6; i++) put(salvo, RobotType.flying, 1)];
    expect(salvo.overload(2), isTrue);
    expect(bots.map((r) => r.hp), [15, 15, 15, 15, 15, 50]);
    expect(
      [salvo.energy, salvo.overloads, salvo.at(2)!.cooldown],
      [10, 1, 20 * hz],
    );
  });
  test('Ion và EMP phá khiên, Chẻ thêm đúng một cột, quá tải Tia 6 giây', () {
    for (final n in [1, 2, 3]) {
      final g = equipped(Module.ion, rank: n);
      final r = put(g, RobotType.breaker, 2, y: 1)..shield = 100000;
      g.steps(hz);
      expect(r.shield, 100000 - (n + 1) * 20000);
      expect(g.cast(Skill.emp), isTrue);
      expect([r.shield, r.frozen], [0, 45]);
      final split = equipped(Module.split, rank: n)..energy = 50;
      final main = put(split, RobotType.heavy, 2, y: 2);
      final side = put(split, RobotType.breaker, 1, y: 3);
      final other = put(split, RobotType.breaker, 3, y: 2);
      expect(split.overload(2), isTrue);
      split.steps(hz);
      expect(
        [main.hp, side.hp, other.hp],
        [
          345,
          150 - [0, 30, 39, 48][n],
          150,
        ],
      );
      split.steps(5 * hz - 1);
      expect(split.at(2)!.boost, 1);
      split.step();
      expect(split.at(2)!.boost, 0);
    }
  });
  test('Đạn nâng tầm, nhịp bắn hoặc tốc độ tích Tia. Không kích cấp 5 trúng 2 hàng', () {
    expect(equipped(Module.chain, ammo: 5).towers.single.depth, 12);
    expect(equipped(Module.fire, ammo: 5).towers.single.period, 48);
    expect(equipped(Module.twin, ammo: 5).towers.single.period, 20);
    final beam = equipped(Module.ion, ammo: 5);
    final victim = put(beam, RobotType.breaker, 2, y: 1);
    beam.steps(hz);
    expect(victim.hp, lessThan(130));
    final progress = Progress();
    progress.skills[Skill.strike] = 5;
    final g = Game(singleSoldierWaves(), seed: 1, progress: progress)..start();
    final robots = [
      for (final y in [10.0, 11.0, 12.0]) put(g, RobotType.breaker, 2, y: y),
    ];
    g.strike(13);
    expect(robots.map((r) => r.hp), [150, 30, 30]);
  });
  test('Chỉ thưởng Đàn khi đủ 10 con cùng cụm, không cộng ghép hai cụm', () {
    final g = Game(loadChapter()[1], seed: 1)..start();
    for (var i = 0; i < 10; i++) {
      g.robots.add(Robot(i, RobotType.swarm, 1, group: i % 2));
    }
    g.strike(1);
    expect(g.partsFromKills, 0);
    final group = Game(loadChapter()[1], seed: 1)..start();
    for (var i = 0; i < 10; i++) {
      put(group, RobotType.swarm, 4);
    }
    group.strike(11);
    expect(group.partsFromKills, 3);
  });
  test('Phát lại ván thật với module, kỹ năng và thưởng hạ theo nhóm', () {
    final p = Progress()
      ..towers.addAll({TowerType.gun: 3, TowerType.cannon: 2});
    for (var i = 1; i <= 5; i++) {
      p.stars[i] = 2;
    }
    final kit = Loadout(
      towers: [
        TowerType.gun,
        TowerType.cannon,
        TowerType.ice,
        TowerType.antiAir,
      ],
      skills: [Skill.strike, Skill.emp],
      modules: {
        for (final m in [
          Module.chain,
          Module.fire,
          Module.brittle,
          Module.twin,
        ])
          m.owner: m.name,
      },
    );
    for (final id in kit.modules.values) {
      p.modules[id] = 2;
    }
    final game = ChapterBot(catalog).play(loadChapter()[2], p, kit);
    final log = record(game);
    final copy = replay(game.scenario, log);
    expect(record(copy), log);
    expect(
      [
        copy.wall,
        copy.partsFromKills,
        copy.durations,
        copy.kills,
        copy.contacts,
        copy.totalDamage,
      ],
      [
        game.wall,
        game.partsFromKills,
        game.durations,
        game.kills,
        game.contacts,
        game.totalDamage,
      ],
    );
  });
}
