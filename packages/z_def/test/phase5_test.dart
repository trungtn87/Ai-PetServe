import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

void main() {
  test('Nâng bản 4036 khi đang xem Chương 1, kể cả bài đã tạo ở chương xa', () {
    final templates = loadTemplates(maps: false), levels = loadChapter();
    final originalBoss = thawScenario(freezeScenario(levels.last));
    expect(originalBoss.boss, isTrue);
    expect(originalBoss.production, isNull);
    final p = Progress()..parts = 444;
    for (int n = 1; n <= 60; n++) {
      p.stars[n] = 2;
    }
    for (final n in [6, 10, 55, 56, 60]) {
      p.generated[n] = templates[(chapterOf(n) - 2) % 10].generate(
        n,
        levels.last,
      );
    }
    final data = jsonDecode(p.encode());
    for (final key in data['generated'].keys) {
      data['generated'][key].remove('production');
      data['generated'][key]['hp'] = 160 + 8 * (int.parse(key) - 6);
    }
    final old = Progress.decode(jsonEncode(data));
    expect(old.prepare(templates, levels.last), isTrue);
    expect(old.encode(), p.encode());
    expect(old.prepare(templates, levels.last), isFalse);
    expect(old.generated[10]!.production, RobotType.swarm);
    expect(old.generated[55]!.hpPercent, 552);
    expect(old.generated[56]!.hpPercent, 555);
    expect(campaignHp(100), 687);
    expect(levels.map((s) => s.boss), [false, false, false, false, true]);
  });

  test(
    'Hạ đúng robot mang biến đổi, cộng dồn cả thua và chơi lại, mua đủ ba cấp',
    () {
      final p = Progress()..parts = 700;
      final s = Scenario(
        [List.filled(6, (tick: 0, column: 2, type: RobotType.soldier))],
        10,
        {},
      );
      final g = Game(s, seed: 1, mutations: [Mutation.armor])
        ..build(2, TowerType.gun)
        ..start();
      g.steps(40 * hz);
      expect(g.killed, 6);
      expect(g.matchStats.samples, {Mutation.armor: 2});
      final u = catalog.singleWhere(
        (u) => u.category == Category.tech && u.id == 'armor',
      );
      p.samples[Mutation.armor] = 97;
      for (final stars in [0, 2]) {
        p.finish(
          level: 1,
          earnedStars: stars,
          killsReward: 0,
          waves: 1,
          stats: g.matchStats,
        );
        if (stars == 0) expect(u.buy(p), isFalse);
      }
      final saved = Progress.decode(p.encode());
      expect(saved.samples[Mutation.armor], 101);
      final before = saved.parts;
      for (final price in research) {
        expect(u.cost(saved), price);
        expect(u.buy(saved), isTrue);
      }
      expect(saved.parts, before - 700);
      expect(u.buy(saved), isFalse);
      expect(Progress.decode(saved.encode()).tech, {Mutation.armor: 3});
      final invalid = jsonDecode(saved.encode())..remove('samples');
      expect(() => Progress.decode(jsonEncode(invalid)), throwsFormatException);
    },
  );

  test('Bệ trượt cấp 3 · bốn lượt miễn phí và dời trong đợt hết 10 điện', () {
    final p = Progress()
      ..samples[Mutation.flank] = 100
      ..tech[Mutation.flank] = 3;
    final g = Game(singleSoldierWaves(), seed: 1, progress: p)
      ..build(2, TowerType.gun)
      ..start();
    while (g.fighting) {
      g.step();
    }
    final before = g.energy;
    for (var i = 0; i < 4; i++) {
      expect(g.move(2 + i % 2, 3 - i % 2), isTrue);
    }
    expect(g.move(2, 3), isFalse);
    expect(g.energy, before);
    g.start();
    expect(g.move(2, 3), isTrue);
    expect(g.energy, before - 10);
  });

  test('Mỗi bài trùm dùng loại đầu của kịch bản, giữ luật', () {
    final levels = loadChapter();
    for (final (i, t) in loadTemplates(maps: false).indexed) {
      final s = t.generate(10 + 5 * i, levels.last);
      // Chỉ Nữ chúa gọi quái theo kịch bản, ba trùm kia có bầy riêng.
      expect(s.bossKind, BossKind.of(2 + i));
      final calls = s.bossKind == BossKind.queen ? t.main.first : null;
      expect(s.production, calls);
      final restored = thawScenario(freezeScenario(s));
      expect(restored.production, calls);
      expect(restored.bossKind, s.bossKind);
      expect(restored.bossHp, s.bossHp);
      expect(restored.rules, s.rules);
      expect(restored.boss, isTrue);
    }
  });

  for (final production in [null, RobotType.flying]) {
    test('Nhà máy · ba giai đoạn, phá xưởng và chuyển khiên · $production', () {
      final s = Scenario(
        [
          [(tick: 90 * hz, column: 1, type: RobotType.runner)],
        ],
        10,
        {},
        boss: true,
        production: production,
      );
      final g = Game(s, seed: 17)..start();
      final m = g.mother!;
      expect(m.core.column, 4);
      expect(m.core.hp, 3000);
      g.steps(8 * hz - 1);
      expect(m.produced, 0);
      g.step();
      expect(m.core.y, 2);
      expect(
        g.robots.where((r) => r.summoned).map((r) => r.type),
        List.filled(2, production ?? RobotType.soldier),
      );
      m.pods.first.hp = 0;
      g.steps(8 * hz);
      expect(m.produced, 3);
      m.core.hp = 2101;
      expect(g.strike(m.core.row), isTrue);
      expect(m.phase, BossPhase.shield);
      expect(m.core.shield, greaterThan(0));
      expect(
        g.robots
            .where((r) => r.type == RobotType.flying && r.born == g.tick)
            .map((r) => r.column),
        [1, 7],
      );
      final at = m.core.distance;
      g.steps(hz);
      expect(m.core.distance, at);
      m.core.shield = 0;
      m.core.hp = 1051;
      g.cooldowns[Skill.strike] = 0;
      g.strike(m.core.row);
      expect(m.phase, BossPhase.exposed);
      expect(g.robots.last.type, production ?? RobotType.runner);
      expect(g.robots.last.column, 5);
      // Không kích trúng cả xưởng và thân nếu cùng hàng. Đo riêng lõi.
      m.pods.last.hp = 0;
      final hp = m.core.hp;
      g.steps(hz);
      expect(m.core.distance - at, units ~/ 2);
      g.cooldowns[Skill.strike] = 0;
      g.strike(m.core.row);
      expect(hp - m.core.hp, 160);
      m.core.hp = 1;
      g.cooldowns[Skill.strike] = 0;
      g.strike(m.core.row);
      expect(g.robots.whereType<BossPart>(), isEmpty);
      expect(g.partsFromKills, 100);
      expect(
        Progress()
            .finish(
              level: 1,
              earnedStars: 0,
              killsReward: g.partsFromKills,
              waves: 0,
            )
            .parts,
        50,
      );
    });
  }

  test('Trần thưởng quân do trùm thả và đếm theo cụm Đàn', () {
    final g = Game(
      const Scenario(
        [
          [(tick: 600, column: 1, type: RobotType.soldier)],
        ],
        10,
        {},
        parts: {RobotType.swarm: 3},
      ),
      seed: 1,
    )..start();
    for (int i = 0; i < 200; i++) {
      g.robots.add(
        Robot(100 + i, RobotType.swarm, 1, summoned: true, group: -1 - i ~/ 10),
      );
    }
    g.strike(1);
    expect(g.summonParts, 40);
    expect(g.partsFromKills, 40);
  });

  test(
    'Không nghỉ vẫn dừng đúng một lần, loại thẻ thừa, dự báo đúng khi dời tháp',
    () {
      const group = [(tick: 0, column: 2, type: RobotType.soldier)];
      const s = Scenario(
        [
          group,
          group,
          [(tick: 0, column: 4, type: RobotType.runner)],
        ],
        0,
        {},
        parts: {RobotType.soldier: 1},
        rules: [Rule.noRest],
      );
      Game start(int seed) =>
          Game(
              s,
              seed: seed,
              loadout: Loadout(towers: [TowerType.gun], skills: []),
            )
            ..build(2, TowerType.gun)
            ..start()
            ..steps(60 * hz);
      final g = List.generate(
        12,
        start,
      ).firstWhere((g) => g.choices.contains(Tactic.scout));
      expect(g.phase, Phase.choice);
      expect(g.choices.toSet(), hasLength(3));
      expect(g.eligible, isNot(contains(Tactic.mend)));
      expect(g.eligible, isNot(contains(Tactic.refresh)));
      expect(g.choices, start(g.seed).choices);
      expect(g.start(), isFalse);
      expect(g.choose(Tactic.mend), isFalse);
      final tick = g.tick;
      g.steps(hz);
      expect(g.tick, tick);
      expect(g.choose(Tactic.scout), isTrue);
      expect(g.phase, Phase.battle);
      expect(g.choose(Tactic.scout), isFalse);
      final spawn = g.forecast.single;
      expect(g.move(2, 6), isTrue);
      g.steps(spawn.tick + 1);
      expect(g.robots.single.column, spawn.column);
      expect(g.robots.single.born, tick + spawn.tick);
      expect(replay(s, record(g)).forecast, g.forecast);
    },
  );
}
