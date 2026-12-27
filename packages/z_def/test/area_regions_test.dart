import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

void main() {
  test('Thời tiết 4:1:1:1:1, đột biến riêng, không chồng Màng nhầy', () {
    final p = Progress();
    for (final region in [1, 2, 3, 5, 6]) {
      final counts = List.filled(5, 0);
      for (int seed = 0; seed < 256; seed++) {
        final a = Area.fromSnapshot(seed, p, region: region);
        counts[a.weather.index]++;
        expect(
          a.mutations.toSet(),
          hasLength(
            region < 3
                ? 0
                : region < 6
                ? 1
                : 2,
          ),
        );
        if (a.mutations.contains(Mutation.shield)) {
          for (int w = 5; w < 16; w++) {
            expect(
              a.spawns(w).any((s) => s.type == RobotType.shielder),
              isFalse,
            );
          }
        }
        final base = Area.fromSnapshot(seed, p);
        expect(a.paths, base.paths);
        expect(a.health(8), base.health(8));
        expect(a.kinds, base.kinds);
        expect(a.card(14), base.card(14));
        if (region == 2) expect(a.spawns(8), base.spawns(8));
      }
      expect(counts, region == 1 ? [256, 0, 0, 0, 0] : [128, 32, 32, 32, 32]);
    }
  });
  test('Bàn rộng, trùm mỗi sáu đợt, không gộp đợt trùm', () {
    final maps = <BattleMap>{};
    for (int region = 1; region <= 6; region++) {
      for (int seed = 0; seed < 128; seed++) {
        final a = Area.fromSnapshot(
          seed,
          Progress(),
          region: region,
          boss: true,
        );
        maps.add(a.map);
        expect(a.cells.every((c) => !a.map.rock(c.column, c.row)), isTrue);
        final run = AreaRun(a);
        expect(run.tray, hasLength(6));
        run.tray.clear();
        for (final w in [6, 12, 18]) {
          run.wave = w - 2;
          expect(run.begin(3), isFalse);
          run.wave++;
          expect(run.begin(2), isFalse);
          run.wave++;
          expect(run.begin(2), isFalse);
        }
        expect(run.begin(), isTrue);
        final g = run.board;
        expect(g.mother!.kind, BossKind.at(region));
        expect(g.mutations, a.mutations);
        expect(g.scenario.weather, a.weather);
        expect(g.scenario.herdShare, 0);
        expect(g.level, 60);
        expect(g.scenario.bossHp, 50);
        run.score.kill(g.mother!.core, 1);
        expect(run.score.total, 1200);
      }
    }
    expect(maps, containsAll(MapLayout.values));
  });
  test('Trùm thật vượt 180 giây và vỡ tường ở 300 giây', () {
    final run = AreaRun(Area.fromSnapshot(11, Progress(), boss: true))
      ..wave = 6;
    run.tray.clear();
    expect(run.begin(), isTrue);
    final g = run.board, core = g.mother!.core;
    core.frozen = 301 * hz;
    // Giữ riêng trùm bị đóng băng tới sát mốc, không cho lính phá cổng.
    while (!run.done && g.tick <= 180 * hz) {
      g.robots.removeWhere((r) => r is! BossPart);
      run.step();
    }
    expect(core.frozen, 0);
    expect(core.distance, greaterThan(0));
    while (!run.done && g.tick < 300 * hz) {
      g.robots.removeWhere((r) => r is! BossPart);
      core.distance = 0;
      run.step();
    }
    expect(g.tick, 300 * hz);
    expect(g.phase, Phase.lost);
  });
  test('Đội 3, 4, 5 tháp tính mốc khu trùm và vùng 2 qua isolate', () async {
    for (final size in [3, 4, 5]) {
      final p = Progress();
      for (int w = 1; w <= (size == 3 ? 1 : size - 1); w++) {
        p.stars[w] = 2;
      }
      p.towers.addAll({
        TowerType.gun: 3,
        TowerType.cannon: 2,
        TowerType.ice: 3,
      });
      expect(p.opened, hasLength(size));
      for (final boss in [true, false]) {
        final seed = 700 + size;
        final marks = await rateInBackground(seed, p, region: 2, boss: boss);
        final direct = rateArea(
          seed,
          p.encode(includeLevels: false),
          region: 2,
          boss: boss,
        );
        expect(
          [marks.seed, marks.silver, marks.fill],
          [direct.seed, direct.silver, direct.fill],
        );
        expect(marks.pass, (marks.silver * (boss ? .55 : .68)).round());
        expect(marks.cleared >= 8 || marks.attempts == 8, isTrue);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
