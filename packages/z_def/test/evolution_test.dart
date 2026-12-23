import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

MatchStats damage(TowerType t, [int n = 100]) => MatchStats()..damage[t] = n;
Payout finish(Progress p, int level, MatchStats stats, {int stars = 2}) =>
    p.finish(
      level: level,
      earnedStars: stars,
      killsReward: 0,
      waves: 0,
      stats: stats,
      day: DateTime(2026, 12, 20 + level),
    );

void main() {
  test('Ba trận kể cả thua, tính trên tổng sát thương và bỏ trận thứ tư', () {
    final p = Progress();
    for (final stats in [
      damage(TowerType.cannon, 1000),
      damage(TowerType.gun, 68),
      damage(TowerType.cannon, 16),
    ]) {
      expect(finish(p, 1, stats, stars: 0).discovery, isNull);
    }
    final d = finish(p, 1, damage(TowerType.cannon, 16)).discovery!;
    expect(d.mutation, Mutation.armor);
    expect(d.reason, contains('68%'));
    expect(d.reason, contains('3 trận'));
    expect(d.reason, contains('Gai bắn'));
    expect(p.evolution.recent, hasLength(3));
    expect(finish(p, 1, damage(TowerType.cannon), stars: 3).discovery, isNull);
    expect(finish(p, 2, damage(TowerType.cannon), stars: 0).discovery, isNull);
    expect(p.evolution.history.single, d);
  });

  test(
    'Cộng số lần dùng và tính thời gian hạ trung bình theo loại trong ba trận',
    () {
      final p = Progress();
      for (final n in [1, 2, 3]) {
        final stats = MatchStats(overloads: n)
          ..casts.addAll({Skill.repair: 1, Skill.strike: n})
          ..built[TowerType.gun] = n
          ..kills.addAll({RobotType.runner: n, RobotType.soldier: 1})
          ..killTicks.addAll({RobotType.runner: 60, RobotType.soldier: 45});
        finish(p, 1, stats, stars: 0);
      }
      final totals = Progress.decode(p.encode()).evolution.totals;
      expect(totals.favorite, Skill.strike);
      expect(totals.fastest, RobotType.runner);
      expect(totals.overloads, 6);
      expect(totals.built[TowerType.gun], 6);
    },
  );

  test('Chọn theo tháp dẫn đầu, Sương giá, cánh và cách trị đã mở', () {
    Discovery? pick(MatchStats stats, {bool chain = false}) {
      final p = Progress();
      p.towers[TowerType.cannon] = 2;
      if (chain) p.modules[Module.chain.name] = 1;
      return finish(p, 1, stats).discovery;
    }

    expect(pick(damage(TowerType.gun))!.mutation, Mutation.armor);
    expect(pick(damage(TowerType.cannon))!.mutation, Mutation.scatter);
    expect(pick(damage(TowerType.antiAir))!.mutation, Mutation.divide);
    expect(pick(damage(TowerType.beam))!.mutation, Mutation.divide);
    expect(
      pick(damage(TowerType.beam), chain: true)!.mutation,
      Mutation.shield,
    );
    expect(pick(MatchStats(slowTicks: 30 * hz))!.mutation, Mutation.resist);
    expect(pick(MatchStats(slowTicks: 30 * hz - 1)), isNull);
    expect(
      pick(MatchStats()..placements.addAll({1: 2, 3: 1, 6: 1}))!.mutation,
      Mutation.flank,
    );
    expect(pick(MatchStats()..placements.addAll({1: 2, 6: 2})), isNull);
    final p = Progress();
    finish(p, 1, damage(TowerType.gun));
    expect(finish(p, 2, damage(TowerType.gun)).discovery, isNull);
    p.modules['chain'] = 1;
    expect(
      finish(p, 3, damage(TowerType.gun)).discovery!.mutation,
      Mutation.shield,
    );
  });

  test(
    'Thay cũ, giữ bài cũ qua lần mở sau, tối đa hai lần và tiếp tục sau bài 5',
    () {
      final p = Progress();
      final snapshots = <int, List<Mutation>>{};
      for (var n = 1; n <= 5; n++) {
        snapshots[n] = p.evolution.at(n);
        final stats = switch (n) {
          2 => damage(TowerType.cannon, 900),
          3 => MatchStats(slowTicks: 100 * hz),
          5 => MatchStats()..placements[7] = 5,
          _ => damage(TowerType.gun, 500 * n),
        };
        final result = finish(p, n, stats);
        expect(result.discovery, isNotNull);
      }
      expect(p.evolution.history.map((e) => e.mutation), [
        Mutation.armor,
        Mutation.scatter,
        Mutation.resist,
        Mutation.armor,
        Mutation.flank,
      ]);
      final copy = Progress.decode(p.encode());
      expect(copy.encode(), p.encode());
      expect(copy.evolution.at(5), [Mutation.armor, Mutation.resist]);
      for (final e in snapshots.entries) {
        expect(copy.evolution.at(e.key), e.value);
        expect(
          finish(copy, e.key, damage(TowerType.gun), stars: 3).discovery,
          isNull,
        );
      }
    },
  );

  test('Tỷ lệ từng đợt, mỗi vị trí tối đa một dấu và trinh sát khớp trận', () {
    for (final level in loadChapter().skip(1)) {
      for (final a in Mutation.values) {
        for (final b in Mutation.values) {
          final active = [a, if (a != b) b];
          final plan = MutationPlan(level, active);
          expect(plan.affected.keys, unorderedEquals(active));
          for (final (i, row) in plan.waves.indexed) {
            expect(row.length, level.waves[i].length);
            expect(
              row.nonNulls.length / row.length,
              inInclusiveRange(.20, .35),
            );
            for (final (j, m) in row.indexed) {
              if (m != null) {
                expect(plan.affected[m], contains(level.waves[i][j].type));
              }
            }
          }
        }
      }
    }
  });

  test('Bản ghi lệnh có đột biến phát lại đúng cả thống kê trận', () {
    final p = Progress();
    finish(p, 1, damage(TowerType.gun));
    finish(p, 2, damage(TowerType.cannon, 300));
    p.towers[TowerType.cannon] = 2;
    final level = loadChapter()[2];
    final g = ChapterBot(catalog).play(level, p, Loadout.trial, number: 3);
    final copy = replay(level, record(g));
    expect(copy.plan.waves, g.plan.waves);
    expect(copy.wall, g.wall);
    expect(copy.kills, g.kills);
    expect(jsonEncode(copy.matchStats), jsonEncode(g.matchStats));
    final s = g.matchStats;
    expect(s.built.values.fold(0, (a, b) => a + b), g.history.length);
    expect(s.placements.keys, containsAll([2, 6]));
    expect(s.overloads, greaterThan(0));
    expect(s.favorite, Skill.strike);
    expect(s.fastest, isNotNull);
    expect(s.slowTicks, greaterThan(0));
    expect(
      s.share(TowerType.gun) + s.share(TowerType.cannon),
      closeTo(1, .0001),
    );
    expect(
      jsonEncode(MatchStats.read(jsonDecode(jsonEncode(s)))),
      jsonEncode(s),
    );
  });

  Game group(Mutation m, {RobotType type = RobotType.soldier}) {
    final scenario = Scenario(
      [List<Spawn>.filled(3, (tick: 0, column: 2, type: type))],
      0,
      {type: 2, RobotType.swarm: 9},
      parts: {type: 4, RobotType.swarm: 10},
    );
    return Game(scenario, seed: 1, mutations: [m]);
  }

  test('Chia đôi tại chỗ, không nhân nhựa sống hay hạt giống, đợi con chết mới thắng', () {
    final g = group(Mutation.divide)
      ..build(2, TowerType.gun)
      ..start()
      ..steps(5);
    final parent = g.robots.singleWhere((r) => r.mutation != null);
    expect(g.strike(1), isTrue);
    expect(g.fighting, isTrue);
    expect(g.robots, hasLength(2));
    for (final child in g.robots) {
      expect(child.distance, parent.distance);
      expect(child.hp, 15);
      expect(child.mutation, isNull);
    }
    g.steps(hz * 30);
    expect(g.phase, Phase.won);
    expect(g.partsFromKills, 12);
    expect(g.energy, 100 + 6 + g.tick ~/ hz * 4);
  });

  test(
    'Không chặn hết Gai bắn cấp 1, Màng nhầy 60 và Miễn chậm đúng một nửa',
    () {
      final heavy = group(Mutation.armor, type: RobotType.heavy)
        ..build(2, TowerType.gun)
        ..start()
        ..steps(5);
      final target = heavy.robots.singleWhere((r) => r.mutation != null);
      expect(target.armor, 8);
      heavy.aim(2, Priority.focus, target.id);
      heavy.steps(14 * hz);
      expect(target.hp, lessThan(target.maxHp));
      final shield = group(Mutation.shield)
        ..start()
        ..steps(5);
      final robot = shield.robots.singleWhere((r) => r.mutation != null);
      expect(robot.shield, 60000);
      shield.strike(1);
      expect(robot.hp, 40);
      final ice = group(Mutation.resist)
        ..build(2, TowerType.ice)
        ..start()
        ..steps(5);
      for (final r in ice.robots) {
        r.distance = 9 * units;
      }
      ice.steps(10);
      for (final r in ice.robots) {
        expect(r.distance - 9 * units, r.mutation == null ? 210 : 280);
      }
    },
  );
}
