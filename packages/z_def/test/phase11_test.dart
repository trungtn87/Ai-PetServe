import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';
import 'phase9_test.dart' show garden;

const two = MapLayout.twoGates,
    funnel = MapLayout.funnel,
    three = MapLayout.threeGates,
    moat = MapLayout.moat,
    bend = MapLayout.bend;

Game field(
  MapLayout layout, {
  List<Spawn> spawns = const [],
  int seed = 1,
  List<TowerType> towers = const [TowerType.gun],
  List<Skill> skills = const [Skill.repair],
}) => Game(
  Scenario(
    [
      [...spawns, (tick: 90 * hz, column: 2, type: RobotType.soldier)],
    ],
    10,
    {},
    layout: layout,
  ),
  seed: seed,
  loadout: Loadout(towers: towers, skills: skills),
)..start();

/// Chạy tới khi quái vào hàng hoặc quá số nhịp.
void until(Game g, bool Function() done, [int limit = 60 * hz]) {
  for (var i = 0; i < limit && !done(); i++) {
    g.step();
  }
}

void main() {
  test('Năm bản đồ · khối thép, cổng, phần máu và ô tháp cạnh hào', () {
    int rocks(MapLayout m) => [
      for (int row = 1; row <= wallRow; row++)
        for (int c = 1; c <= columns; c++)
          if (m.rock(c, row)) 1,
    ].length;
    expect(
      {for (final m in MapLayout.values) m: rocks(m)},
      {MapLayout.straight: 0, two: 6, funnel: 20, three: 10, moat: 0, bend: 3},
    );
    for (final m in MapLayout.values) {
      expect(m.gates.fold(0, (n, g) => n + g.share), 100, reason: m.label);
      for (final g in m.gates) {
        for (int c = g.left; c <= g.right; c++) {
          expect(m.rock(c, wallRow - 1), isFalse, reason: '${m.label} $c');
          expect(m.gateAt(c), m.gates.indexOf(g));
        }
      }
    }
    expect(two.rock(4, 7), isFalse);
    expect(two.rock(4, 8), isTrue);
    expect(funnel.rock(2, 9) && !funnel.rock(2, 10), isTrue);
    expect(three.gates.map((g) => g.share), [40, 20, 40]);
    expect(bend.gates.map((g) => g.share), [21, 79]);
    expect(moat.extraSlots, [slotAt(2, 8), slotAt(6, 8)]);
    expect(moat.extraSlots.map(slotRow), [8, 8]);
    expect(two.nearestGates(4), [0, 1]);
    expect(three.nearestGates(3), [0, 1]);
    expect(three.gateName(1), 'Cổng giữa');
    expect(MapLayout.straight.gateName(0), 'Tường thép');
  });

  test('Máu cổng theo phần, cổng cuối nhận phần lẻ, tổng bằng máu tường', () {
    for (final m in MapLayout.values) {
      final g = field(m);
      expect(g.gateMax.fold(0, (a, b) => a + b), g.maxWall * hz);
      expect(g.gateMaxWalls.length, m.gates.length);
      expect(g.wall, g.maxWall);
    }
    expect(field(three).gateMaxWalls, [400, 200, 400]);
    expect(field(bend).gateMaxWalls, [210, 790]);
  });

  test(
    'Quái đi đất rẽ quanh khối thép theo seed, trượt dần trên giao diện',
    () {
      final sides = <int>{};
      for (int seed = 1; seed <= 20; seed++) {
        final g = field(two, seed: seed);
        final r = put(g, RobotType.soldier, 4, y: 6.5);
        until(g, () => r.row >= 8);
        expect(r.column, isIn([3, 5]));
        expect(r.shiftFrom, 4);
        expect(r.shiftTick, g.tick - 1);
        sides.add(r.column);
        final again = field(two, seed: seed);
        final copy = put(again, RobotType.soldier, 4, y: 6.5);
        until(again, () => copy.row >= 8);
        expect(copy.column, r.column);
      }
      expect(sides, {3, 5});
      final f = field(funnel);
      final outer = [
        for (final c in [1, 2, 6, 7]) put(f, RobotType.soldier, c, y: 3),
      ];
      until(f, () => outer.every((r) => r.row >= 10));
      expect(outer.map((r) => r.column), [3, 3, 5, 5]);
    },
  );

  test('Đường rẽ đẩy quái bên trái sang cổng phải', () {
    final g = field(bend);
    final robots = [
      for (final c in [1, 2, 3, 4]) put(g, RobotType.soldier, c, y: 2),
    ];
    until(g, () => robots.every((r) => r.row >= 11));
    expect(robots.map((r) => r.column), [4, 4, 4, 4]);
    until(g, () => robots.every((r) => r.touched));
    g.steps(hz);
    expect(g.gateWalls[0], 210);
    expect(g.gateWalls[1], lessThan(790));
  });

  test('Quái bay, Nữ chúa không bị chặn; Quái đào đất nổi ở cổng gần nhất', () {
    final g = field(two);
    final air = put(g, RobotType.flying, 4, y: 6);
    final digger = put(g, RobotType.digger, 4, y: 8);
    until(g, () => air.row >= 12 && digger.row >= 12);
    expect(air.column, 4);
    expect(digger.submerged, isFalse);
    expect(digger.column, isIn([3, 5]));
    final queen = Game(
      Scenario(
        [
          [(tick: 0, column: 2, type: RobotType.soldier)],
        ],
        10,
        {},
        boss: true,
        layout: two,
      ),
      seed: 1,
      loadout: Loadout(towers: [TowerType.gun], skills: []),
    )..start();
    final core = queen.mother!.core;
    final column = core.column;
    core.distance = 9 * units;
    queen.steps(hz);
    expect(core.column, column);
  });

  test('Đốt Giun khổng lồ đi theo đường của đốt đầu', () {
    for (int seed = 1; seed <= 8; seed++) {
      final g = field(
        two,
        seed: seed,
        spawns: [(tick: 0, column: 4, type: RobotType.worm)],
      );
      g.steps(4);
      final worm = g.robots.where((r) => r.type == RobotType.worm).toList();
      expect(worm, hasLength(5));
      until(g, () => worm.last.row >= 9, 200 * hz);
      expect(worm.map((r) => r.column).toSet(), hasLength(1));
      expect(worm.first.column, isNot(4));
    }
  });

  test('Ổ trứng không rơi vào đá hay hào', () {
    for (final m in [two, three, moat, bend, funnel]) {
      for (int seed = 1; seed <= 25; seed++) {
        final g = field(
          m,
          seed: seed,
          spawns: [
            for (final c in [1, 3, 4, 5])
              (tick: 0, column: c, type: RobotType.nest),
          ],
        );
        g.steps(3);
        for (final n in g.robots.where((r) => r.type == RobotType.nest)) {
          expect(m.rock(n.column, n.row), isFalse, reason: '${m.label} $seed');
          expect(m.moatRow(n.row), isFalse, reason: '${m.label} $seed');
        }
      }
    }
  });

  test('Hào làm quái đi đất chậm 40% ở hàng 7–8, ô giữa bàn bắn quanh hào', () {
    int ticks(MapLayout m, RobotType type) {
      final g = field(m);
      final r = put(g, type, 3, y: 5.5);
      var n = 0;
      while (r.row < 10) {
        g.step();
        n++;
      }
      return n;
    }

    final plain = ticks(MapLayout.straight, RobotType.soldier);
    final slowed = ticks(moat, RobotType.soldier);
    expect(slowed, greaterThan(plain * 13 ~/ 10));
    expect(
      ticks(moat, RobotType.flying),
      ticks(MapLayout.straight, RobotType.flying),
    );
    final g = field(moat, towers: [TowerType.gun, TowerType.ice]);
    final mid = slotAt(2, 8);
    expect(g.positions, containsAll(moat.extraSlots));
    expect(g.build(mid, TowerType.ice), isTrue);
    final t = g.at(mid)!;
    expect([t.top, t.bottom], [4, 8]);
    expect(field(MapLayout.straight).positions, isNot(contains(mid)));
    final wallIce = field(moat, towers: [TowerType.ice]);
    expect(wallIce.build(2, TowerType.ice), isTrue);
    expect([wallIce.at(2)!.top, wallIce.at(2)!.bottom], [9, 13]);
  });

  test(
    'Một cổng về 0 là thua; sao và rào theo cổng yếu nhất; sửa đúng cổng',
    () {
      final g = field(two);
      for (int i = 0; i < 2; i++) {
        put(g, RobotType.breaker, 1, y: 12.99);
      }
      g.steps(5);
      expect(g.gateWalls, [300, 500]);
      expect(g.wall, 600);
      expect(g.weakestGate, 0);
      expect(g.cast(Skill.repair), isTrue);
      expect(g.gateWalls, [375, 500]);
      for (int i = 0; i < 4; i++) {
        put(g, RobotType.breaker, 2, y: 12.99);
      }
      g.steps(5);
      expect(g.phase, Phase.lost);
      expect(g.gateWalls, [0, 500]);
      expect(g.stars, 0);
      final odd = field(two, seed: 3);
      final r = put(odd, RobotType.flying, 4, y: 12.99);
      odd.steps(hz);
      expect(r.gate, isIn([0, 1]));
      expect(odd.gateWalls[r.gate!], lessThan(500));
      expect(odd.gateWalls[1 - r.gate!], 500);
    },
  );

  test(
    'Rút bản đồ theo chương: 1–5 thẳng, đủ năm bản đồ, không trái luật bài',
    () {
      final templates = loadTemplates(),
          flat = loadTemplates(maps: false),
          economy = loadChapter().last;
      final seen = <int, MapLayout>{};
      for (int n = 6; n <= 300; n++) {
        final c = chapterOf(n), i = (c - 2) % 10;
        final s = templates[i].generate(n, economy, mainTower: 'gun');
        final base = flat[i].generate(n, economy, mainTower: 'gun');
        expect(base.layout, MapLayout.straight);
        expect(s.layout, seen.putIfAbsent(c, () => s.layout), reason: 'Bài $n');
        if (c < 6) expect(s.layout, MapLayout.straight);
        if (s.challenge?.id == ChallengeId.threeTowers) {
          expect(s.layout, isNot(three));
        }
        expect(
          s.layout.covered(s.fourSlots ? const [2, 3, 5, 6] : slots),
          isTrue,
        );
        expect(freezeScenario(base).containsKey('map'), isFalse);
        expect(thawScenario(freezeScenario(s)).layout, s.layout);
        // Bản đồ không đổi lịch quái, luật hay thời tiết của bài.
        expect(
          jsonEncode(freezeScenario(base)),
          jsonEncode({...freezeScenario(s)}..remove('map')),
        );
      }
      expect(seen.values.toSet(), MapLayout.values.toSet());
      expect(Chapter.drawLayout(5, const []), MapLayout.straight);
      for (int c = 6; c < 80; c++) {
        expect(
          Chapter.drawLayout(c, [
            (four: false, challenge: const Challenge(ChallengeId.threeTowers)),
          ]),
          isNot(three),
        );
      }
      expect(
        loadTemplates(classic: true)[4].generate(56, economy).layout,
        MapLayout.straight,
      );
    },
  );

  test('Thưởng bản đồ +10%, nhân sau thời tiết; mở lại giữ bản đồ', () {
    int reward(MapLayout layout, Weather weather) {
      final p = garden(12);
      p.generated[56] = Scenario(
        singleSoldierWaves().waves,
        10,
        {},
        weather: weather,
        layout: layout,
        variants: [Variant.health],
      );
      final copy = Progress.decode(p.encode());
      expect(copy.prepare(loadTemplates(), loadChapter().last), isTrue);
      expect(copy.generated[56]!.layout, layout);
      final payout = copy.finish(
        level: 56,
        earnedStars: 2,
        killsReward: 520,
        waves: 4,
      );
      expect(copy.seenMaps.contains(layout), layout != MapLayout.straight);
      expect(Progress.decode(copy.encode()).seenMaps, copy.seenMaps);
      return payout.parts;
    }

    final plain = reward(MapLayout.straight, Weather.clear);
    for (final m in MapLayout.values.skip(1)) {
      expect(reward(m, Weather.clear), plain * 110 ~/ 100);
      expect(reward(m, Weather.rain), plain * 110 ~/ 100 * 110 ~/ 100);
    }
  });

  test('Bản lưu 2.4.0 và bài đã tạo không có mã bản đồ coi là thẳng', () {
    final p = garden(14);
    p.generated[66] = loadTemplates(
      maps: false,
    )[2].generate(66, loadChapter().last);
    final raw = jsonDecode(p.encode()) as Map<String, dynamic>;
    raw['schema'] = 4;
    final old = Progress.decode(jsonEncode(raw));
    expect(old.generated[66]!.layout, MapLayout.straight);
    expect(old.seenMaps, isEmpty);
    expect(jsonDecode(old.encode())['schema'], 10);
    old.prepare(loadTemplates(), loadChapter().last);
    expect(old.generated[66]!.layout, MapLayout.straight);
  });

  test('Phát lại giữ bản đồ; phát lại cũ không có mã bản đồ chạy thẳng', () {
    for (final m in MapLayout.values) {
      final scenario = Scenario(
        [
          for (int w = 0; w < 4; w++)
            [
              for (int c = 1; c <= columns; c++)
                (tick: c * 10, column: c, type: RobotType.soldier),
              (tick: 5, column: 4, type: RobotType.runner),
              (tick: 20, column: 3, type: RobotType.flying),
            ],
        ],
        10,
        {},
        layout: m,
      );
      final g = Game(
        scenario,
        seed: 7,
        level: 60,
        progress: garden(12),
        loadout: Loadout(towers: [TowerType.gun, TowerType.ice], skills: []),
      );
      expect(g.build(2, TowerType.gun), isTrue);
      expect(g.build(6, TowerType.ice), isTrue);
      g.start();
      g.steps(40 * hz);
      final saved = record(g);
      final again = replay(scenario, saved);
      expect(again.scenario.layout, m);
      expect(again.gateWalls, g.gateWalls);
      expect(again.matchStats.toJson(), g.matchStats.toJson());
      if (m != MapLayout.straight) {
        final old = jsonDecode(saved) as Map<String, dynamic>..remove('map');
        expect(
          replay(scenario, jsonEncode(old)).scenario.layout,
          MapLayout.straight,
        );
      }
    }
  });
}
