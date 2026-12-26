import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

void main() {
  test('Lịch thật bài 31 · đợt ba không còn Mắt bay', () {
    final chapters = Chapter.parse(
      File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
      herds: true,
    );
    final s = chapters[chapterOf(31) - 2].generate(31, loadChapter().last);
    expect(s.waves[2].where((r) => r.type == RobotType.flying), hasLength(31));
    final row = scoutWaves(s, 31, MutationPlan(s, const []))[2];
    expect(row.where((r) => r.$1 == RobotType.flying), isEmpty);
    expect(row.map((r) => r.$1), contains(RobotType.soldier));
  });

  test('Đợt chỉ có một Mắt bay · Mắt bay đổi thành Lính, không gợi ý xả phòng không', () {
    const group = [(tick: 0, column: 2, type: RobotType.soldier)];
    const s = Scenario(
      [
        group,
        group,
        [(tick: 0, column: 2, type: RobotType.flying)],
      ],
      0,
      {},
      parts: {RobotType.soldier: 1},
      rules: [Rule.noRest],
      herdShare: 35,
    );
    final g = Game(
      s,
      seed: 1,
      level: 31,
      loadout: Loadout(towers: [TowerType.antiAir], skills: [Skill.strike]),
    )..start();
    for (int i = 0; i < 2; i++) {
      g.steps(5);
      g.hurt(g.robots.single, 10000);
      g.step();
    }
    expect(g.phase, Phase.choice);
    expect(g.focusType, RobotType.soldier);
    expect(g.eligible, isNot(contains(Tactic.discharge)));
    final roster = scoutWaves(s, 31, g.plan).expand((row) => row);
    expect(roster.map((r) => r.$1), everyElement(RobotType.soldier));
    expect(roster.map((r) => r.$2).whereType<Herd>(), isEmpty);
  });

  for (int z = 0; z < 5; z++) {
    test(
      'Khu $z · Dò hang khớp từng quái, cột và nhịp, phát lại cả hai thẻ',
      () {
        const group = [(tick: 0, column: 2, type: RobotType.soldier)];
        const s = Scenario(
          [
            group,
            group,
            [
              (tick: 0, column: 2, type: RobotType.flying),
              (tick: 0, column: 3, type: RobotType.heavy),
              (tick: 1, column: 1, type: RobotType.runner),
              (tick: 4, column: 2, type: RobotType.flying),
              (tick: 5, column: 2, type: RobotType.soldier),
            ],
          ],
          0,
          {},
          parts: {RobotType.soldier: 1},
          rules: [Rule.noRest],
          herdShare: 100,
          chapterName: 'Khu',
        );
        final level = 56 + z * 5;
        for (final tactic in [Tactic.scout, Tactic.focus]) {
          Game start(int seed) =>
              Game(
                  s,
                  seed: seed,
                  level: level,
                  loadout: Loadout(
                    towers: [TowerType.gun, TowerType.beam],
                    skills: [Skill.strike],
                  ),
                )
                ..build(2, TowerType.beam)
                ..start()
                ..steps(60 * hz);
          final g = Iterable.generate(
            40,
            start,
          ).firstWhere((g) => g.choices.contains(tactic));
          final row = scoutWaves(s, level, g.plan, seed: g.seed)[2];
          expect(g.choose(tactic), isTrue);
          final tick = g.tick;
          g.steps(10);
          final actual = [
            for (final r in g.robots)
              (
                tick: r.born - tick,
                column: r.column,
                type: r.type,
                herd: r.herd,
              ),
          ];
          expect(actual, hasLength(5));
          expect([for (final r in actual) (r.type, r.herd)], row);
          if (tactic == Tactic.scout) expect(g.forecast, actual);
          final counts = <RobotType, int>{};
          for (final r in actual) {
            counts[r.type] = (counts[r.type] ?? 0) + 1;
          }
          expect(
            counts[g.focusType],
            counts.values.reduce((a, b) => a > b ? a : b),
          );
          if (!counts.containsKey(RobotType.flying)) {
            expect(g.focusType, isNot(RobotType.flying));
          }
          g.steps(200 * hz);
          expect(g.over, isTrue);
          final copy = replay(s, record(g));
          expect(
            [copy.stars, copy.wall, copy.forecast],
            [g.stars, g.wall, g.forecast],
          );
        }
      },
    );
  }
}
