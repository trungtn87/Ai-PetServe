import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';

import 'bot_labels.dart';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/rng.dart';
import 'package:z_def/core/evolution.dart';

import 'phase7_campaign_test.dart' hide main;

typedef Row = ({
  int n,
  String? rule,
  int wall,
  int freeWall,
  List<Apex> win,
  List<Apex> free,
  double removed,
  int tied,
  int attempts,
  int timeouts,
});
const workers = 3;
List<Row> evaluate(int worker) {
  final result = <Row>[];
  for (var n = 6 + worker; n <= 300; n += workers) {
    var timeouts = 0;
    final c = chapterOf(n);
    // Đo luật giới hạn của bài; biến thể cấm tháp chương xa đo ở bot chiến dịch.
    final drawn = templates[(c - 2) % 10].generate(n, levels.last);
    final s = drawn.has(Variant.ban) ? drawn.withoutLimit() : drawn;
    if (n > 105 && s.limit == null) continue;
    final p = Progress()..parts = 100000;
    for (int i = 1; i < n; i++) {
      p.stars[i] = 3;
    }
    for (final m in Mutation.values) {
      p.samples[m] = 100;
    }
    for (final u in catalog) {
      while (u.buy(p)) {}
    }
    // Thử mọi tập tháp. Cùng một thứ tự theo seed cho hai
    // cấu hình đối xứng (đảo hướng tất cả các tháp trong bộ).
    final open = p.opened.where((t) => t.index < 7).toList();
    // Cùng bậc cho hai phía, mỗi 3 chương sau Chương 11 thêm 1 bậc.
    final rank = (c - 11) ~/ 3;
    if (rank > 0) p.wallRank = rank;
    final pool = <Game>[];
    final active = <Game>[];
    final limit = s.limit;
    final freeStage = s.withoutLimit();
    for (int mask = 1; mask < 1 << open.length; mask++) {
      final selected = [
        for (final (i, t) in open.indexed)
          if ((mask >> i) & 1 == 1) t,
      ];
      if (selected.length > p.towerLimit) continue;
      final legal = limit?.allows(selected) ?? true;
      final rng = SeededRng(n * 127 + mask);
      rng.shuffle(selected);
      final mix = rng.nextUint32();
      for (int flip = 0; flip <= 1; flip++) {
        p.apex.clear();
        p.refined.clear();
        if (rank > 0) {
          p.refined.addEntries(selected.map((t) => MapEntry(t, rank)));
        }
        for (final t in selected) {
          p.apex[t] = Apex.of(t).elementAt(((mix >> t.index) & 1) ^ flip);
        }
        final g = bot.play(
          legal ? s : freeStage,
          p,
          kit(p, selected),
          number: n,
          upgrades: true,
          tickLimit: hz * 420,
        );
        if (!g.over) {
          timeouts++;
          continue;
        }
        pool.add(g);
        if (legal) active.add(g);
      }
    }
    Game best(List<Game> games) {
      SeededRng(n).shuffle(games);
      return games.reduce((a, b) {
        if (a.wall != b.wall) return a.wall > b.wall ? a : b;
        return a;
      });
    }

    final free = best(pool);
    final win = (s.limit?.allows(free.loadout.towers) ?? true)
        ? free
        : best(active);

    final ties = pool.where((g) => g.wall == free.wall);
    final removed = ties
        .where((g) => !(limit?.allows(g.loadout.towers) ?? true))
        .length;
    List<Apex> build(Game g) =>
        g.loadout.towers.map((t) => g.progress.apex[t]!).toList();
    result.add((
      n: n,
      rule: limit?.botLabel,
      wall: win.wall,
      freeWall: free.wall,
      win: build(win),
      free: build(free),
      removed: removed / ties.length,
      tied: ties.length,
      attempts: pool.length + timeouts,
      timeouts: timeouts,
    ));
  }
  return result;
}

void main() {
  test('Giai đoạn 7 · Đỉnh và bộ đồ trước / sau giới hạn', () async {
    final rows = (await Future.wait([
      for (int i = 0; i < workers; i++) Isolate.run(() => evaluate(i)),
    ])).expand((l) => l).toList()..sort((a, b) => a.n.compareTo(b.n));
    final counts = <Apex, int>{};
    final chapters = <Apex, Set<int>>{};
    int changed = 0, limited = 0, attempts = 0, timeouts = 0;
    var fraction = 0.0, lower = 0;
    final log = StringBuffer(
      'Chương.bài | Giới hạn | Tường tự do / có luật | Đồng hạng | Tự do | Có luật',
    );
    for (final r in rows) {
      final n = r.n;
      attempts += r.attempts;
      timeouts += r.timeouts;
      expect(r.wall, greaterThan(0), reason: 'Bài $n');
      if (r.rule != null) {
        limited++;
        if (r.wall < r.freeWall) lower++;
        fraction += r.removed;
        if (!r.free.toSet().containsAll(r.win) ||
            !r.win.toSet().containsAll(r.free)) {
          changed++;
        }
      }
      if (n <= 105) {
        for (final a in r.win) {
          counts.update(a, (i) => i + 1, ifAbsent: () => 1);
          (chapters[a] ??= <int>{}).add(chapterOf(n));
        }
      }
      String names(List<Apex> peaks) =>
          peaks.map((a) => a.botLabel).join(' · ');
      log.write(
        '\n${chapterOf(n)}.${stageOf(n)} | ${r.rule ?? "—"} | ${r.freeWall}/${r.wall} | ${r.tied} | ${names(r.free)} | ${names(r.win)}',
      );
    }
    for (final a in Apex.values.take(14)) {
      log.write(
        '\n${a.botLabel} | ${counts[a] ?? 0} bài | ${chapters[a]?.length ?? 0} chương',
      );
    }
    // ignore: avoid_print
    print(
      '$log\nĐổi bộ $changed/$limited · Chia đều đồng hạng ${(100 * fraction / limited).toStringAsFixed(2)}% · Giảm máu tối đa $lower/$limited · Quá 420 giây $timeouts/$attempts',
    );
    expect(rows.where((r) => r.n <= 105), hasLength(100));
    expect(chapters.keys, containsAll(Apex.values.take(14)));
    for (final t in TowerType.values.take(7)) {
      final pair = Apex.of(t).map((a) => counts[a] ?? 0);
      expect(pair, everyElement(greaterThan(0)));
      expect(
        pair.every((v) => 5 * v <= 4 * (pair.first + pair.last)),
        isTrue,
        reason: t.label,
      );
    }
    expect(100 * changed, greaterThanOrEqualTo(70 * limited));
  }, timeout: const Timeout(Duration(minutes: 15)));
}
