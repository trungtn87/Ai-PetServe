import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';

// Chỉ số và đội hình giả để tách từng luật khỏi cân bằng chương.
Game battle(TowerType type, {Progress? progress}) =>
    Game(
        const Scenario(
          [
            [(tick: 60 * hz, column: 2, type: RobotType.flying)],
          ],
          10,
          {RobotType.flying: 2},
          parts: {RobotType.flying: 3},
          beamStep: 20,
        ),
        seed: 1,
        loadout: Loadout(towers: [type], skills: []),
        progress: progress,
      )
      ..build(2, type)
      ..start();

void main() {
  test('Kỹ năng và bị động dùng bảng theo cấp, không vượt tường tối đa', () {
    const stats = CombatRules(
      active: {
        Skill.repair: [
          (power: 2, cooldownTicks: 50),
          (power: 20, cooldownTicks: 40),
        ],
        Skill.emp: [(power: hz, cooldownTicks: 100)],
      },
      wallBonus: [200],
      extraEnergy: [20],
      extraPerSecond: [1],
      cooldownReduction: [10],
    );
    final p = Progress();
    p.skills[Skill.repair] = 2;
    p.passives.addAll({
      Passive.wall: 1,
      Passive.battery: 1,
      Passive.generator: 1,
      Passive.recovery: 1,
    });
    final g = Game(
      singleSoldierWaves(),
      seed: 1,
      progress: p,
      rules: stats,
      loadout: Loadout(
        towers: [TowerType.gun],
        skills: [Skill.repair, Skill.emp],
      ),
    )..start();
    expect([g.wall, g.energy], [1200, 170]);
    expect(g.cast(Skill.repair), isFalse);
    g.steps(hz);
    expect(g.energy, 175);
    g.robots.single.distance = end;
    g.steps(hz);
    expect(g.wall, 1195);
    expect(g.strike(13), isFalse);
    expect(g.cast(Skill.repair), isTrue);
    expect(g.cooldown(Skill.repair), 36);
    expect(g.cast(Skill.emp), isTrue);
    expect(g.cast(Skill.emp), isFalse);
    g.steps(hz);
    expect(g.wall, 1200);
    g.steps(hz);
    expect(g.wall, 1195);
    expect(g.cooldown(Skill.repair), 0);
  });
  test('Hai lần Phá tường nổ kết thúc đợt mà không có thưởng hạ', () {
    const s = Scenario(
      [
        [
          (tick: 0, column: 2, type: RobotType.breaker),
          (tick: 0, column: 6, type: RobotType.breaker),
        ],
      ],
      10,
      {RobotType.breaker: 3},
      parts: {RobotType.breaker: 4},
    );
    final g = Game(s, seed: 3)
      ..start()
      ..steps(28 * hz);
    expect(
      [g.phase, g.wall, g.touched, g.partsFromKills, g.killed],
      [Phase.won, 800, 2, 0, 0],
    );
  });
  test('Bay đúng tốc độ, chỉ tính chạm một lần, miễn Pháo và Băng', () {
    for (final type in [TowerType.cannon, TowerType.ice]) {
      final g = battle(type);
      final r = put(g, RobotType.flying, 2);
      put(g, RobotType.heavy, 2);
      g.step();
      expect(g.overload(2), isTrue);
      expect(r.frozen, 0);
      g.steps(hz - 1);
      expect([r.hp, r.y, r.slowed], [50, 10.9, false]);
      r.distance = end - 1;
      g.steps(hz + 1);
      expect([g.wall, g.touched], [994, 1]);
    }
  });

  test('Phá tường ưu tiên trước Giáp nặng, nổ một lần, không thưởng hạ', () {
    final g = battle(TowerType.ice);
    final r = put(g, RobotType.breaker, 2, y: 0);
    g.steps(hz);
    expect([r.hp, r.y], [150, .5]);
    final gun = Tower(2, TowerType.gun)..priority = Priority.danger;
    r.distance = 8 * units;
    put(g, RobotType.heavy, 2);
    expect(gun.target(g.robots), r);
    r.distance = end - 1;
    g.steps(hz);
    expect([g.wall, g.touched, g.killed, g.energy], [900, 1, 0, 83]);
    expect(g.robots, hasLength(1));
    expect(g.lossHint, contains('Nguy hiểm'));
  });

  test('Phòng không ưu tiên Bay, hồi 24 nhịp và giữ sát thương lẻ mặt đất', () {
    final g = battle(TowerType.antiAir);
    expect(g.spent, 90);
    final ground = put(g, RobotType.soldier, 2);
    final r = put(g, RobotType.flying, 4, y: 1);
    g.steps(24);
    expect([r.hp, ground.hp], [15, 60]);
    g.step();
    expect([r.hp, g.killed, g.partsFromKills], [0, 1, 3]);
    g.steps(48);
    expect(ground.hp, 39);
    expect(g.at(2)!.damage, 71);
    expect(g.build(3, TowerType.gun), isFalse);
    expect(g.strike(2), isFalse);
  });

  test('Tia xuyên cả cột và dừng tăng tại 60 mỗi giây', () {
    final g = battle(TowerType.beam);
    final targets = [
      for (final y in [1, 7])
        put(g, RobotType.breaker, 2, y: y.toDouble())..hp = 500,
    ];
    final outside = put(g, RobotType.soldier, 3);
    for (final hp in [480, 440, 380, 320]) {
      g.steps(hz);
      expect(targets.map((r) => r.hp), [hp, hp]);
      expect(outside.hp, 60);
    }
  });

  test('Cấp tháp +10%, Ụ súng mở từng ô, phát lại đúng cấu hình đầu trận', () {
    for (final rank in [1, 2]) {
      final p = Progress();
      p.passives[Passive.turret] = rank;
      p.towers[TowerType.gun] = 2;
      final g = battle(TowerType.gun, progress: p);
      expect(g.positions.length, 6 + rank);
      expect(g.move(2, g.positions.last), isTrue);
      expect(g.at(g.positions.last)!.slot, greaterThan(7));
      g.steps(90 * hz);
      final copy = replay(g.scenario, record(g));
      expect(copy.progress.encode(), p.encode());
      expect(
        [copy.energy, copy.wall, copy.spent, copy.kills, copy.phase],
        [g.energy, g.wall, g.spent, g.kills, g.phase],
      );
    }
    final p = Progress();
    p.towers[TowerType.gun] = 2;
    final g = battle(TowerType.gun, progress: p);
    final r = put(g, RobotType.soldier, 2);
    g.steps(hz);
    expect(r.hp, 16);
  });
}
