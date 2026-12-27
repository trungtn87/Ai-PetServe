import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

const field = Scenario(
  [
    [(tick: 90000, column: 1, type: RobotType.soldier)],
  ],
  10,
  {RobotType.soldier: 5},
  parts: {RobotType.soldier: 2},
  herdShare: 35,
);

Game arena([int zone = 0, Challenge? goal]) {
  final g = Game(
    field.withChallenge(goal),
    seed: 3,
    level: 56 + zone * 5,
    machines: true,
  )..start();
  g.machine!.charge = 3 * ZoneMachine.interval;
  return g;
}

Robot add(
  Game g, {
  int row = 7,
  int col = 2,
  RobotType type = RobotType.soldier,
  bool leader = false,
  Herd? herd,
}) {
  final r = Robot(
    g.robots.length + 100,
    type,
    col,
    leader: leader,
    herd: herd,
    health: 1000,
  )..distance = (row - 1) * units;
  g.robots.add(r);
  return r;
}

void main() {
  test(
    'Chỉ chiến dịch từ Chương 6, đủ 20 giây, tối đa 3, giữ qua lúc nghỉ',
    () {
      expect(AreaRun(Area(88, Progress())).board.machine, isNull);
      expect(Game(field, seed: 1, level: 25, machines: true).machine, isNull);
      expect(Game(field, seed: 1, level: 26, freeFusion: true).machine, isNull);
      final g = Game(field, seed: 1, level: 26, machines: true)..start();
      final m = g.machine!;
      expect(g.issue(Order.machine), isFalse);
      g.steps(20 * hz - 1);
      expect(m.stored, 0);
      g.step();
      expect(m.stored, 1);
      expect(g.issue(Order.machine), isFalse);
      g.steps(45 * hz);
      expect(m.charge, 60 * hz);
      add(g, row: 9);
      for (final phase in [Phase.rest, Phase.choice, Phase.prepare]) {
        g
          ..phase = phase
          ..rest = 300
          ..steps(100);
        expect(g.issue(Order.machine), isFalse);
        expect(m.charge, 60 * hz);
      }
      g
        ..wave = 1
        ..phase = Phase.won
        ..extend();
      expect(g.extra, 1);
      g.start();
      expect(m.stored, 3);
    },
  );
  test('Máy ép, giới hạn vùng, sức, đầu đàn và trùm', () {
    final g = arena();
    final a = add(g, row: 6), b = add(g, row: 8, leader: true);
    final outside = [
      add(g, row: 5),
      add(g, row: 9),
      add(g, type: RobotType.flying),
      add(g, type: RobotType.digger),
    ];
    add(g, type: RobotType.swarm);
    add(g, type: RobotType.larva);
    add(g)
      ..hp = 0
      ..wakeAt = 10;
    final side = BossPart(250, 3, 1000, 0)..distance = 6 * units;
    final core = BossPart(251, 4, 1000, 0)..distance = 6 * units;
    g.mother = Mother(core, [side]);
    g.robots.add(side);
    expect(g.machine!.strength, 70);
    g.step();
    g.robots.add(core);
    expect(g.machine!.strength, 150);
    expect(g.issue(Order.machine), isTrue);
    expect(g.issue(Order.machine), isFalse);
    expect(a.hp, 100);
    expect(b.hp, 775);
    expect(side.hp, 970);
    expect(core.hp, 940);
    expect(outside.every((r) => r.hp == 1000), isTrue);
  });
  test('Van khí lạnh nhân theo sức, quái bay và đầu đàn', () {
    final g = arena(1);
    final a = add(g, row: 5, type: RobotType.flying),
        b = add(g, row: 11, leader: true);
    final c = add(g, row: 12);
    g.issue(Order.machine);
    expect(
      [a.frozen, b.frozen, c.frozen, g.machine!.freezeTicks],
      [72, 36, 0, 108],
    );
    expect(a.hp, 910);
    expect(g.machine!.damage, 112500);
  });
  test('Axit khóa sức, trừ giáp, diệt Nấm xác vừa vào vùng', () {
    final g = arena(2);
    for (int i = 0; i < 10; i++) {
      add(g, row: 8);
    }
    expect(g.issue(Order.machine), isTrue);
    final shroom = add(g, herd: Herd.shroom, row: 10)..hp = 2;
    final other = add(g, row: 9)..cracked = 6;
    g.step();
    expect(shroom.prone, isFalse);
    expect(g.robots, isNot(contains(shroom)));
    expect(other.cracked, 6);
    expect(g.robots.first.cracked, 4);
    expect(other.fraction, 667);
    expect(g.issue(Order.machine), isFalse);
    expect(g.machine!.charge, 2 * ZoneMachine.interval + 1);
  });
  test('Gang hòa chọn cột thấp, giữ cột 5 giây, tính cả mép 0,6', () {
    final g = arena(3);
    final a = add(g, row: 3, col: 5, type: RobotType.heavy);
    final b = add(g, col: 2)..side = 2.6;
    add(g, col: 2);
    expect(g.machine!.column, 2);
    g.issue(Order.machine);
    add(g, col: 5, leader: true);
    g.steps(hz);
    expect(g.machine!.column, 2);
    expect(g.issue(Order.machine), isFalse);
    expect(a.hp, 1000);
    expect(b.hp, 988);
    g.steps(4 * hz);
    expect(g.machine!.active, 0);
    expect(g.machine!.column, 5);
  });
  test('Kén nổ lùi theo đường, bay chéo, sát cửa và sát tường', () {
    final g = arena(4);
    final air = add(g, type: RobotType.flying, col: 1)
      ..launch = 1
      ..landing = 2
      ..glide();
    final wall = add(g, col: 6)
      ..distance = end
      ..touched = true;
    final heavy = add(g, col: 7, type: RobotType.heavy);
    final still = [
      add(g, col: 3),
      add(g, type: RobotType.nest),
      add(g, type: RobotType.worm),
    ];
    for (final c in [1, 7]) {
      add(g, col: c)
        ..path = [for (int i = 1; i <= 13; i++) (column: c, row: i)]
        ..follow(6 * units);
    }
    for (int i = 0; i < 3; i++) {
      add(g, row: 3);
    }
    expect(g.machine!.strength, 100);
    g.issue(Order.machine);
    expect(air.x, closeTo(1 + 4 / 12, 1e-6));
    expect(wall.distance, end - 2 * units);
    expect(heavy.distance, 5 * units);
    expect(still.every((r) => r.distance == 6 * units), isTrue);
    expect(
      g.robots.where((r) => r.path != null).every((r) => r.travel == 4 * units),
      isTrue,
    );
    expect(g.robots.last.distance, 0);
    g.steps(5 * hz);
    expect(g.touched, 0);
  });
  test('Xích chia sát thương máy và giữ đúng tổng', () {
    final g = arena();
    final a = add(g, herd: Herd.chain);
    final b = add(g, row: 5, herd: Herd.chain);
    a.partner = b;
    b.partner = a;
    g.issue(Order.machine);
    expect([a.hp, b.hp, g.machine!.damage], [970, 970, 60000]);
  });
  test('Bọc nổ, hồi sinh, màng nhầy, băng và phần thưởng', () {
    final g = arena();
    add(g, herd: Herd.bomb).hp = 1;
    final near = add(g, col: 3);
    final shroom = add(g, col: 6, herd: Herd.shroom)..hp = 1;
    final crab = add(g, col: 7, herd: Herd.crab);
    final shield = add(g, col: 7)..shield = 500000;
    final energy = g.energy;
    g.issue(Order.machine);
    expect(near.hp, 300);
    expect(shroom.prone, isTrue);
    expect(crab.iceBlock, 500000);
    expect(shield.shield, 200000);
    expect([g.killed, g.energy - energy, g.partsFromKills], [1, 5, 2]);
  });
  test('Không vi phạm thử thách, không ghi vào tháp hay thông thạo', () {
    for (final id in [
      ChallengeId.noBurst,
      ChallengeId.noSkills,
      ChallengeId.feared,
    ]) {
      final g = arena(0, Challenge(id, element: Element.cay));
      g.build(2, TowerType.gun);
      g.history.first.credit(10000);
      add(g);
      g.issue(Order.machine);
      expect(g.history.first.damage, 10);
      expect(g.challengeMet, isTrue);
      if (id == ChallengeId.feared) expect(g.fearedPercent, 100);
    }
  });
  test('Kết thúc đúng một lần và giữ lượt sang đợt sau', () {
    final g = Game(singleSoldierWaves(), level: 56, seed: 1, machines: true)
      ..start()
      ..step();
    g.robots.first
      ..distance = 6 * units
      ..hp = 1;
    g.machine!.charge = 2 * ZoneMachine.interval;
    expect(g.issue(Order.machine), isTrue);
    expect(g.phase, Phase.rest);
    expect(g.durations, hasLength(1));
    g.start();
    expect(g.machine!.stored, 1);
  });
  test('Từng khu phát lại đúng cả lệnh máy, luật 13 giữ M', () {
    for (int z = 0; z < 5; z++) {
      final n = 56 + z * 5;
      final s = Scenario(
        [
          [
            for (int i = 0; i < 14; i++)
              (tick: 15 * hz, column: 2, type: RobotType.soldier),
          ],
        ],
        100,
        {},
      );
      final g = Game(s, seed: 1, machines: true, level: n, freeFusion: true)
        ..start();
      for (int t = 0; !g.over && t < 300 * hz; t++) {
        g.machine!.decide();
        g.step();
      }
      expect(g.over, isTrue);
      expect(g.machine!.uses, greaterThan(0));
      final data = record(g);
      expect(jsonDecode(data)['rules'], 14);
      final copy = replay(s, data);
      expect(
        [copy.stars, copy.wall, copy.machine!.uses],
        [g.stars, g.wall, g.machine!.uses],
      );
    }
    final original = singleSoldierWaves();
    final old = Game(
      original.campaign(56, power: 4.3),
      seed: 1,
      freeFusion: true,
      level: 56,
    );
    final copy = replay(original, record(old));
    expect(copy.scenario.finalPower, 4.3);
    expect(copy.machine, isNull);
  });
  test('Máy đánh giúp ra lệnh máy khi có đủ mục tiêu', () {
    final deputy = Deputy(Progress(), field, 56);
    final plan = deputy.plans.first;
    final g = deputy.open(plan)..start();
    g.machine!.charge = 3 * ZoneMachine.interval;
    for (int i = 0; i < 6; i++) {
      add(g);
    }
    Deputy.command(g, plan).think();
    expect(g.machine!.uses, 1);
  });
}
