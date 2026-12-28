import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'phase7_campaign_test.dart' hide main, bot;

final player = ChapterBot(catalog);
void prepare(
  Progress p, {
  bool expanded = false,
  bool reserveStarCores = false,
}) {
  for (final e in p.mastery.entries) {
    while (e.value.pending > 0) {
      e.value.choose(e.key, e.value.offers(e.key).first);
    }
  }
  if (p.sockets > 0) {
    for (final t in p.mounted.keys.toList()) {
      for (final g in [...p.mounted[t]!]) {
        p.detach(t, g);
      }
    }
    // Đối chứng 2.31 dùng cùng số lõi mua công thức. Ván thường vẫn
    // tự dùng cả lõi thưởng từ các chương đủ 15 sao.
    final budget = reserveStarCores
        ? BossKind.values.fold<int>(
            0,
            (n, k) => n + p.cores(k) - p.starCores(k),
          )
        : null;
    if (budget == null || budget >= Fusion.cores) {
      for (final f in Fusion.values) {
        if (p.learn(f)) break;
      }
    }
    p.gems.sort((a, b) => b.rank.compareTo(a.rank));
    for (int slot = 0; slot < p.sockets; slot++) {
      for (final t in [...preferred, if (expanded) ...older]) {
        if (p.gems.isNotEmpty) p.equip(t, p.gems.first);
      }
    }
  }
  spend(p, expanded: expanded);
}

int swaps = 0, used = 0, changed = 0;
Game run(
  Progress p,
  Scenario s,
  int n,
  int k, {
  bool skilled = false,
  bool control = false,
}) {
  final order = build(p, s, k, n);
  // So sánh cùng bốn tháp xoay theo seed, cùng kỹ năng tấn công.
  // Bot giỏi chọn module theo tháp, đặt và nâng mỗi giây, dùng Bùng sức.
  final regular = k == 1;
  final original = order.first;
  if (regular && p.resistance.containsKey(order.first.name)) {
    final replacement = order.indexWhere(
      (t) => !p.resistance.containsKey(t.name),
    );
    if (replacement > 0) {
      order.insert(0, order.removeAt(replacement));
      if (!skilled) swaps++;
    }
  }
  final load = regular && !skilled ? rotate(p, order, n) : kit(p, order);
  final recipe = p.recipes
      .where((f) => f.allowed(s.limit, load.towers) && load.size < p.towerLimit)
      .firstOrNull;
  final gear = Loadout(
    towers: load.towers,
    skills: skilled ? [Skill.strike, Skill.emp] : load.skills,
    modules: load.modules,
    fusion: recipe,
  );
  final g = player.play(
    s,
    p,
    gear,
    number: n,
    novice: regular && !skilled,
    upgrades: true,
    formation: regular ? null : order,
    fusionIndex: recipe == null ? null : 3,
  );
  if (regular && !skilled && original != order.first && g.stars > 0) {
    final totals = p.totals;
    final previous = totals.keys.reduce(
      (a, b) => totals[a]! >= totals[b]! ? a : b,
    );
    final stats = g.matchStats;
    final now = {
      for (final e in stats.damage.entries) e.key.name: e.value,
      ...stats.fused,
    };
    final top = now.keys.reduce((a, b) => now[a]! >= now[b]! ? a : b);
    if (previous == original.name &&
        top != previous &&
        !p.resistance.containsKey(top)) {
      changed++;
    }
  }
  if (!control && !skilled && g.history.any((t) => t.fusion != null)) used++;
  return g;
}

void main() {
  test('4041 · Chương 12–60 · cùng tiến trình, đổi chủ lực khi bị kháng', () {
    final last = ChapterReport(levels, compare: false).experts.last.game;
    final p = Progress.decode(last.progress.encode());
    p.finish(
      level: 5,
      earnedStars: last.stars,
      killsReward: last.partsFromKills,
      waves: last.durations.length,
      stats: last.matchStats,
    );
    int control = 0, normalStars = 0, normalRow = 0, most = 0, maxExpert = 0;
    int normal = 0, expert = 0, win = 0, three = 0, roots = 0, skilledWins = 0;
    final table = StringBuffer(
      'Chương | Thắng đầu | 3 sao đầu (thường / giỏi) | Ngọc | Cấp TB | Kháng TB',
    );
    for (int n = 6; n <= 300; n++) {
      final c = chapterOf(n);
      if (stageOf(n) == 1) p.prepare(templates, levels.last);
      // Đối chứng 4041 dùng mốc sao cũ. Tiến trình 4042 đo riêng ở phase9b.
      final s = p.generated[n]!.withChallenge(null);
      prepare(p);
      if (c >= 12) {
        // Đo riêng đội hình cố định kèm Vá tường của giai đoạn 7.
        if (run(p, s, n, 2, control: true).stars == 3) {
          control++;
        }
        final g = run(p, s, n, 1, skilled: true);
        if (g.stars > 0) skilledWins++;
        int tries = 1;
        var attempt = g;
        while (attempt.stars == 0 && tries < 3) {
          attempt = run(p, s, n, ++tries, control: true);
        }
        expect(attempt.stars, greaterThan(0), reason: 'Giỏi bài $n');
        if (tries > maxExpert) maxExpert = tries;
        if (g.stars == 3) {
          expert++;
          three++;
        }
      }
      for (int k = c < 12 ? 2 : 1; k <= 3; k++) {
        final g = run(p, s, n, k);
        p.finish(
          level: n,
          earnedStars: g.stars,
          killsReward: g.partsFromKills,
          waves: g.durations.length,
          stats: g.matchStats,
          day: DateTime(2026, 12, 23),
        );
        if (roots == 0 && p.decoded(Mutation.flank)) roots = c;
        if (g.stars > 0) {
          if (k > most) most = k;
          if (k == 1) {
            if (g.stars == 3) {
              normalRow++;
              normalStars++;
            }
            win++;
            normal++;
          }
          if (stageOf(n) == 5) {
            final copy = replay(s, record(g));
            expect(
              [copy.wall, copy.energy, copy.matchStats.toJson()],
              [g.wall, g.energy, g.matchStats.toJson()],
            );
          }
          break;
        }
        prepare(p);
      }
      expect(p.stars.containsKey(n), isTrue, reason: 'Bài $n');
      if (c >= 12 && stageOf(n) == 5) {
        final count = p.gems.length + p.mounted.values.expand((g) => g).length;
        final average =
            p.mastery.values.fold<int>(0, (n, m) => n + m.level) / 7;
        final resist =
            p.resistance.values.fold<int>(0, (a, b) => a + b) /
            (7 + p.recipes.length);
        table.write(
          '\n$c | $win | $normalRow / $three | $count | ${average.toStringAsFixed(2)} | ${resist.toStringAsFixed(2)}',
        );
        win = three = normalRow = 0;
      }
    }
    // ignore: avoid_print
    print(
      '$table\nThường $normal/245 · Giỏi $skilledWins/245 · 3★ $expert/245 · Đối chứng Vá tường $control/245 · Ray trượt $roots · Đổi $swaps, đổi chủ lực $changed · Ghép $used · 3★ thường $normalStars · Lượt tối đa $most / $maxExpert',
    );
    // 2.17.0: ba trùm mới có phép đánh trả nên lối thường thua thêm 4 bài
    // (159 và 109 trước đó), hai lối kia giữ nguyên.
    // 2.18.0: bot dồn năng lượng đợt cuối cho Siêu tháp thay vì Bùng sức.
    // 2.20.0: ghép tháp từ Chương 12 bằng lõi trùm.
    expect([normal, normalStars, expert, control], [161, 105, 142, 238]);
    expect(roots, inInclusiveRange(1, 29));
    expect(changed, greaterThan(0));
    expect(used, greaterThan(0));
    expect(normal * 100, inInclusiveRange(40 * 245, 70 * 245));
    expect(expert * 100, lessThanOrEqualTo(60 * 245));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
