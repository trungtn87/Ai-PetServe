import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

void main() {
  final templates = loadTemplates(maps: false);
  final old = loadChapter().last;
  Scenario generate(int chapter, [int stage = 1]) =>
      templates[(chapter - 2) % 10].generate((chapter - 1) * 5 + stage, old);

  test('Kịch bản, chu kỳ, luật thứ hai và máu không có trần', () {
    expect(templates.map((c) => c.name), [
      'Bầy ký sinh',
      'Đoàn khổng lồ',
      'Trời đen',
      'Phá tường',
      'Hai mũi giáp công',
      'Màng nhầy xanh',
      'Cạn năng lượng',
      'Tường nứt',
      'Bão cánh',
      'Hang nữ chúa',
    ]);
    expect(templates.map((c) => c.formation), Formation.values);
    for (final (i, rule) in Rule.values.indexed) {
      expect(generate(i + 2).rules, [rule]);
    }
    expect(generate(10).rules, [Rule.fast, Rule.lowStart]);
    for (int c = 11; c <= 41; c++) {
      final s = generate(c);
      expect(s.chapterName, templates[(c - 2) % 10].name);
      expect(s.rules.toSet(), hasLength(2));
      expect(s.rules, generate(c, 5).rules);
      if (c % 10 != 1) {
        expect(s.rules.first, templates[(c - 2) % 10].rules.first);
      }
    }
    expect(generate(10000, 5).hpPercent, 552 + 3 * (50000 - 55));
    expect(() => Chapter.parse('[]'), throwsFormatException);
  });

  test(
    '50 bài liền tất định, tăng ngân sách, đủ 70% và đổi thứ tự loại cùng cánh',
    () {
      List<(RobotType, int)>? last;
      for (int c = 2; c <= 11; c++) {
        int budget = 0;
        final template = templates[c - 2];
        for (int stage = 1; stage <= 5; stage++) {
          final s = generate(c, stage);
          expect(s.hpPercent, 160 + 8 * ((c - 2) * 5 + stage - 1));
          expect(s.waves.length, inInclusiveRange(4, 5));
          expect(s.story, isNotEmpty);
          expect(freezeScenario(s), freezeScenario(generate(c, stage)));
          final robots = s.waves.expand((w) => w).toList();
          expect(robots.length, greaterThan(budget));
          budget = robots.length;
          final primary = robots.where((r) => template.main.contains(r.type));
          expect(primary.length * 10, budget * (c == 11 ? 9 : 7));
          expect(s.enemies, containsAll(template.main));
          final order = robots
              .map((r) => (r.type, (r.column - 4).sign))
              .toList();
          expect(order, isNot(last));
          last = order;
          for (final wave in s.waves) {
            expect(wave.last.tick, inInclusiveRange(40 * hz, 70 * hz));
            if (c == 2) expect(wave.map((r) => r.column).toSet(), hasLength(7));
            if ([3, 5, 9].contains(c)) expect(wave.first.type, RobotType.heavy);
            if (c == 4 || c == 9) {
              final air = wave.where((r) => r.type == RobotType.flying);
              expect(air.map((r) => (r.column - 4).sign).toSet(), {-1, 1});
              if (c == 4) {
                expect(
                  wave
                      .where((r) => r.type != RobotType.flying)
                      .map((r) => r.column),
                  everyElement(inInclusiveRange(3, 5)),
                );
              }
            }
            if (c == 6) {
              for (final type in [RobotType.runner, RobotType.breaker]) {
                final first = wave.firstWhere((r) => r.type == type);
                expect(first.tick, 8 * hz);
                expect(first.column < 4, isNot(wave.first.column < 4));
              }
            }
          }
        }
      }
    },
  );

  test('Tám luật đi vào trận thật kể cả khi có nâng cấp', () {
    Game game(int c) => Game(generate(c), seed: 1);
    expect(game(3).energy, 100);
    expect(game(4).maxWall, 900);
    expect(game(8).income, 3);
    expect(game(6).scenario.direction(0), isNull);
    expect(game(2).scenario.direction(0), isNotNull);
    expect(game(9).positions, [2, 3, 5, 6]);
    expect(game(9).build(1, TowerType.gun), isFalse);
    final p = Progress()
      ..passives.addAll({
        Passive.wall: 5,
        Passive.battery: 2,
        Passive.generator: 2,
      });
    expect(Game(generate(4), seed: 1, progress: p).maxWall, 1350);
    expect(Game(generate(3), seed: 1, progress: p).energy, 150);
    expect(Game(generate(8), seed: 1, progress: p).income, 4);

    final group = List<Spawn>.filled(10, (
      tick: 0,
      column: 2,
      type: RobotType.soldier,
    ));
    Game sample(int c) =>
        Game(
            Scenario([group, group], 10, {}, rules: generate(c).rules),
            seed: 1,
          )
          ..start()
          ..steps(5);
    final normal = sample(3), fast = sample(2);
    final a = normal.robots.first.distance, b = fast.robots.first.distance;
    normal.steps(10);
    fast.steps(10);
    expect(
      (fast.robots.first.distance - b) * 10,
      (normal.robots.first.distance - a) * 11,
    );
    final shield = sample(7);
    expect(shield.robots.where((r) => r.shield == 40000), hasLength(2));
    final siege = sample(5)..strike(1);
    expect(siege.wave, 2);
    expect(siege.phase, Phase.battle);
    expect(siege.rest, 0);
  });

  test('Đọc v2 thắng bài 5, chốt cả chương và giữ đúng bài khi đổi bộ tạo', () {
    final p = Progress()..towers[TowerType.gun] = 7;
    for (int i = 1; i <= 5; i++) {
      p.finish(level: i, earnedStars: 2, killsReward: 4, waves: 4);
    }
    final legacy = jsonDecode(p.encode()) as Map..remove('chapter');
    final upgraded = Progress.decode(jsonEncode(legacy));
    expect(upgraded.chapter, 2);
    expect(upgraded.parts, p.parts);
    expect(upgraded.towers, p.towers);
    expect(upgraded.stars, p.stars);
    expect(upgraded.available(6), isTrue);
    expect(upgraded.prepare(templates, old), isTrue);
    final reopened = Progress.decode(upgraded.encode());
    expect(reopened.prepare(templates.reversed.toList(), old), isFalse);
    for (int i = 6; i <= 10; i++) {
      expect(
        freezeScenario(reopened.generated[i]!),
        freezeScenario(upgraded.generated[i]!),
      );
    }
    reopened.chapter = 1;
    expect(Progress.decode(reopened.encode()).chapter, 1);
    expect(reopened.generated, hasLength(5));
  });

  test(
    'Biến đổi tiếp tục sau bài 5, tối đa hai lần mỗi chương, luôn có cách trị',
    () {
      final p = Progress();
      p.towers[TowerType.cannon] = 2;
      for (int i = 1; i <= 20; i++) {
        final stats = MatchStats();
        stats.damage[switch (i % 3) {
              0 => TowerType.cannon,
              1 => TowerType.gun,
              _ => TowerType.antiAir,
            }] =
            1 << i;
        p.finish(
          level: i,
          earnedStars: 1,
          killsReward: 0,
          waves: 4,
          stats: stats,
        );
        expect(p.evolution.at(i + 1).length, lessThanOrEqualTo(2));
      }
      final history = Progress.decode(p.encode()).evolution.history;
      expect(history.any((e) => e.level == 5), isTrue);
      expect(history.last.level, greaterThan(15));
      expect(
        history.where((e) => e.mutation == Mutation.armor).length,
        greaterThan(2),
      );
      for (final row in history) {
        expect(row.mutation.canCounter(p), isTrue);
        expect(
          history
              .where(
                (e) =>
                    chapterOf(e.level) == chapterOf(row.level) &&
                    e.mutation == row.mutation,
              )
              .length,
          lessThanOrEqualTo(2),
        );
      }
    },
  );
}
