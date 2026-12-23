import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

const gun = TowerType.gun, cannon = TowerType.cannon, aa = TowerType.antiAir;
final noviceKit = Loadout(
  towers: [gun, aa, cannon],
  skills: [Skill.strike, Skill.repair],
  modules: {gun: 'pierce', aa: 'twin', cannon: 'fire'},
);

Loadout pick(int chapter) => Loadout(
  towers: switch (chapter) {
    4 || 7 || 9 => [aa, gun, cannon],
    3 || 8 => [cannon, gun, aa],
    _ => [gun, cannon, aa],
  },
  skills: [Skill.strike, Skill.repair],
  modules: {gun: 'chain', cannon: 'cluster', aa: 'twin'},
);

void settle(Progress progress, Game game) {
  progress.finish(
    level: game.level,
    earnedStars: game.stars,
    killsReward: game.partsFromKills,
    waves: game.durations.length,
    stats: game.matchStats,
    day: DateTime(2026, 12, 22),
  );
}

// Cặp tháp theo thứ tự xây 2,6 / 3,5 / 1,7 (nếu mở) / hai ụ hàng 13.
List<TowerType> bossFormation(int c) => switch ((c - 2) % 10 + 2) {
  2 || 9 => [cannon, cannon, aa, aa, cannon, cannon, gun, gun],
  3 => [gun, gun, cannon, cannon, gun, gun, cannon, cannon],
  4 => [aa, aa, cannon, cannon, cannon, cannon, gun, gun],
  8 => [cannon, gun, gun, aa, aa, cannon, cannon, cannon],
  5 => [gun, gun, cannon, cannon, aa, aa, cannon, cannon],
  6 => [cannon, cannon, gun, gun, aa, aa, gun, gun],
  7 => [aa, aa, cannon, cannon, gun, gun, cannon, cannon],
  _ => [cannon, cannon, gun, gun, aa, aa, cannon, cannon],
};

// Cùng một nhánh mua bằng số dư thật cho cả ba bot ở bài trùm.
// Chỉ mua ụ nếu cần thêm hỏa lực. Chương 8 và 9 cần đạn tầm xa.
Progress bossProgress(Progress p, int c) {
  final copy = Progress.decode(p.encode());
  for (final u in catalog.where((u) => u.unlocked(copy))) {
    final goal = switch (u.category) {
      Category.passive when u.id == 'turret' && c != 2 && c != 4 => 2,
      Category.ammo when c == 8 => 5,
      Category.ammo when c == 9 => 3,
      _ => 0,
    };
    while (u.rank(copy) < goal) {
      expect(
        u.buy(copy),
        isTrue,
        reason: 'Thiếu linh kiện chương $c · ${u.label}',
      );
    }
  }
  return copy;
}

// Giữ nguyên seed giao chiến. Chỉ thay seed rút thẻ để thử TỪNG lệnh hợp lệ.
// Nếu ba thẻ tệ nhất vẫn có một thẻ 3 sao, mọi bộ ba đều có cách giữ sao.
void checkWorstDraft(ChapterBot bot, Game g, List<TowerType>? formation) {
  final scores = <int>[];
  for (final t in g.eligible) {
    int seed = 0;
    while (true) {
      final pool = g.eligible.toList();
      TacticalChoice.draw(pool, seed, g.level);
      if (pool.take(3).contains(t)) break;
      seed++;
      if (seed > 1000) fail('Không rút được ${t.label}');
    }
    final run = bot.play(
      g.scenario,
      g.progress,
      g.loadout,
      number: g.level,
      skipRest: !g.scenario.boss,
      formation: formation,
      preferred: t,
      tacticSeed: seed,
    );
    expect(run.tactic, t);
    scores.add(run.stars);
  }
  scores.sort();
  expect(scores[2], 3, reason: 'Bài ${g.level} · $scores');
}

// Các trận đã tạo bằng bản 4037 phải tiếp tục chơi được với đồ cũ.
// Dữ liệu mô phỏng từ Chapter.generate cho Chương 2–21 tại 5c5872d.
final saved = Progress.decode(
  utf8.decode(
    gzip.decode(
      File('${packageRoot()}/test/fixtures/4037.json.gz').readAsBytesSync(),
    ),
  ),
);

void main() {
  test('50 bài liên tiếp · cùng cấp chuẩn, thay đồ theo trinh sát và nâng sau khi thua', () {
    final bot = ChapterBot(catalog, legacyRules: true);
    final levels = loadChapter();
    // Lấy đúng bộ thắng tốt nhất bài 5 trong 240 bộ và ngân sách chơi lại
    // Chương 1. Giữ mốc cấp chuẩn ở bài thường, trừ chi phí nhánh trùm.
    final chapterOne = ChapterReport(levels, legacyRules: true);
    for (final a in chapterOne.experts) {
      if (a.game.stars == 3) checkWorstDraft(bot, a.game, null);
    }
    final best = chapterOne.comparisons.last.best;
    final p = best.progress;
    final firstBoss = chapterOne.experts.last.game;
    expect(firstBoss.tick, inInclusiveRange(300 * hz, 360 * hz));
    expect(firstBoss.mother?.core.hp, 0);
    // ignore: avoid_print
    print(
      'MOTHER-01 C1 · ${firstBoss.tick / hz} giây · bot kém ${chapterOne.attempts.last.attempt} lượt',
    );
    final plan = [
      for (final id in [
        'turret',
        'wall',
        'battery',
        'generator',
        'chain',
        'cluster',
        'repair',
        'recovery',
        'gun',
        'cannon',
        'twin',
        'antiAir',
        'strike',
      ])
        ...catalog.where((u) => u.id == id),
    ];
    final gaps = <int>{};
    int triples = 0, losses = 0;
    final table = StringBuffer(
      'Chương.Bài | Máu | Giỏi ★ tường | Đồ C1 ★ tường | Kém ★ lần đầu | Lượt qua | Giây mỗi đợt ×1\n',
    );
    for (var n = 6; n <= 55; n++) {
      final c = chapterOf(n);
      final s = saved.generated[n]!;
      final kit = pick(c);
      final start = s.boss ? bossProgress(p, c) : p;
      final formation = s.boss ? bossFormation(c) : null;
      final expert = bot.play(
        s,
        start,
        kit,
        number: n,
        formation: formation,
        skipRest: !s.boss,
      );
      final classic = bot.play(
        s,
        start,
        best.loadout,
        number: n,
        skipRest: !s.boss,
      );
      expect(start.tech, isEmpty);
      if (s.boss) {
        expect(expert.mother?.core.hp, 0);
        expect(
          expert.tick,
          inInclusiveRange(300 * hz, 360 * hz),
          reason: 'Trùm C$c · ${expert.tick / hz}s',
        );
        // ignore: avoid_print
        print(
          'Trùm C$c · ${(expert.tick / hz).toStringAsFixed(1)} giây · ${expert.wall} / ${classic.wall}',
        );
        expect(
          expert.stars > classic.stars ||
              (expert.wall - classic.wall) * 4 >= expert.maxWall,
          isTrue,
          reason: 'Trùm C$c · ${expert.wall} / ${classic.wall}',
        );
      }
      if (expert.stars > classic.stars ||
          (expert.wall - classic.wall) * 4 >= expert.maxWall) {
        gaps.add(c);
      }
      if (expert.stars == 3) {
        triples++;
        checkWorstDraft(bot, expert, formation);
      }
      // Mỗi bài là một nhánh riêng từ cùng bản lưu trước trận. Nâng bằng
      // số dư thực, không mang đồ đã nâng ở nhánh này vào phép đo bài sau.
      final q = Progress.decode(start.encode());
      var novice = bot.play(s, q, noviceKit, novice: true, number: n);
      final first = novice.stars;
      if (first == 0) losses++;
      settle(q, novice);
      var tries = 1;
      while (novice.stars == 0 && tries < 5) {
        expect(bot.spend(q, plan), greaterThan(0), reason: 'Bài $n');
        novice = bot.play(s, q, kit, novice: true, number: n);
        settle(q, novice);
        tries++;
      }
      final seconds = expert.durations
          .map((d) => (d / hz).toStringAsFixed(1))
          .join(' / ');
      table.writeln(
        '$c.${stageOf(n)} | ${s.hpPercent}% | ${expert.stars}★ ${expert.wall}/${expert.maxWall} | ${classic.stars}★ ${classic.wall} | $first★ | $tries | $seconds',
      );
      expect(expert.phase, Phase.won, reason: table.toString());
      expect(expert.durations, hasLength(s.waves.length));
      expect(
        expert.durations,
        everyElement(inInclusiveRange(40 * hz, 70 * hz)),
        reason: table.toString(),
      );
      expect(novice.phase, Phase.won, reason: table.toString());
      p.parts = start.parts;
      settle(p, expert);
    }
    table.writeln(
      'Giỏi 3★ $triples/50 · Kém thua $losses/50 · Đổi đồ đạt ${gaps.length}/10 chương',
    );
    // ignore: avoid_print
    print(table);
    expect(triples, lessThanOrEqualTo(20));
    expect(losses, greaterThanOrEqualTo(20));
    expect(gaps, unorderedEquals(List.generate(10, (i) => i + 2)));
  }, timeout: const Timeout(Duration(minutes: 3)));

  for (final archived in [true, false]) {
    test(
      'Chương 12–21 · đủ cấp, đủ công nghệ · ${archived ? "4037" : "4038"}',
      () {
        final chapters = loadTemplates(classic: true),
            economy = loadChapter().last;
        final bot = ChapterBot(catalog, legacyRules: true);
        final p = Progress()..parts = 100000;
        for (int n = 1; n <= 55; n++) {
          p.stars[n] = 3;
        }
        for (final m in Mutation.values) {
          p.samples[m] = 100;
        }
        for (final u in catalog.where((u) => u.after <= 55)) {
          while (u.rank(p) < u.cap) {
            expect(u.buy(p), isTrue);
          }
        }
        int wins = 0;
        final rows = StringBuffer('Chương xa | Sao từng bài | Lượt chơi');
        for (int c = 12; c <= 21; c++) {
          final results = <int>[], tries = <int>[];
          for (int n = c * 5 - 4; n <= c * 5; n++) {
            final s = archived
                ? saved.generated[n]!
                : chapters[c - 12].generate(n, economy).withoutLimit();
            int k = 0;
            late Game g;
            for (final kit in [pick(c - 10), pick(4), pick(3)]) {
              k++;
              g = bot.play(
                s,
                p,
                kit,
                number: n,
                formation: s.boss && k == 1 ? bossFormation(c) : null,
              );
              if (g.stars > 0) {
                wins++;
                break;
              }
            }
            if (g.stars == 3) {
              checkWorstDraft(
                bot,
                g,
                s.boss && k == 1 ? bossFormation(c) : null,
              );
            }
            results.add(g.stars);
            tries.add(k);
            if (p.available(n)) settle(p, g);
          }
          rows.write('\n$c | $results | $tries');
        }
        // ignore: avoid_print
        print('$rows\nThắng $wins/50');
        expect(wins, greaterThanOrEqualTo(30));
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
