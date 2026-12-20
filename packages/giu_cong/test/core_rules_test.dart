import 'package:flutter_test/flutter_test.dart';
import 'package:giu_cong/core/core.dart';

import 'helpers.dart';

void main() {
  late GameConfig config;

  setUp(() => config = exactConfig());

  Game newGame([GameMap? map]) => Game(config: config, map: map ?? straightMap(), seed: 1);

  group('Tháp bắn', () {
    test('Xung bắn robot gần lõi nhất trong tầm', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      forceBattle(game);
      final behind = putRobot(game, RobotType.normal, Lane.a, 3.0, id: 1);
      final ahead = putRobot(game, RobotType.normal, Lane.a, 4.5, id: 2);
      game.step();
      final spec = config.robot(RobotType.normal);
      expect(ahead.hp, spec.hp - config.tower(TowerType.pulse).damage);
      expect(behind.hp, spec.hp);
    });

    test('Xung không bắn robot ngoài tầm', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      forceBattle(game);
      final far = putRobot(game, RobotType.normal, Lane.b, 4.0);
      game.step();
      expect(far.hp, config.robot(RobotType.normal).hp);
    });

    test('Xung bắn đúng nhịp 0,55 giây', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      forceBattle(game);
      final robot = putRobot(game, RobotType.armored, Lane.a, 3.0);
      // Giữ robot đứng yên để chỉ đo nhịp bắn.
      var shots = 0;
      var lastHp = robot.hp;
      for (var i = 0; i < config.tickRate * 2; i++) {
        robot.dist = 3.0;
        game.step();
        if (robot.hp < lastHp) shots++;
        lastHp = robot.hp;
      }
      // 2 giây: phát đầu ngay, rồi mỗi 0,55 giây → 4 phát.
      expect(shots, 4);
    });

    test('Giáp chặn 6 sát thương mỗi phát', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      forceBattle(game);
      final robot = putRobot(game, RobotType.armored, Lane.a, 4.0);
      game.step();
      final pulse = config.tower(TowerType.pulse).damage;
      final armor = config.robot(RobotType.armored).armor;
      expect(robot.hp, config.robot(RobotType.armored).hp - (pulse - armor));
    });

    test('Pháo nổ lan trúng robot trong bán kính, bỏ robot ngoài bán kính', () {
      final game = newGame();
      game.build('a1', TowerType.cannon);
      forceBattle(game);
      final target = putRobot(game, RobotType.normal, Lane.a, 5.0, id: 1);
      final near = putRobot(game, RobotType.normal, Lane.a, 4.4, id: 2);
      final far = putRobot(game, RobotType.normal, Lane.a, 3.9, id: 3);
      game.step();
      final hp = config.robot(RobotType.normal).hp;
      final dmg = config.tower(TowerType.cannon).damage;
      expect(target.hp, hp - dmg);
      expect(near.hp, hp - dmg);
      expect(far.hp, hp);
    });
  });

  group('Chậm', () {
    test('Giảm 35% tốc độ trong vùng', () {
      final game = newGame();
      game.build('a1', TowerType.slow);
      forceBattle(game);
      final robot = putRobot(game, RobotType.normal, Lane.a, 4.0);
      game.step();
      final speed = config.robot(RobotType.normal).speed;
      expect(robot.dist - 4.0, closeTo(speed * 0.65 * config.dt, 1e-12));
      expect(robot.slowed, isTrue);
    });

    test('Hai tháp Chậm không cộng dồn', () {
      final game = newGame();
      game.build('a1', TowerType.slow);
      game.build('a2', TowerType.slow);
      forceBattle(game);
      final robot = putRobot(game, RobotType.normal, Lane.a, 5.0);
      game.step();
      final speed = config.robot(RobotType.normal).speed;
      expect(robot.dist - 5.0, closeTo(speed * 0.65 * config.dt, 1e-12));
    });

    test('Ngoài vùng đi đủ tốc độ', () {
      final game = newGame();
      game.build('a1', TowerType.slow);
      forceBattle(game);
      final robot = putRobot(game, RobotType.fast, Lane.b, 1.0);
      game.step();
      expect(robot.dist - 1.0, closeTo(config.robot(RobotType.fast).speed * config.dt, 1e-12));
    });
  });

  group('Lõi và điện', () {
    test('Lọt lõi mất 1 / 1 / 2 máu và ghi nhật ký', () {
      for (final type in RobotType.values) {
        final game = newGame();
        forceBattle(game);
        putRobot(game, type, Lane.b, 8.999);
        putRobot(game, RobotType.normal, Lane.a, 0); // giữ đợt chưa hết
        game.step();
        expect(game.coreHp, config.coreHp - config.robot(type).leak, reason: type.name);
        expect(game.leaks.single.type, type);
        expect(game.leaks.single.lane, Lane.b);
        expect(game.leaks.single.wave, 1);
      }
    });

    test('Lõi về 0 là thua', () {
      final game = newGame();
      forceBattle(game);
      for (var i = 0; i < 7; i++) {
        putRobot(game, RobotType.armored, Lane.a, 8.999, id: i);
      }
      game.step();
      expect(game.phase, GamePhase.lost);
      expect(game.coreHp, 0);
    });

    test('Qua đợt 1 nhận 90 điện, qua đợt 2 nhận 110, qua đợt 3 là thắng', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      game.build('a2', TowerType.pulse);
      game.build('b1', TowerType.pulse);
      final afterBuild = game.energy;
      game.startWave();
      game.runWave();
      expect(game.phase, GamePhase.prepare);
      expect(game.energy, afterBuild + 90);
      game.startWave();
      game.runWave();
      expect(game.energy, afterBuild + 90 + 110);
      game.startWave();
      game.runWave();
      expect(game.phase, GamePhase.won);
    });
  });

  group('Xây và gỡ', () {
    test('Gỡ tháp vừa đặt trong lượt chuẩn bị, hoàn đủ tiền', () {
      final game = newGame();
      expect(game.build('a1', TowerType.cannon), isTrue);
      expect(game.energy, config.startEnergy - config.tower(TowerType.cannon).cost);
      expect(game.remove('a1'), isTrue);
      expect(game.energy, config.startEnergy);
      expect(game.commands, isEmpty);
    });

    test('Không gỡ được tháp đặt ở đợt trước', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      game.build('a2', TowerType.pulse);
      game.startWave();
      game.runWave();
      expect(game.wave, 2);
      expect(game.canRemove('a1'), isFalse);
      expect(game.remove('a1'), isFalse);
    });

    test('Không xây giữa đợt, không xây khi thiếu điện, không xây chồng', () {
      final game = newGame();
      expect(game.build('a1', TowerType.pulse), isTrue);
      expect(game.build('a1', TowerType.slow), isFalse);
      game.build('a2', TowerType.cannon);
      game.build('b1', TowerType.slow);
      expect(game.energy, lessThan(config.tower(TowerType.slow).cost));
      expect(game.build('b2', TowerType.slow), isFalse);
      game.startWave();
      expect(game.build('m1', TowerType.pulse), isFalse);
    });
  });

  group('AI chọn phương án', () {
    test('Chọn phương án nhắm vào cánh yếu hơn', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      game.build('a2', TowerType.pulse);
      game.startWave();
      game.runWave();
      expect(game.currentPlan.plan.id, 'w2-B');
      expect(game.currentPlan.strengthA, greaterThan(game.currentPlan.strengthB));
    });

    test('Robot lọt ở một cánh làm cánh đó bị tính yếu đi', () {
      final map = straightMap();
      final strong = laneStrength(map, config, [TowerView(map.slot('a1'), TowerType.pulse)], Lane.a, 0);
      final leaked = laneStrength(map, config, [TowerView(map.slot('a1'), TowerType.pulse)], Lane.a, 3);
      expect(leaked, strong - 3 * config.aiLeakPenalty);
    });

    test('Hai cánh ngang nhau thì chọn phương án chia hai cánh nếu có', () {
      final map = straightMap();
      final split = plan('chia', null, {Lane.a: const [SpawnGroup(RobotType.normal, 1)]});
      final focus = plan('don-A', Lane.a, {Lane.a: const [SpawnGroup(RobotType.normal, 1)]});
      final choice = choosePlan(
        map: map,
        config: config,
        towers: [
          TowerView(map.slot('a1'), TowerType.pulse),
          TowerView(map.slot('b1'), TowerType.pulse),
        ],
        leakedLastWave: const {},
        options: [focus, split],
      );
      expect(choice.plan.id, 'chia');
    });

    test('Phương án đã công bố bị khóa: xây thêm không đổi phương án', () {
      final game = newGame();
      game.build('a1', TowerType.pulse);
      game.build('a2', TowerType.pulse);
      game.startWave();
      game.runWave();
      final announced = game.currentPlan.plan.id;
      game.build('b1', TowerType.pulse);
      game.build('b2', TowerType.slow);
      expect(game.currentPlan.plan.id, announced);
      game.startWave();
      expect(game.currentPlan.plan.id, announced);
    });
  });

  group('Nhật ký trận', () {
    test('Nguồn mất máu chính là cặp đợt và cánh mất nhiều máu nhất', () {
      final leaks = [
        const LeakEvent(wave: 2, lane: Lane.a, type: RobotType.normal, tick: 10, hpLost: 1),
        const LeakEvent(wave: 3, lane: Lane.b, type: RobotType.fast, tick: 20, hpLost: 1),
        const LeakEvent(wave: 3, lane: Lane.b, type: RobotType.fast, tick: 25, hpLost: 1),
        const LeakEvent(wave: 3, lane: Lane.b, type: RobotType.armored, tick: 30, hpLost: 2),
        const LeakEvent(wave: 3, lane: Lane.b, type: RobotType.fast, tick: 35, hpLost: 1),
      ];
      final source = mainLeakSource(leaks)!;
      expect(source.wave, 3);
      expect(source.lane, Lane.b);
      expect(source.hpLost, 5);
      expect(source.mainType, RobotType.fast);
      expect(
        leakSentence(leaks, config),
        '5 máu mất ở cánh B, đợt 3, chủ yếu robot nhanh. Các đợt và cánh khác mất thêm 1 máu.',
      );
    });

    test('Không lọt thì báo không robot nào lọt', () {
      expect(leakSentence(const [], config), 'Không robot nào lọt vào lõi.');
    });
  });
}
