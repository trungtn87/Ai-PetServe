import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';

import 'helpers.dart';

Game sandbox() {
  final scenario = loadScenario();
  // Giữ đợt mở để có thể đo từng phát trước khi nhóm tiếp theo xuất hiện.
  return Game(
    Scenario(
      List.filled(4, [(tick: 65 * hz, column: 3, type: RobotType.soldier)]),
      10,
      scenario.rewards,
    ),
    seed: 1,
  )..start();
}

Robot put(Game g, RobotType type, int column, {double y = 10}) {
  final r = Robot(100 + g.robots.length, type, column)
    ..distance = (y * units).round();
  g.robots.add(r);
  return r;
}

void main() {
  test('Tường, ô lõi, tiền đầu, mua bán và vùng bắn', () {
    final g = Game(loadScenario(), seed: 0)..steps(5000);
    expect([g.tick, g.wall, g.energy], [0, 1000, 150]);
    for (final col in [0, 4, 8]) {
      expect(g.build(col, TowerType.gun), isFalse);
    }
    expect(g.build(1, TowerType.ice), isTrue);
    expect(g.build(1, TowerType.gun), isFalse);
    expect(g.build(3, TowerType.cannon), isFalse);
    expect(g.sell(1), isTrue);
    expect(g.energy, 112.5);
    expect(g.sell(1), isFalse);
    expect(g.history.single.sold, isTrue);
    for (final (type, width, depth) in [
      (TowerType.gun, 3, 8),
      (TowerType.cannon, 5, 10),
      (TowerType.ice, 3, 5),
    ]) {
      final inRange = [
        for (var c = 1; c <= 7; c++)
          for (var r = 1; r <= 14; r++)
            if (type.covers(3, c, r)) (c, r),
      ];
      expect(inRange.length, width * depth);
      expect(inRange.first, (3 - width ~/ 2, 14 - depth));
      expect(inRange.last, (3 + width ~/ 2, 13));
    }
  });

  test('Robot đi đúng tốc độ, dừng và đánh tường theo giây', () {
    for (final (type, speed, dps) in [
      (RobotType.soldier, .7, 5),
      (RobotType.runner, 1.3, 3),
      (RobotType.heavy, .4, 15),
      (RobotType.swarm, .8, 2),
    ]) {
      final g = sandbox();
      final r = put(g, type, 1, y: 0);
      g.steps(hz);
      expect(r.y, speed);
      expect(g.energy, 154);
      r.distance = end - 1;
      g.steps(1 + hz);
      expect(r.distance, end);
      expect(g.wall, 1000 - dps);
    }
  });

  test('Chạy chọn cột yếu, Đàn đủ 10, JSON sai bị chặn', () {
    final g = Game(loadScenario(), seed: 2)
      ..build(2, TowerType.gun)
      ..build(6, TowerType.gun)
      ..start()
      ..steps(9 * hz);
    expect(g.robots.where((r) => r.type == RobotType.runner).single.column, 4);
    expect(
      g.scenario.waves.first.where((s) => s.type == RobotType.swarm).length,
      20,
    );
    expect(() => Scenario.parse('{"waves":[]}'), throwsFormatException);
  });

  test(
    'Súng máy bắn 5 phát/giây, Giáp trừ 5 từng phát, quá tải ×2 đúng 6 giây',
    () {
      final g = sandbox()..build(2, TowerType.gun);
      final r = put(g, RobotType.heavy, 3);
      g.steps(hz);
      expect(r.hp, 385);
      expect(g.overload(2), isTrue);
      expect(g.energy, 54);
      expect(g.overload(2), isFalse);
      g.steps(6 * hz);
      expect(r.hp, 205);
      expect(g.at(2)!.boost, 0);
      g.steps(hz);
      expect(r.hp, 190);
      g.steps(13 * hz - 1);
      expect(g.overload(2), isFalse);
      g.step();
      expect(g.overload(2), isTrue);
    },
  );

  test('Pháo nổ bán kính 1,2 ô, chu kỳ 2 giây, bắn liền ba quả', () {
    final g = sandbox()..build(3, TowerType.cannon);
    final target = put(g, RobotType.heavy, 4);
    final near = put(g, RobotType.heavy, 5, y: 9.4);
    final far = put(g, RobotType.heavy, 5, y: 9.3);
    g.steps(2 * hz);
    expect([target.hp, near.hp, far.hp], [355, 355, 400]);
    g.step();
    expect(g.overload(3), isTrue);
    expect([target.hp, near.hp, far.hp], [175, 175, 400]);
    expect(g.at(3)!.damage, 450);
  });

  test('Băng giảm 40% không cộng dồn, đóng băng cả robot đang đánh tường', () {
    final g = sandbox()
      ..build(1, TowerType.ice)
      ..build(2, TowerType.ice);
    final r = put(g, RobotType.soldier, 1);
    g.steps(hz);
    expect(r.y, 10.42);
    expect(g.towers.fold(0, (n, t) => n + t.slowTicks), hz);
    g.energy = 50;
    put(g, RobotType.heavy, 2, y: 13);
    expect(g.overload(1), isTrue);
    g.steps(2 * hz);
    expect([g.wall, r.hp, r.y], [1000, 60, 10.42]);
    g.steps(hz);
    expect(g.wall, 985);
    expect(g.at(1)!.damage, 0);
  });

  test('Không kích trúng cả hàng, thưởng một lần, hồi sau 40 giây', () {
    final g = sandbox();
    put(g, RobotType.soldier, 1);
    final heavy = put(g, RobotType.heavy, 7);
    final other = put(g, RobotType.runner, 2, y: 9.99);
    expect(g.strike(14), isFalse);
    expect(g.strike(11), isTrue);
    expect([g.energy, heavy.hp, other.hp, g.robots.length], [152, 325, 35, 2]);
    g.steps(40 * hz - 1);
    expect(g.strike(13), isFalse);
    g.step();
    expect(g.strike(13), isTrue);
  });

  test('Dời khi đánh tốn 25, ngừng đúng 60 nhịp, giữ hồi chiêu', () {
    final g = sandbox()
      ..build(2, TowerType.gun)
      ..overload(2);
    put(g, RobotType.soldier, 7);
    expect(g.move(2, 4), isFalse);
    expect(g.move(2, 7), isTrue);
    expect(g.energy, 25);
    g.steps(60);
    expect(g.at(7)!.damage, 0);
    expect(g.at(7)!.cooldown, 540);
    g.step();
    expect(g.at(7)!.damage, 8);
  });

  test('Nghỉ có một lần đổi hoặc dời miễn phí, bỏ qua hoặc chạy hết giờ', () {
    final g = Game(Scenario(List.filled(4, []), 10, {}), seed: 1)
      ..build(1, TowerType.cannon)
      ..build(2, TowerType.gun)
      ..start()
      ..step();
    expect(g.phase, Phase.rest);
    expect(g.move(1, 2), isTrue);
    expect(g.at(2)!.type, TowerType.cannon);
    expect(g.at(1)!.type, TowerType.gun);
    expect(g.move(2, 3), isFalse);
    final energy = g.energy;
    g.steps(10 * hz);
    expect(g.energy, energy);
    expect(g.wave, 2);
    g.step();
    expect(g.move(2, 3), isTrue);
    g.start();
    expect(g.wave, 3);
    expect(g.fighting, isTrue);
  });

  test('Hạ robot cuối sớm bằng Không kích thì nghỉ ngay trong cùng nhịp', () {
    final g = Game(singleSoldierWaves(), seed: 1)
      ..start()
      ..steps(hz);
    expect(g.robots, hasLength(1));
    expect(g.strike(1), isTrue);
    expect(g.phase, Phase.rest);
    expect(g.rest, 10 * hz);
    expect(g.durations, [hz]);
  });

  test('Bàn trống giữa hai nhóm vẫn phải chờ robot chưa ra', () {
    final g = sandbox()..steps(60 * hz);
    expect(g.robots, isEmpty);
    expect(g.fighting, isTrue);
    g.steps(6 * hz);
    expect(g.robots, hasLength(1));
    expect(g.wave, 1);
  });

  test('Đợt giữa còn robot sau 70 giây vẫn tiếp tục đến khi hạ hết', () {
    final g = sandbox()..steps(71 * hz);
    expect(g.fighting, isTrue);
    expect(g.wave, 1);
    expect(g.durations, isEmpty);
    final robot = g.robots.single;
    final y = robot.y;
    g.step();
    expect(robot.y, greaterThan(y));
    g.strike(robot.row);
    expect(g.phase, Phase.rest);
    expect(g.durations, [71 * hz + 1]);
  });

  test('Đợt cuối qua 70 giây còn robot thì chưa thắng, hạ hết mới thắng', () {
    final g = Game(singleSoldierWaves(), seed: 1)..build(2, TowerType.gun);
    for (var i = 1; i <= 3; i++) {
      g.start();
      g.steps(10 * hz);
      expect(g.phase, Phase.rest);
      expect(g.durations.last, lessThan(10 * hz));
    }
    g.sell(2);
    g.start();
    g.steps(71 * hz);
    expect(g.wave, 4);
    expect(g.phase, Phase.battle);
    expect(g.robots, hasLength(1));
    expect(g.wall, inExclusiveRange(0, wallHp));
    expect(g.durations, hasLength(3));
    g.strike(13);
    expect(g.robots, isEmpty);
    expect(g.phase, Phase.won);
    expect(g.durations.last, 71 * hz);
  });

  test('Đổi ưu tiên và tự về gần nhất khi mục tiêu chết', () {
    final g = sandbox()..build(2, TowerType.gun);
    final t = g.at(2)!;
    final near = put(g, RobotType.runner, 1, y: 11);
    final strong = put(g, RobotType.soldier, 1);
    final danger = put(g, RobotType.heavy, 3)..hp = 30;
    final weak = put(g, RobotType.swarm, 2);
    expect(t.target(g.robots), near);
    for (final (priority, r) in [
      (Priority.strongest, strong),
      (Priority.weakest, weak),
      (Priority.danger, danger),
      (Priority.focus, strong),
    ]) {
      expect(g.aim(2, priority, r.id), isTrue);
      expect(t.target(g.robots), r);
    }
    g.strike(11);
    expect(t.priority, Priority.nearest);
    expect(t.target(g.robots), near);
  });
}
