import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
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

void main() {
  test('50 bài liên tiếp · cùng cấp chuẩn, thay đồ theo trinh sát và nâng sau khi thua', () {
    final bot = ChapterBot(catalog);
    final levels = loadChapter();
    final chapters = loadTemplates();
    // Lấy đúng bộ thắng tốt nhất bài 5 trong 240 bộ và ngân sách chơi lại
    // Chương 1. Khóa cấp để so độ khó giữa các bài, giữ linh kiện kiếm được.
    final best = ChapterReport(levels).comparisons.last.best;
    final p = best.progress;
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
      final s = chapters[c - 2].generate(n, levels.last);
      final kit = pick(c);
      final expert = bot.play(s, p, kit, number: n);
      final classic = bot.play(s, p, best.loadout, number: n);
      if (expert.stars > classic.stars ||
          (expert.wall - classic.wall) * 4 >= expert.maxWall) {
        gaps.add(c);
      }
      if (expert.stars == 3) triples++;
      // Mỗi bài là một nhánh riêng từ cùng bản lưu trước trận. Nâng bằng
      // số dư thực, không mang đồ đã nâng ở nhánh này vào phép đo bài sau.
      final q = Progress.decode(p.encode());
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
}
