import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'phase7_campaign_test.dart' hide main, bot;
import 'phase9_campaign_test.dart' as baseline;

Game expert(Progress p, Scenario s, int n, int attempt) {
  final c = s.challenge!;
  final order = build(p, s, attempt == 2 ? 3 : 2, n);
  final weak = TowerType.values
      .where((t) => t.element == c.element)
      .firstOrNull;
  final water = weak == ice;
  final fusion = water
      ? p.recipes.firstWhere(
          (f) => f.other == ice && f.allowed(s.limit, const []),
        )
      : null;
  final selected = <TowerType>{};
  for (final t in [
    if (!water && weak != null) weak,
    if (attempt == 3) coil,
    ...order,
    ...preferred,
  ]) {
    if (!p.owns(t) ||
        t.name == c.main ||
        selected.length >= p.towerLimit - (water ? 1 : 0) ||
        c.id == ChallengeId.threeTowers && selected.length >= 3) {
      continue;
    }
    if (fusion?.allowed(s.limit, {...selected, t}) ??
        s.limit?.allows({...selected, t}) ??
        true) {
      selected.add(t);
    }
  }
  final replacement = [
    gun,
    coil,
    aa,
    cannon,
    beam,
    mortar,
    ice,
  ].where(selected.contains).first;
  // Đổi vị trí tháp đánh điểm yếu từ hai cánh vào giữa, rồi dùng cả bốn.
  final weakSlots = switch (attempt) {
    1 => const {0, 1},
    2 => const {2, 3},
    _ => const {0, 1, 2, 3},
  };
  final formation = [
    for (final (i, t) in order.indexed)
      if (!water && weak != null && weakSlots.contains(i))
        weak
      else if (attempt == 3 && i >= 2 && i < 4 && selected.contains(coil))
        coil
      else if (selected.contains(t))
        t
      else
        replacement,
  ];
  final load = kit(p, formation);
  final gear = Loadout(
    towers: load.towers,
    fusion: fusion,
    modules: load.modules,
    skills: switch (c.id) {
      ChallengeId.noSkills => [],
      ChallengeId.noRoots || ChallengeId.untouched => [Skill.strike, Skill.emp],
      _ => load.skills,
    },
  );
  return baseline.player.play(
    s,
    p,
    gear,
    number: n,
    upgrades: true,
    formation: formation,
    fusionIndex: water ? [2, 0, 3][attempt - 1] : null,
    podsFirst: c.id == ChallengeId.queen60 ? attempt == 2 : null,
    // Chế độ thao tác mỗi 4 giây của bot có sẵn không bấm Bùng sức.
    novice: c.id == ChallengeId.noBurst,
  );
}

enum Strategy { normal, fixed, skilled }

class Report {
  int firstWins = 0, maxAttempts = 0, hardest = 0;
  final total = <ChallengeId, int>{};
  final triples = <ChallengeId, int>{};
  int get count => triples.values.fold(0, (sum, v) => sum + v);
}

void finish(Progress p, Game g) {
  p.finish(
    level: g.level,
    earnedStars: g.stars,
    killsReward: g.partsFromKills,
    waves: g.durations.length,
    stats: g.matchStats,
    day: DateTime(2026, 12, 23),
  );
}

Report campaign(Strategy strategy, Game last) {
  final report = Report();
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  for (int n = 6; n <= 300; n++) {
    if (stageOf(n) == 1) p.prepare(templates, levels.last);
    final s = p.generated[n]!;
    final measured = chapterOf(n) >= 12;
    final id = s.challenge?.id;
    if (measured) report.total[id!] = (report.total[id] ?? 0) + 1;
    // Mỗi lượt đều ghi thưởng, kháng và lịch sử thật, kể cả khi thua.
    // Chỉ lượt đầu của hai bot đối chứng được tính vào bảng.
    final attempts = strategy == Strategy.skilled ? 3 : 100;
    for (int attempt = 1; attempt <= attempts; attempt++) {
      baseline.prepare(p);
      // Đối chứng luôn dùng k=2 ở lượt đo. Khi thua, dùng lượt gỡ k=3
      // có sẵn của giai đoạn 9 để mở bài tiếp theo trên chính tiến trình này.
      final Game game;
      if (!measured || strategy == Strategy.fixed) {
        game = baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true);
      } else if (strategy == Strategy.normal) {
        // Lặp chuỗi 1, 2, 3 của giai đoạn 9 nếu chưa mở được bài tiếp.
        game = baseline.run(p, s, n, 1 + (attempt - 1) % 3);
      } else {
        game = expert(p, s, n, attempt);
      }
      finish(p, game);
      if (measured && attempt > report.maxAttempts) {
        report.maxAttempts = attempt;
        report.hardest = n;
      }
      if (measured && attempt == 1 && game.stars > 0) report.firstWins++;
      if (measured &&
          game.stars == 3 &&
          (strategy == Strategy.skilled || attempt == 1)) {
        report.triples[id!] = (report.triples[id] ?? 0) + 1;
      }
      if (strategy == Strategy.skilled && measured) {
        if (attempt == 3 && game.stars < 3) {
          // ignore: avoid_print
          print('Trượt $n · ${s.limit?.label} · ${game.starReasons}');
        }
        if (game.stars < 3) continue;
        if (stageOf(n) == 5) expect(replay(s, record(game)).stars, game.stars);
      }
      if (game.stars > 0) break;
    }
    expect(p.stars.containsKey(n), isTrue, reason: '$strategy bài $n');
  }
  return report;
}

void main() {
  test('9b · Ba tiến trình riêng từ bài 5 đến Chương 60', () {
    final last = ChapterReport(levels, compare: false).experts.last.game;
    final fixed = campaign(Strategy.fixed, last);
    final skilled = campaign(Strategy.skilled, last);
    final normal = campaign(Strategy.normal, last);
    final table = StringBuffer(
      'Thử thách | Số bài (cố định / giỏi) | Cố định 3★ đầu | Giỏi 3★ trong 3 lượt',
    );
    for (final id in ChallengeId.values) {
      table.write(
        '\n${id.name} | ${fixed.total[id]} / ${skilled.total[id]} | ${fixed.triples[id] ?? 0} | ${skilled.triples[id] ?? 0}',
      );
    }
    // ignore: avoid_print
    print(
      '$table\nThường thắng đầu ${normal.firstWins}/245 · Cố định 3★ đầu ${fixed.count}/245 · Giỏi 3★ trong 3 lượt ${skilled.count}/245',
    );
    for (final (name, r) in [
      ('Thường', normal),
      ('Cố định', fixed),
      ('Giỏi', skilled),
    ]) {
      // ignore: avoid_print
      print('$name · nhiều nhất ${r.maxAttempts} lượt ở bài ${r.hardest}');
      expect(r.total.values.reduce((a, b) => a + b), 245);
      expect(r.total.keys, containsAll(ChallengeId.values));
    }
    expect(normal.firstWins * 100, inInclusiveRange(40 * 245, 70 * 245));
    expect(fixed.count * 100, lessThanOrEqualTo(60 * 245));
    expect(skilled.count * 100, greaterThanOrEqualTo(90 * 245));
    for (final e in skilled.total.entries) {
      expect(
        4 * (skilled.triples[e.key] ?? 0),
        greaterThanOrEqualTo(3 * e.value),
        reason: e.key.name,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
