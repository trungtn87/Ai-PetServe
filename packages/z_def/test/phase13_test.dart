import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

Scenario lanes(LaneMap map, List<RobotType> types, {int hp = 100000}) =>
    Scenario(
      [
        [
          for (final (i, t) in types.indexed)
            (tick: i * 10, column: i % columns + 1, type: t),
        ],
      ],
      0,
      {},
      lanes: map,
      hpPercent: hp,
    );

Progress reached(int level, List<Chapter> chapters) {
  final p = Progress()..chapter = chapterOf(level);
  for (var n = 1; n < level; n++) {
    p.stars[n] = 1;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 5;
  }
  p.prepare(chapters, loadChapter().last);
  return p;
}

void main() {
  test('10.000 bài đều ra bản đồ hợp lệ, cùng bài cho cùng bản đồ', () {
    final seen = <LaneKind, int>{};
    final distinct = <String>{};
    LaneKind? before;
    for (var n = 26; n < 10026; n++) {
      final map = LaneMap.draw(n);
      final saved = jsonEncode(map.toJson());
      expect(map.valid, isTrue, reason: 'Bài $n');
      final copy = LaneMap.read(jsonDecode(saved) as Map<String, dynamic>);
      expect(jsonEncode(copy.toJson()), saved);
      if (n % 50 == 0) {
        expect(jsonEncode(LaneMap.draw(n).toJson()), saved);
      }
      for (var i = 0; i < map.lanes.length; i++) {
        expect(map.reach(i, map.slots.take(4)), greaterThanOrEqualTo(6));
      }
      if (map.kind == before) fail('Hai bài liền nhau cùng kiểu ở $n');
      // Đổi vòng xáo có thể lặp một lần, chỉ so trong cùng vòng.
      before = (n + 1) % LaneKind.values.length == 0 ? null : map.kind;
      seen.update(map.kind, (v) => v + 1, ifAbsent: () => 1);
      distinct.add(saved);
    }
    expect(seen.keys, containsAll(LaneKind.values));
    expect(distinct.length, greaterThan(7000));
  });

  test('Luật ít tháp chỉ gặp bản đồ tối đa hai cổng', () {
    for (var n = 26; n < 1026; n++) {
      expect(LaneMap.draw(n, gates: 2).gates.length, lessThanOrEqualTo(2));
    }
  });

  for (final kind in LaneKind.values) {
    test('${kind.label} · quái đi đúng đường, không dừng, chạm đúng cổng', () {
      final map = laneOf(kind, 60);
      final game = Game(
        lanes(map, [
          for (var i = 0; i < 28; i++)
            const [
              RobotType.soldier,
              RobotType.runner,
              RobotType.digger,
              RobotType.flying,
              RobotType.worm,
            ][i % 5],
        ]),
        seed: 3,
        level: 60,
      )..start();
      final last = <int, int>{};
      while (!game.over && game.tick < 90 * hz) {
        game.step();
        for (final r in game.robots) {
          if (r.type == RobotType.flying) {
            expect(r.path, isNull);
            continue;
          }
          expect(r.travel, greaterThanOrEqualTo(last[r.id] ?? 0));
          if (r.distance < end && r.ahead == null) {
            expect(r.travel, greaterThan(last[r.id] ?? -1));
          }
          last[r.id] = r.travel;
          if (!r.submerged && r.distance < end) {
            expect(map.rock(r.column, r.row), isFalse, reason: '${r.type}');
          }
          if (r.distance == end) {
            expect(map.gates.map((g) => g.left), contains(r.column));
          }
        }
      }
      expect(game.phase, Phase.lost);
    });
  }

  test('Tháp ưu tiên quái còn ít đường nhất, không phải quái thấp nhất', () {
    final map = laneOf(LaneKind.cross, 60);
    final far = Robot(1, RobotType.soldier, 1)..path = map.lanes[0];
    final near = Robot(2, RobotType.soldier, 1)..path = map.lanes[1];
    far.follow(far.goal - 6 * units);
    near.follow(near.goal - 5 * units);
    expect(near.remaining, lessThan(far.remaining));
    final straight = [
      for (final d in [3, 9])
        Robot(d, RobotType.soldier, 2)..distance = d * units,
    ];
    expect(straight[1].remaining, lessThan(straight[0].remaining));
  });

  test('Ô giữa bàn bắn được cả phía dưới ô', () {
    final map = laneOf(LaneKind.snake, 60);
    final game = Game(lanes(map, [RobotType.soldier]), seed: 1);
    expect(game.positions, map.slots.take(6));
    final inner = game.positions.firstWhere((s) => slotRow(s) < wallRow);
    final t = game.preview(inner, TowerType.gun);
    expect(t.top, lessThan(slotRow(inner)));
    expect(t.bottom, greaterThan(slotRow(inner)));
    final wall = game.preview(game.positions.first, TowerType.gun);
    expect((wall.top, wall.bottom), (6, 13));
  });

  test('Ổ trứng không ai phá thì tự vỡ, trận nào cũng kết thúc', () {
    final game = Game(
      Scenario(
        [
          [(tick: 0, column: 4, type: RobotType.nest)],
        ],
        0,
        {},
      ),
      seed: 5,
      level: 70,
    )..start();
    var young = 0;
    // Dọn ấu thể ngay khi nở, chỉ để ổ đứng một mình như trận kẹt đã gặp.
    while (!game.over && game.tick < 60 * hz) {
      game.step();
      final larvae = game.robots.where((r) => r.type == RobotType.larva);
      young += larvae.length;
      for (final r in larvae) {
        r.hp = 0;
      }
    }
    expect(young, nestBroods * 3);
    expect(game.phase, Phase.won);
  });

  test('Chương đã mở giữ bản đồ cũ, chương mới dùng nhiều đường', () {
    final old = reached(66, loadTemplates());
    final raw = old.encode();
    final p = Progress.decode(raw);
    final chapters = loadTemplates(paths: true);
    p.prepare(chapters, loadChapter().last);
    for (var n = 66; n <= 70; n++) {
      expect(p.generated[n]!.lanes, isNull);
      expect(p.generated[n]!.layout, old.generated[n]!.layout);
      if (n < 70) {
        p.finish(level: n, earnedStars: 2, killsReward: 0, waves: 5);
      }
    }
    p.finish(level: 70, earnedStars: 2, killsReward: 0, waves: 5);
    p.prepare(chapters, loadChapter().last);
    for (var n = 71; n <= 74; n++) {
      expect(p.generated[n]!.lanes, isNotNull);
      expect(p.generated[n]!.layout, MapLayout.straight);
    }
    expect(p.generated[75]!.boss, isTrue);
    expect(p.generated[75]!.lanes, isNull);
    final again = Progress.decode(p.encode());
    expect(
      jsonEncode(again.generated[72]!.lanes!.toJson()),
      jsonEncode(p.generated[72]!.lanes!.toJson()),
    );
  });

  test('Chương 1–5 không có bản đồ nhiều đường', () {
    final p = reached(21, loadTemplates(paths: true));
    for (var n = 21; n <= 25; n++) {
      expect(p.generated[n]!.lanes, isNull);
    }
  });

  test('Thua 5 lượt được bỏ một luật, tối đa 2 sao, thắng thì về đủ luật', () {
    final p = reached(256, loadTemplates(paths: true));
    final full = p.battle(256)!;
    expect(full.hardships, isNotEmpty);
    void lose(int times) {
      for (var i = 0; i < times; i++) {
        p.finish(level: 256, earnedStars: 0, killsReward: 0, waves: 1);
      }
    }

    lose(4);
    expect(p.easeRule(256, full.hardships.keys.first), isFalse);
    expect(p.redraw(256), isFalse);
    lose(1);
    expect(p.easeRule(256, 'khong.co'), isFalse);
    expect(p.easeRule(256, full.hardships.keys.last), isTrue);
    expect(p.easeRule(256, full.hardships.keys.first), isFalse);
    final eased = p.battle(256)!;
    expect(eased.hardships.length, full.hardships.length - 1);
    final again = Progress.decode(p.encode());
    expect(again.battle(256)!.hardships, eased.hardships);
    expect(again.relief[256]!.losses, 5);

    final game = Game(
      Scenario(
        [
          [(tick: 0, column: 4, type: RobotType.soldier)],
        ],
        0,
        {},
        rules: const [Rule.fast],
      ).ease(['rule.fast']),
      seed: 1,
    );
    expect(game.scenario.rules, isEmpty);
    for (final s in game.positions) {
      game.build(s, TowerType.gun);
    }
    game.start();
    while (!game.over) {
      game.step();
    }
    expect(game.wall, game.maxWall);
    expect(game.stars, 2);

    p.finish(level: 256, earnedStars: 2, killsReward: 0, waves: 5);
    expect(p.relief, isEmpty);
    expect(p.battle(256)!.hardships, full.hardships);
    lose(5);
    expect(p.relief, isEmpty, reason: 'Bài đã thắng không cần lối thoát');
  });

  test('Đổi bản đồ ra kiểu khác và giữ nguyên luật', () {
    final p = reached(71, loadTemplates(paths: true));
    final before = p.battle(71)!;
    for (var i = 0; i < 5; i++) {
      p.finish(level: 71, earnedStars: 0, killsReward: 0, waves: 1);
    }
    expect(p.redraw(71), isTrue);
    final after = Progress.decode(p.encode()).battle(71)!;
    expect(after.lanes!.kind, isNot(before.lanes!.kind));
    expect(after.hardships, before.hardships);
    expect(after.eased, isEmpty);
    expect(p.redraw(71), isFalse);
  });

  test('Phát lại đúng trận trên bản đồ nhiều đường', () {
    final p = reached(256, loadTemplates(paths: true));
    // Bài đầu của chương mà đội mẫu mang được.
    final n = Iterable.generate(5, (i) => 256 + i).firstWhere(
      (n) =>
          p.battle(n)!.lanes != null &&
          (p.battle(n)!.limit?.allows(Loadout.trial.towers) ?? true),
    );
    final s = p.battle(n)!.ease([p.battle(n)!.hardships.keys.first]);
    final game = Game(s, seed: 9, level: n, progress: p);
    for (final slot in game.positions) {
      game.build(slot, TowerType.gun);
    }
    game.start();
    for (var i = 0; i < 40 * hz && !game.over; i++) {
      if (game.phase == Phase.choice) game.choose(game.choices.first);
      game.step();
    }
    final copy = replay(p.generated[n]!, record(game));
    expect(copy.scenario.eased, s.eased);
    expect(
      [copy.tick, copy.gateWalls, copy.energy, copy.matchStats.toJson()],
      [game.tick, game.gateWalls, game.energy, game.matchStats.toJson()],
    );
  });

  test('Dữ liệu bản đồ hỏng bị từ chối', () {
    final good = LaneMap.draw(60).toJson();
    for (final bad in [
      {
        ...good,
        'slots': [1, 2, 3],
      },
      {
        ...good,
        'lanes': [
          [1, 'ddd'],
        ],
      },
      {
        ...good,
        'lanes': [
          [1, 'l${'d' * 12}'],
        ],
      },
    ]) {
      expect(() => LaneMap.read(bad), throwsFormatException);
    }
  });
}
