import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

const pending = [(tick: 90000, column: 2, type: RobotType.soldier)];
Game field(ZoneMachine kind, {Challenge? challenge, LaneMap? map}) {
  final g = Game(
    Scenario(
      [pending],
      10,
      {RobotType.soldier: 5},
      parts: {RobotType.soldier: 2},
      herdShare: 35,
      lanes: map,
      challenge: challenge,
    ),
    seed: 7,
    level: 56 + 5 * kind.index,
    zoneMachines: true,
  )..start();
  g.machine!.charges = 3;
  return g;
}

Robot put(
  Game g,
  int row, {
  int col = 2,
  RobotType type = RobotType.soldier,
  bool leader = false,
  Herd? herd,
  int health = 1000,
}) {
  final r = Robot(
    100 + g.robots.length,
    type,
    col,
    leader: leader,
    herd: herd,
    health: health,
  )..distance = (row - 1) * units;
  g.robots.add(r);
  return r;
}

BossPart boss(Game g, int row, {bool side = false}) {
  final core = BossPart(900, 4, 30000, 0)..distance = (row - 1) * units;
  final pod = BossPart(901, 2, 30000, 0)..distance = core.distance;
  g.mother = Mother(core, [pod]);
  g.robots.addAll([core, pod]);
  return side ? pod : core;
}

void main() {
  test('Chỉ bật theo cờ chiến dịch từ chương 6, kể cả bài cũ', () {
    for (final level in [1, 25, 26, 30, 56, 600]) {
      final s = singleSoldierWaves();
      expect(Game(s, seed: 1, level: level, freeFusion: true).machine, isNull);
      final g = Game(s, seed: 1, level: level, zoneMachines: true);
      expect(g.machine != null, level >= 26);
      expect(g.activateMachine(), isFalse);
    }
    final a = AreaRun(
      Area.fromSnapshot(17, Progress(), weapons: [TowerType.gun], strength: .1),
    ).board;
    expect(a.machine, isNull);
    expect(a.activateMachine(), isFalse);
  });
  test('20 giây, trữ ba lượt, giữ qua nghỉ, chọn thẻ và Đánh tiếp', () {
    final g = Game(
      const Scenario([pending, pending], 10, {}),
      seed: 1,
      level: 56,
      zoneMachines: true,
    )..start();
    final m = g.machine!;
    g.steps(20 * hz - 1);
    expect(m.charges, 0);
    expect(g.activateMachine(), isFalse);
    g.step();
    expect(m.charges, 1);
    expect(g.activateMachine(), isFalse);
    g.steps(45 * hz);
    expect([m.charges, m.chargeTicks], [3, 0]);
    put(g, 6);
    g.phase = Phase.choice;
    g.steps(100);
    expect(g.activateMachine(), isFalse);
    g.phase = Phase.rest;
    g.rest = 100;
    g.steps(50);
    expect(g.activateMachine(), isFalse);
    g.start();
    expect(g.activateMachine(), isTrue);
    g.steps(10);
    g.phase = Phase.won;
    expect(g.extend(), isTrue);
    g.steps(50);
    expect([m.charges, m.chargeTicks], [2, 10]);
    g.start();
    g.steps(20 * hz - 10);
    expect(m.charges, 3);
  });
  test('Cộng đúng từng loại, trần 150%, bỏ qua nằm, chết, chui đất', () {
    for (final type in RobotType.values) {
      final g = field(ZoneMachine.vent);
      put(g, 7, type: type);
      expect(g.machine!.power, switch (type) {
        RobotType.larva || RobotType.swarm => 5,
        RobotType.digger => 0,
        _ => 10,
      });
    }
    final g = field(ZoneMachine.press);
    put(g, 7).hp = 0;
    put(g, 7).wakeAt = 2;
    put(g, 7, type: RobotType.digger);
    put(g, 7, leader: true);
    expect(g.machine!.power, 50);
    g.step();
    boss(g, 7);
    put(g, 7);
    expect(g.machine!.power, 150);
  });
  for (final kind in ZoneMachine.values) {
    test('${kind.label} · hai mép, bay, chui, đầu đàn, trùm', () {
      final g = field(kind);
      final first = put(g, kind.top), last = put(g, kind.bottom);
      final outside = put(g, kind.top - 1);
      final air = put(g, kind.top, type: RobotType.flying);
      final hidden = put(g, 8, type: RobotType.digger);
      final leader = put(g, kind.top, leader: true);
      final core = boss(g, kind.top);
      final m = g.machine!;
      final power = switch (kind) {
        ZoneMachine.press || ZoneMachine.acid || ZoneMachine.vent => 150,
        ZoneMachine.chute => 70,
        ZoneMachine.cocoon => 80,
      };
      expect(m.power, power);
      final energy = g.energy;
      expect(g.activateMachine(), isTrue);
      expect(g.energy, energy);
      expect(g.activateMachine(), isFalse);
      if (kind.seconds > 0) g.step();
      final damage = kind.percent * power * 100 ~/ (kind.seconds > 0 ? hz : 1);
      int lost(Robot r) => (r.maxHp - r.hp) * 1000 + r.fraction;
      expect(
        [lost(first), lost(last), lost(leader)],
        [damage, damage, damage ~/ 4],
      );
      expect([lost(hidden), lost(outside)], [0, 0]);
      final hitsAir = kind == ZoneMachine.vent || kind == ZoneMachine.cocoon;
      expect(lost(air), hitsAir ? damage : 0);
      final pod = g.mother!.pods.single;
      expect(lost(pod), hitsAir ? 0 : damage);
      expect(
        lost(core),
        hitsAir
            ? 0
            : kind == ZoneMachine.chute
            ? damage
            : 2 * damage,
      );
      expect(core.frozen, 0);
      if (kind == ZoneMachine.vent) {
        expect([air.frozen, leader.frozen, m.freezeTicks], [180, 90, 630]);
      }
      if (kind.seconds > 0) {
        final later = put(g, kind.top)..bound = 10 * hz;
        first.bound = 10 * hz;
        g.steps(kind.seconds * hz - 2);
        expect(g.activateMachine(), isFalse);
        g.step();
        expect(m.running, isFalse);
        expect(m.chargeTicks, kind.seconds * hz);
        expect(lost(first), kind.percent * power * 100 * kind.seconds);
        expect(lost(later), lost(first) - damage);
        expect(later.cracked, kind == ZoneMachine.acid ? 4 : 0);
      } else {
        g.steps(hz - 1);
        expect(g.activateMachine(), isFalse);
        g.step();
        put(g, kind.top);
        expect(g.activateMachine(), isTrue);
      }
    });
  }
  test('Máng gang chọn điểm, hòa lấy cột nhỏ, không đổi giữa lượt', () {
    final g = field(ZoneMachine.chute);
    put(g, 6, col: 6, leader: true);
    put(g, 5, type: RobotType.heavy);
    put(g, 5);
    put(g, 5, type: RobotType.swarm);
    put(g, 5, type: RobotType.larva);
    expect(g.machine!.column, 2);
    g.step();
    final edge = put(g, 8)..side = 2.6;
    final out = put(g, 8)..side = 2.61;
    expect(g.machine!.column, 2);
    g.activateMachine();
    put(g, 6, col: 6, leader: true);
    g.step();
    expect([g.machine!.column, edge.hp, out.hp], [2, 1000, 1000]);
    expect(edge.fraction, greaterThan(0));
    expect(out.fraction, 0);
    g.steps(5 * hz - 1);
    expect(g.machine!.column, 6);
  });
  test('Axit diệt Nấm xác, ép cho mọc lại, Bọc nổ và Kẻ ăn sắt', () {
    for (final kind in [ZoneMachine.press, ZoneMachine.acid]) {
      final g = field(kind);
      final mushroom = put(g, 8, herd: Herd.shroom)..hp = 1;
      final eater = put(g, 8, herd: Herd.eater);
      final bomb = put(g, 8, herd: Herd.bomb)..hp = 1;
      final neighbor = put(g, 8, type: RobotType.flying);
      g.step();
      g.activateMachine();
      g.steps(4 * hz + 1);
      expect(bomb.hp, 0);
      expect(neighbor.hp, 600);
      expect(eater.meals, greaterThan(0));
      expect(mushroom.revived, kind == ZoneMachine.press);
      expect(g.robots.contains(mushroom), kind == ZoneMachine.press);
    }
  });
  test('Bộ phận bên không nạp sức, thân trùm cộng đúng 100%', () {
    final g = field(ZoneMachine.press);
    final core = boss(g, 7);
    expect(g.machine!.power, 100);
    core.hidden = hz;
    g.step();
    expect(g.machine!.power, 0);
    expect(g.activateMachine(), isFalse);
  });

  test('Máy chỉ huy giữ lượt cho tới khi đông và cần bấm', () {
    final g = Game(
      const Scenario([pending, pending], 10, {}),
      seed: 3,
      level: 56,
      zoneMachines: true,
    )..start();
    final m = g.machine!..charges = 3;
    for (int i = 0; i < 5; i++) {
      put(g, 7);
    }
    expect(g.useMachine(), isFalse);
    put(g, 7);
    g.step();
    m.charges = 2;
    expect(g.useMachine(), isFalse);
    put(g, 12);
    expect(g.useMachine(), isTrue);
    expect(m.lockedPower, 60);
  });

  test('Nạp dở đứng yên khi nghỉ và khi chọn thẻ', () {
    final g = Game(
      const Scenario([pending, pending], 10, {}),
      seed: 1,
      level: 56,
      zoneMachines: true,
    )..start();
    final m = g.machine!
      ..charges = 1
      ..chargeTicks = 39;
    g.phase = Phase.choice;
    g.steps(5 * hz);
    g.phase = Phase.rest;
    g.rest = 10 * hz;
    g.steps(5 * hz);
    expect([m.charges, m.chargeTicks], [1, 39]);
    g.start();
    g.step();
    expect([m.charges, m.chargeTicks], [1, 40]);
  });

  test('Khiên, băng, xích và phần đóng góp riêng', () {
    final g = field(ZoneMachine.press);
    final shield = put(g, 6)..shield = 500000;
    final crab = put(g, 6, herd: Herd.crab);
    final a = put(g, 6, herd: Herd.chain);
    final b = put(g, 3, herd: Herd.chain);
    g.step();
    g.activateMachine();
    expect(
      [shield.hp, shield.shield, crab.hp, crab.iceBlock],
      [1000, 320000, 1000, 620000],
    );
    expect([a.hp, b.hp, g.machine!.dealt], [910, 910, 180000]);
  });
  test('Kén nổ lùi theo đường, bay chéo và bản đồ rộng', () {
    for (final kind in [LaneKind.snake, LaneKind.four]) {
      final map = laneOf(kind, 76);
      final g = field(ZoneMachine.cocoon, map: map);
      final path = map.lanes.firstWhere(
        (l) => l.any((c) => c.row >= 3 && (c.column <= 2 || c.column >= 6)),
      );
      final i = path.indexWhere(
        (c) => c.row >= 3 && (c.column <= 2 || c.column >= 6),
      );
      final r = put(g, 3)
        ..path = path
        ..follow(i * units + units ~/ 2);
      final was = r.travel;
      expect(g.activateMachine(), isTrue);
      expect(r.travel, was - units ~/ 5);
    }
    final g = field(ZoneMachine.cocoon);
    final heavy = put(g, 9, type: RobotType.heavy);
    final leader = put(g, 9, leader: true);
    final worm = put(g, 9, type: RobotType.worm);
    final nest = put(g, 9, type: RobotType.nest);
    final fly = put(g, 6, type: RobotType.flying)
      ..launch = 1
      ..landing = 3
      ..glide();
    final x = fly.x;
    final start = put(g, 3);
    final middle = put(g, 9, col: 3);
    g.activateMachine();
    expect(
      [heavy.y, leader.y, worm.y, nest.y, start.y, middle.hp],
      [7, 7, 8, 8, 0, 1000],
    );
    expect(fly.x, lessThan(x));
    expect(fly.y, 3);
  });
  test('Kén nổ đẩy khỏi tường, vào lại chỉ tính một lần', () {
    final g = field(ZoneMachine.cocoon);
    final r = put(g, 13)..distance = end;
    g.step();
    expect(r.touched, isTrue);
    g.activateMachine();
    expect(r.distance, lessThan(end));
    g.steps(2 * hz);
    expect([r.distance, g.touched], [end, 1]);
  });
  test('Không vào thông thạo, điểm yếu, kỹ năng hay Bùng sức', () {
    for (final id in [
      ChallengeId.noSkills,
      ChallengeId.noBurst,
      ChallengeId.feared,
    ]) {
      final g = field(
        ZoneMachine.press,
        challenge: Challenge(id, element: TowerType.gun.element),
      );
      g.build(2, TowerType.gun);
      final t = g.at(2)!..credit(1000);
      put(g, 7);
      g.activateMachine();
      expect(
        [g.totalDamage, t.damage, g.matchStats.damage[TowerType.gun]],
        [1, 1, 1000],
      );
      if (id == ChallengeId.feared) expect(g.fearedPercent, 100);
      expect(g.challengeMet, isTrue);
    }
  });
  test('Hạ con cuối chốt một lần và trả đủ quà', () {
    final g =
        Game(
            const Scenario(
              [
                [(tick: 0, column: 2, type: RobotType.soldier)],
              ],
              10,
              {RobotType.soldier: 5},
              parts: {RobotType.soldier: 2},
            ),
            seed: 1,
            level: 56,
            zoneMachines: true,
          )
          ..start()
          ..step();
    final energy = g.energy;
    g.robots.single
      ..hp = 1
      ..distance = 6 * units;
    g.machine!.charges = 1;
    expect(g.activateMachine(), isTrue);
    g.step();
    expect(
      [g.phase, g.durations.length, g.energy, g.killed, g.partsFromKills],
      [Phase.won, 1, energy + 5, 1, 2],
    );
  });
  test('Đọc sức trước mỗi nhịp không làm lệch Nấm xác mọc trong axit', () {
    const s = Scenario(
      [
        [
          (tick: 20 * hz, column: 2, type: RobotType.soldier),
          (tick: 22 * hz, column: 3, type: RobotType.soldier),
        ],
      ],
      10,
      {},
      herdShare: 100,
    );
    final g = Game(s, seed: 1, level: 66, zoneMachines: true)..start();
    final m = g.machine!;
    Robot? fallen;
    var roseInAcid = false;
    while (!g.over && g.tick < 150 * hz) {
      if (fallen == null && g.robots.isNotEmpty && g.robots.first.row == 8) {
        fallen = g.robots.first;
        expect(g.strike(8), isTrue);
        expect(fallen.prone, isTrue);
      }
      if (fallen != null && m.runs == 0 && m.ready) {
        expect(g.activateMachine(), isTrue);
      }
      // Màn trận đọc sức và cột trước bước luật, bản phát lại thì không.
      m.power;
      m.column;
      g.step();
      if (!roseInAcid && fallen != null && fallen.revived) {
        expect(m.running, isTrue);
        expect(fallen.row, inInclusiveRange(8, 10));
        roseInAcid = true;
        expect(g.build(2, TowerType.gun), isTrue);
      }
    }
    expect(roseInAcid && g.over, isTrue);
    expect(g.towers.single.damage, greaterThan(0));
    expect(m.dealt, greaterThan(0));
    final copy = replay(s, record(g));
    expect(copy.wall, g.wall);
    expect(copy.towers.single.damage, g.towers.single.damage);
    expect(copy.machine!.dealt, m.dealt);
  });
  for (int rules = 9; rules <= 13; rules++) {
    test('Luật $rules · giữ lịch, M và không có máy', () {
      final s = singleSoldierWaves();
      final g = Game(
        s.campaign(56, power: 4.3),
        seed: 7,
        level: 56,
        battleModules: rules >= 12,
        freeFusion: rules >= 13,
      )..start();
      while (!g.over && g.tick < 600 * hz) {
        if (g.phase == Phase.choice) g.choose(g.choices.first);
        if (g.phase == Phase.rest) g.start();
        g.step();
      }
      expect(g.over, isTrue);
      final data = jsonDecode(record(g)) as Map<String, dynamic>;
      data['rules'] = rules;
      final copy = replay(s.campaign(56), jsonEncode(data));
      expect(copy.machine, isNull);
      expect(copy.scenario.finalPower, g.scenario.finalPower);
      expect(copy.scenario.waves, g.scenario.waves);
      expect([copy.stars, copy.wall], [g.stars, g.wall]);
    });
  }
  for (final kind in ZoneMachine.values) {
    test('Luật 14 · phát lại Máy đánh giúp · ${kind.label}', () {
      final s = Scenario(
        [
          [
            for (int i = 0; i < 10; i++)
              (tick: 20 * hz, column: 2, type: RobotType.heavy),
          ],
        ],
        10,
        {},
      );
      final deputy = Deputy(Progress(), s, 56 + 5 * kind.index);
      final plan = deputy.plans.first;
      final g = deputy.open(plan), c = Deputy.command(g, plan);
      c.think();
      g.start();
      while (!g.over && g.tick < 500 * hz) {
        c.think();
        g.step();
      }
      expect(g.over, isTrue);
      expect(g.machine!.runs, greaterThan(0));
      final data = record(g);
      expect(jsonDecode(data)['rules'], 14);
      final copy = replay(s, data);
      expect(
        [copy.wall, copy.stars, copy.machine!.runs],
        [g.wall, g.stars, g.machine!.runs],
      );
    });
  }
}
