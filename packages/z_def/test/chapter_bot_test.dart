import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/catalog.dart';

import 'helpers.dart';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

void main() {
  test('Thua bài 2, mua Xuyên giáp bằng tiền trận thua và thử lại', () {
    final bot = ChapterBot(catalog);
    final level = loadChapter()[1];
    final p = Progress();
    p.stars[1] = 1;
    Game run([Module? module]) => bot.play(
      level,
      p,
      Loadout(
        towers: [TowerType.gun, TowerType.cannon],
        skills: [Skill.strike],
        modules: {if (module != null) TowerType.gun: module.name},
      ),
      novice: true,
    );
    final failed = run();
    expect(failed.phase, Phase.lost);
    expect(failed.lossHint, contains('xuyên giáp'));
    p.finish(
      level: 2,
      earnedStars: failed.stars,
      killsReward: failed.partsFromKills,
      waves: failed.durations.length,
    );
    expect(p.parts, 307);
    expect(p.available(3), isFalse);
    for (final m in [Module.pierce, Module.chain]) {
      expect(
        catalog
            .singleWhere((u) => u.category == Category.module && u.id == m.name)
            .buy(p),
        isTrue,
      );
    }
    final pierced = run(Module.pierce);
    final chained = run(Module.chain);
    expect(pierced.phase, Phase.won);
    expect(pierced.wall, greaterThan(chained.wall));
    // ignore: avoid_print
    print(
      'Bài 2 cùng chiến thuật | Không module ${failed.wall} | Xuyên giáp ${pierced.wall} | Điện chuỗi ${chained.wall}',
    );
  });

  test('Chương 1 · Chơi lại, nhịp nâng, lựa chọn, độ phủ và thời lượng', () {
    final levels = loadChapter();
    expect(levels.map((s) => s.waves.length), [3, 4, 4, 5, 5]);
    final report = ChapterReport(levels);
    // ignore: avoid_print
    print(report.table);
    expect(
      report.attempts
          .where((a) => a.game.phase == Phase.won)
          .map((a) => a.level),
      [1, 2, 3, 4, 5],
    );
    expect(report.attempts.any((a) => a.attempt > 1), isTrue);
    for (final a in report.attempts) {
      expect(a.attempt, lessThanOrEqualTo(5));
      if (a.level <= 2) {
        expect(a.affordable, inInclusiveRange(1, 3));
        expect(a.purchases, inInclusiveRange(1, 3));
      }
      if (a.game.phase == Phase.lost) expect(a.purchases, greaterThan(0));
      expect(
        a.game.durations,
        everyElement(inInclusiveRange(40 * hz, 70 * hz)),
      );
    }
    expect(report.comparisons, hasLength(5));
    expect(
      report.comparisons.where((c) => c.meaningful).length,
      greaterThanOrEqualTo(3),
    );
    for (final c in report.comparisons) {
      expect(c.ranked, hasLength(240));
      expect(c.paced, isTrue);
      expect(c.elapsed, c.best.durations);
    }
    expect(report.towers, containsAll(TowerType.values));
    expect(report.skills, containsAll(Skill.values));
    expect(report.modules, containsAll(Module.values));
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('Kiểm bộ đo bằng dữ liệu giả, tách khỏi số đo Chương 1', () {
    const gun = Upgrade(Category.tower, 'gun', 'Súng máy', cap: 10);
    const cannon = Upgrade(Category.tower, 'cannon', 'Pháo', cap: 10);
    final bot = ChapterBot([gun, cannon]);
    final gunKit = Loadout(towers: [TowerType.gun], skills: []);
    final cannonKit = Loadout(towers: [TowerType.cannon], skills: []);
    const level = Scenario(
      [
        [(tick: 40 * hz, column: 2, type: RobotType.flying)],
      ],
      10,
      {RobotType.flying: 1},
      parts: {RobotType.flying: 1},
    );
    final runs = bot.campaign([level], (_, p) => gunKit, [gun]);
    expect(runs.single.game.phase, Phase.won);
    expect(runs.single.reward, 232);
    expect(runs.single.purchases, 4);
    expect(runs.single.affordable, 4);
    final failed = bot.campaign([level, level], (_, p) => cannonKit, [cannon]);
    expect(failed, hasLength(5));
    expect(failed.last.level, 1);
    final comparison = bot.compare(level, Progress(), [gunKit, cannonKit]);
    expect(comparison.meaningful, isTrue);
    expect(comparison.usedTowers, {TowerType.gun});
    expect(comparison.elapsed, comparison.best.durations);
    expect(comparison.paced, isTrue);
  });
}
