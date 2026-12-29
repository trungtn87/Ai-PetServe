import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/pilot.dart' show PilotRun;
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

Scenario scenario(
  int n, {
  LaneKind kind = LaneKind.curves,
  bool empty = false,
}) => Scenario(
  List.generate(
    4,
    (_) => <Spawn>[
      if (!empty) (tick: 90000, column: 1, type: RobotType.soldier),
    ],
  ),
  10,
  {},
  lanes: laneOf(kind, n),
).campaign(n);

Game start(
  int n, {
  int wave = 2,
  LaneKind kind = LaneKind.curves,
  bool empty = false,
}) =>
    Game(
        scenario(n, kind: kind, empty: empty),
        level: n,
        seed: 1,
        missions: true,
        freeFusion: true,
      )
      ..wave = wave - 1
      ..start();

void main() {
  test('Bảng luân phiên, chỉ bài thường nhiều đường từ chương 6', () {
    for (int n = 1; n <= 600; n++) {
      if (n <= 25 || ![2, 4].contains(stageOf(n))) expect(missionAt(n), isNull);
    }
    expect(
      [
        for (final n in [27, 29, 32, 34, 37, 39, 42, 44]) missionAt(n),
      ],
      [
        MissionKind.hive,
        MissionKind.truck,
        MissionKind.thief,
        MissionKind.drill,
        MissionKind.truck,
        MissionKind.hive,
        MissionKind.drill,
        MissionKind.thief,
      ],
    );
    for (int c = 6; c <= 120; c++) {
      expect({
        for (final i in [2, 4, 7, 9]) missionAt((c - 1) * 5 + i),
      }, MissionKind.values.toSet());
    }
    expect(Game(scenario(27), level: 27, seed: 1).mission, isNull);
    expect(
      Game(loadScenario(), level: 27, seed: 1, missions: true).mission,
      isNull,
    );
    expect(
      Game(
        Scenario(const [], 1, const {}, boss: true, lanes: LaneMap.draw(27)),
        level: 27,
        seed: 1,
        missions: true,
      ).mission,
      isNull,
    );
    expect(AreaRun(Area(1, Progress())).board.missions, isFalse);
    // Tầng máy dùng vòng luật riêng, không đi qua Game của chiến dịch.
    expect(PilotRun(floor: 27, level: 1, seed: 1), isNot(isA<Game>()));
  });

  for (final kind in [
    LaneKind.snake,
    LaneKind.curves,
    LaneKind.three,
    LaneKind.four,
  ]) {
    test('Xe từng chặng, bỏ nghỉ và Đánh tiếp · ${kind.name}', () {
      final g = start(29, kind: kind, empty: true, wave: 1), m = g.mission!;
      expect(m.maxHealth, g.maxWall * hz ~/ 2);
      g.step();
      final goal = m.path.length * units;
      for (int i = 1; i <= 5; i++) {
        final before = m.travel;
        expect(g.start(), isTrue);
        expect(m.travel, before);
        g.steps(9 * hz);
        expect(m.travel, goal * (2 * i - 1) ~/ 10);
        g.steps(9 * hz);
        expect(m.travel, goal * i ~/ 5);
        expect(m.arrived, i == 5);
        expect(g.phase, i == 5 ? Phase.won : Phase.rest);
      }
      expect(g.extend(), isTrue);
      expect(g.mission, isNull);
      expect(g.waveHealth, (g.scenario.robotHp * g.extraHealth).round());
    });
  }

  test('Cắn 3 giây, chỉ bốn con, con thứ năm bỏ qua luôn', () {
    final g = start(34), m = g.mission!;
    expect(m.y, 7.5);
    expect(m.x, m.path.lastWhere((c) => c.row == 8).column);
    expect(m.health, g.maxWall * hz ~/ 4);
    Robot add(int id, RobotType type) =>
        Robot(id, type, m.x.toInt(), leader: id == 0)
          ..distance = (m.y * units).round();
    final pack = [for (int i = 0; i < 5; i++) add(i, RobotType.soldier)];
    final flying = add(6, RobotType.flying), digger = add(7, RobotType.digger);
    g.robots.addAll([flying, digger, ...pack]);
    g.steps(hz * 3);
    expect(pack.first.y, 7.5);
    expect(pack.last.y, greaterThan(7.5));
    expect([digger.biteTicks, flying.biteTicks], [0, 0]);
    expect(m.maxHealth - m.health, 6 * RobotType.soldier.dps * hz * 3);
    final hp = m.health;
    g.step();
    expect(pack.first.y, greaterThan(7.5));
    final frozen = add(8, RobotType.soldier)..frozen = hz;
    g.robots.add(frozen);
    g.steps(hz);
    expect(m.health, hp);
    g.step();
    expect(m.health, hp - RobotType.soldier.dps);
    m.health = 1;
    g.step();
    expect(g.phase, Phase.lost);
    expect(g.wall, g.maxWall);
    expect(g.stars, 0);
    expect(g.starReasons.first, m.failure);
    expect(g.lossHint, m.kind.hint);
  });

  test('Ba ổ, mỗi ổ nở tám con rồi giữ đúng máu còn lại', () {
    for (final wave in [2, 4, 6]) {
      final g = start(27, wave: wave), m = g.mission!, r = m.target!;
      expect(r.path, g.scenario.lanes!.lanes[(27 + wave ~/ 2) % 2]);
      expect(r.row, inInclusiveRange(6, 9));
      expect(r.hp, RobotType.heavy.hp * g.waveHealth * 5.5 / 100);
      final initial = r.travel;
      r.hp = 123;
      g.steps(40 * hz - 1);
      expect(g.robots.length, 8);
      expect(r.travel, initial);
      expect(m.hatched, 0);
      g.step();
      expect(g.robots.where((r) => r.type == RobotType.swarm), hasLength(8));
      expect(g.robots.every((r) => r.summoned), isTrue);
      expect([r.hp, r.role, m.hatched], [123, null, 1]);
      g.step();
      expect(r.travel, greaterThan(initial));
    }
    final g = start(27, wave: 1, empty: true);
    for (int i = 1; i <= 6; i++) {
      if (i > 1) g.start();
      if (i.isEven) {
        expect(g.mission!.target, isNotNull);
        g.steps(40 * hz - 1);
        for (final r in g.robots) {
          g.hurt(r, 99999999);
        }
      } else {
        expect(g.mission!.target, isNull);
      }
      g.step();
    }
    expect(g.phase, Phase.won);
    expect(g.mission!.destroyed, 3);
    expect(g.mission!.good, isTrue);
    expect(g.mission!.hatched, 0);
  });

  test('Máu kẻ trộm gấp 4 lần trước Chương 61, từ Chương 61 gấp 2 lần', () {
    for (final (level, factor) in [(292, 4), (304, 2)]) {
      final g = start(level)..steps(8 * hz);
      expect(g.mission!.kind, MissionKind.thief);
      expect(
        g.mission!.target!.hp,
        (RobotType.heavy.hp * g.waveHealth / 100 * factor).round(),
      );
    }
  });

  test(
    'Kẻ trộm quay đầu, bị hạ trả lõi. Thoát ba lần thua khi tường nguyên',
    () {
      final g = start(32, empty: true), m = g.mission!;
      for (var i = 0; i < 4; i++) {
        if (i > 0) g.start();
        g.steps(8 * hz - 1);
        expect(g.robots, isEmpty);
        g.step();
        final thief = g.robots.single;
        expect(thief.summoned, isTrue);
        expect(thief.hp, RobotType.heavy.hp * g.waveHealth * 4 ~/ 100);
        expect(thief.role, MissionRole.thief);
        thief.frozen = hz;
        g.steps(hz);
        expect(thief.travel, 0);
        g.step();
        expect(thief.travel, 60);
        thief.follow(thief.goal - units ~/ 4 - 1);
        g.step();
        expect(thief.remaining, units ~/ 4);
        expect(thief.role, MissionRole.carrier);
        g.step();
        expect(thief.remaining, units ~/ 4 + 40);
        if (i == 0) {
          g.hurt(thief, 99999999);
        } else {
          thief.follow(1);
        }
        g.step();
        expect(m.lost, i);
        expect(g.wall, g.maxWall);
        expect(g.phase, i == 3 ? Phase.lost : Phase.rest);
      }
      expect(g.starReasons.first, 'Đã mất cả 3 lõi');
      expect(g.stars, 0);
    },
  );

  test('Lối thoát miễn phí, giới hạn sao và thưởng với bản lưu cũ', () {
    const n = 29;
    var p = Progress()..chapter = 6;
    for (int i = 1; i < n; i++) {
      p.stars[i] = 3;
    }
    p.generated[n] = scenario(n).original;
    Payout settle(int stars, {bool good = false}) {
      final game = start(n);
      if (!good) game.mission!.health = 0;
      return p.finish(
        level: n,
        earnedStars: stars,
        killsReward: 100,
        waves: 6,
        stats: game.matchStats,
      );
    }

    for (int i = 0; i < 5; i++) {
      expect(p.easeMission(n), isFalse);
      settle(0);
    }
    expect(p.easeMission(n), isTrue);
    p = Progress.decode(p.encode());
    expect(p.relief[n]!.left, 1);
    final s = p.battle(n)!;
    expect(s.eased, contains('mission'));
    final g = Game(s, seed: 1, level: n, missions: true, freeFusion: true)
      ..phase = Phase.won;
    expect(g.mission, isNull);
    expect(g.waveHealth, s.robotHp);
    expect(g.stars, 2);
    settle(2);
    p = Progress.decode(p.encode());
    expect(p.missionRewards, isEmpty);
    expect(p.battle(n)!.missionFor(n), MissionKind.truck);
    final first = settle(2, good: true);
    p = Progress.decode(p.encode());
    final again = settle(2, good: true);
    expect(first.missionBonus, again.parts ~/ 10);
    expect(again.missionBonus, 0);
    expect(first.parts, again.parts + first.missionBonus);
    expect(p.stars[n], 2);
  });

  test('Bài đã thắng giữ sao, dùng chung lối thoát và thưởng với máy', () {
    const n = 29;
    var p = Progress()..chapter = 6;
    for (int i = 1; i <= n; i++) {
      p.stars[i] = 3;
    }
    p.generated[n] = scenario(n).original;
    DeputyPay deputy(bool won) => p.finishDeputy(
      level: n,
      killsReward: 100,
      waves: 6,
      won: won,
      missionGood: won,
      now: DateTime.utc(2026, 12, 28),
    );
    for (int i = 0; i < 5; i++) {
      expect(deputy(false).missionBonus, 0);
    }
    p = Progress.decode(p.encode());
    expect(p.easeMission(n), isTrue);
    p = Progress.decode(p.encode());
    expect(p.battle(n)!.missionFor(n), isNull);
    expect(p.relief[n]!.left, 1);
    p.finish(level: n, earnedStars: 2, killsReward: 100, waves: 6);
    expect(p.stars[n], 3);
    expect(deputy(true).missionBonus, greaterThan(0));
    p = Progress.decode(p.encode());
    final again = p.finish(
      level: n,
      earnedStars: 3,
      killsReward: 100,
      waves: 6,
      stats: start(n).matchStats,
    );
    expect(again.missionBonus, 0);
    expect(p.stars[n], 3);
  });

  test('Máy đánh giúp nhắm ổ rồi trở về ưu tiên cũ', () {
    final s = scenario(27);
    final deputy = Deputy(Progress(), s, 27);
    final g = deputy.open(deputy.plans.first)
      ..wave = 1
      ..start();
    final m = g.mission!, target = m.target!;
    final gun = Tower(target.column, TowerType.beam)
      ..priority = Priority.danger;
    g.towers.add(gun);
    final orders = MissionOrders()..think(g);
    expect(gun.focus, target.id);
    g.hurt(target, 999999);
    g.step();
    orders.think(g);
    expect(gun.focus, isNull);
    expect(gun.priority, Priority.danger);
  });

  test('Máu chỉ giảm trong đợt thường, không giảm đầu đàn', () {
    const n = 29;
    final s = Scenario(
      List.filled(4, [(tick: 0, column: 2, type: RobotType.heavy)]),
      10,
      {},
      leader: 5,
      lanes: LaneMap.draw(n),
    ).campaign(n);
    final g = Game(s, seed: 1, level: n, missions: true, freeFusion: true)
      ..wave = s.waves.length - 1
      ..start()
      ..step();
    expect(g.leader!.maxHp, s.leaderHealth);
    expect(g.waveHealth, (s.robotHp * s.finalPower * .9).round());
    expect(g.robots.first.hp, RobotType.heavy.hp * g.waveHealth ~/ 100);
  });

  for (final n in [27, 29, 32, 34]) {
    test('Ghi và phát lại tới ngã ngũ · $n', () {
      final s = Scenario(
        [
          const [],
          if (n == 34)
            [(tick: 0, column: 1, type: RobotType.heavy)]
          else
            const [],
          const [],
          const [],
        ],
        1,
        {},
        lanes: LaneMap.draw(n),
      ).campaign(n);
      final g = Game(s, seed: 9, level: n, missions: true, freeFusion: true)
        ..start();
      while (!g.over && g.tick < 1800 * hz) {
        if (g.phase == Phase.rest) g.start();
        g.step();
      }
      expect(g.over, true);
      expect(g.wave, greaterThanOrEqualTo(2));
      final raw = record(g);
      expect(jsonDecode(raw)['rules'], 17);
      final copy = replay(s, raw);
      List<Object> state(Game g) {
        final m = g.mission!;
        return [
          g.phase,
          g.stars,
          g.wall,
          m.health,
          m.travel,
          m.lost,
          m.destroyed,
          m.hatched,
        ];
      }

      expect(state(copy), state(g));
    });
  }

  test('Luật 9–16 không nhận cờ việc', () {
    final s = scenario(27);
    final original = Game(s, seed: 1, level: 27, freeFusion: true)
      ..start()
      ..steps(hz);
    for (int rules = 9; rules <= 16; rules++) {
      final data = jsonDecode(record(original)) as Map;
      data['rules'] = rules;
      data['missions'] = true;
      final g = replay(s, jsonEncode(data));
      expect(g.mission, isNull);
      expect(
        [g.wall, g.stars, g.tick],
        [original.wall, original.stars, original.tick],
      );
    }
  });
}
