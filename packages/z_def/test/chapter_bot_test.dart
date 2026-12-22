import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

void main() {
  test('Thua bài 2, mua Xuyên giáp bằng tiền trận thua và thử lại', () {
    final bot = ChapterBot(catalog);
    final level = loadChapter()[1];
    final p = Progress();
    p.stars[1] = 1;
    Game run(Progress state, [Module? module]) => bot.play(
      level,
      state,
      Loadout(
        towers: [TowerType.gun, TowerType.cannon],
        skills: [Skill.strike],
        modules: {if (module != null) TowerType.gun: module.name},
      ),
      novice: true,
    );
    final failed = run(p);
    expect(failed.phase, Phase.lost);
    expect(failed.lossHint, contains('xuyên giáp'));
    p.finish(
      level: 2,
      earnedStars: failed.stars,
      killsReward: failed.partsFromKills,
      waves: failed.durations.length,
    );
    expect(p.parts, 168);
    expect(p.available(3), isFalse);
    // Mỗi lựa chọn bắt đầu từ cùng số dư sau trận thua.
    Game retry(Module m) {
      final copy = Progress.decode(p.encode());
      final item = catalog.singleWhere(
        (u) => u.category == Category.module && u.id == m.name,
      );
      expect(item.buy(copy), isFalse);
      // Đối chứng 4038 với thân cấp 1. Giá cũ và hiệu lực phải giữ
      // khi mang module đã mua sang cây mới.
      final old = Upgrade(
        item.category,
        item.id,
        item.label,
        cap: item.cap,
        owner: m.owner,
      );
      expect(old.buy(copy), isTrue);
      expect(copy.parts, 18);
      return run(copy, m);
    }

    final pierced = retry(Module.pierce);
    final chained = retry(Module.chain);
    expect(pierced.phase, Phase.won);
    expect(pierced.wall, greaterThan(chained.wall));
    // ignore: avoid_print
    print(
      'Bài 2 cùng chiến thuật | Không module ${failed.wall} (+${p.parts}) | Xuyên giáp ${pierced.wall} | Điện chuỗi ${chained.wall}',
    );
  });

  test(
    'Chương 1 · Hai bot, thưởng thắng đầu, lựa chọn, độ phủ và thời lượng',
    () {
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
      expect(
        levels.map((s) => s.hpPercent),
        everyElement(inInclusiveRange(100, 160)),
      );
      expect(
        report.firstLosses.map((a) => a.level).toSet().length,
        greaterThanOrEqualTo(2),
      );
      for (final a in report.attempts) {
        expect(a.attempt, lessThanOrEqualTo(5));
        if (a.game.phase == Phase.lost) expect(a.purchases, greaterThan(0));
      }
      expect(report.experts.map((a) => a.level), [1, 2, 3, 4, 5]);
      for (final a in report.experts) {
        expect(a.attempt, 1);
        expect(a.game.phase, Phase.won);
      }
      for (final runs in [report.attempts, report.experts]) {
        final wins = runs.where((a) => a.game.phase == Phase.won);
        expect(
          wins.singleWhere((a) => a.level == 1).reward,
          inInclusiveRange(200, 300),
        );
        expect(
          wins.singleWhere((a) => a.level == 2).reward,
          inInclusiveRange(280, 420),
        );
        for (final a in runs) {
          expect(
            a.game.durations,
            everyElement(inInclusiveRange(40 * hz, 70 * hz)),
          );
        }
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
      expect(
        report.towers,
        containsAll(TowerType.values.where((t) => towerUnlock[t]! <= 5)),
      );
      expect(report.skills, containsAll(Skill.values));
      expect(
        report.modules,
        containsAll(Module.values.where((m) => towerUnlock[m.owner]! <= 5)),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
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
    final runs = bot.campaign(
      [level, level],
      (_, p) => gunKit,
      novice: true,
      upgrade: (_, p) => bot.spend(p, [gun]),
    );
    expect(runs.first.game.phase, Phase.won);
    expect(runs.first.reward, 160);
    expect(runs.first.purchases, 3);
    expect(runs.last.game.progress.parts, 29);
    final failed = bot.campaign(
      [level, level],
      (_, p) => cannonKit,
      novice: true,
      upgrade: (_, p) => bot.spend(p, [cannon]),
    );
    expect(failed, hasLength(5));
    expect(failed.last.level, 1);
    final expert = bot.campaign(
      [level, level],
      (_, p) => cannonKit,
      novice: false,
      upgrade: (_, p) => fail('Không nâng để thử lại khi đo bot giỏi'),
    );
    expect(expert.single.game.phase, Phase.lost);
    final comparison = bot.compare(level, Progress(), [gunKit, cannonKit]);
    expect(comparison.meaningful, isTrue);
    expect(comparison.usedTowers, {TowerType.gun});
    expect(comparison.elapsed, comparison.best.durations);
    expect(comparison.paced, isTrue);
  });
}
