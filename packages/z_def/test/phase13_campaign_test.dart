import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';
import 'phase7_campaign_test.dart' hide main, bot;
import 'phase9_campaign_test.dart' as baseline;
import 'phase9b_campaign_test.dart' hide main;

typedef Tally = ({int levels, int wins, int triples});

class LaneReport {
  final kinds = <String, Tally>{};
  int levels = 0, wins = 0, triples = 0, most = 0, hardest = 0, relieved = 0;
  int within = 0;
  final stuck = <int>[];

  void first(Scenario s, Game g) {
    final name = s.lanes?.kind.label ?? 'Trùm';
    final old = kinds[name] ?? (levels: 0, wins: 0, triples: 0);
    final win = g.stars > 0 ? 1 : 0, triple = g.stars == 3 ? 1 : 0;
    levels++;
    wins += win;
    triples += triple;
    kinds[name] = (
      levels: old.levels + 1,
      wins: old.wins + win,
      triples: old.triples + triple,
    );
  }
}

/// Một tiến trình chơi liền bản đồ nhiều đường, có dùng lối thoát khi kẹt.
/// Chỉ đo từ Chương [from], các chương trước chơi để lấy linh kiện.
LaneReport travel(
  Strategy strategy, {
  required int until,
  int from = 12,
  int tries = 40,
}) {
  final report = LaneReport();
  final chapters = loadTemplates(paths: true);
  final last = ChapterReport(loadChapter(), compare: false).experts.last.game;
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  for (var n = 6; n <= until * 5; n++) {
    if (stageOf(n) == 1) p.prepare(chapters, levels.last);
    final chapter = chapterOf(n);
    var won = false, tripled = false;
    for (var attempt = 1; attempt <= tries; attempt++) {
      if ((p.relief[n]?.left ?? 0) > 0) {
        final code = p.battle(n)!.hardships.keys.firstOrNull;
        if (code == null ? p.redraw(n) : p.easeRule(n, code)) {
          report.relieved++;
        }
      }
      final s = p.battle(n)!;
      baseline.prepare(p, expanded: strategy == Strategy.skilled);
      final k = 1 + (attempt - 1) % 3;
      final Game game;
      if (chapter < 12 || strategy == Strategy.fixed) {
        game = baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true);
      } else if (strategy == Strategy.skilled) {
        game = expert(p, s, n, k);
      } else {
        game = baseline.run(p, s, n, k);
      }
      finish(p, game);
      if (chapter >= from) {
        if (attempt == 1) report.first(s, game);
        if (attempt <= 3 && game.stars == 3) tripled = true;
        if (attempt > report.most) {
          report.most = attempt;
          report.hardest = n;
        }
      }
      if (game.stars == 0) continue;
      won = true;
      // Người chơi giỏi thử lại tới ba lượt để lấy 3 sao.
      if (strategy != Strategy.skilled || tripled || attempt >= 3) break;
    }
    if (chapter >= from && tripled) report.within++;
    if (!won) {
      report.stuck.add(n);
      p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
    }
  }
  return report;
}

void show(String name, LaneReport r) {
  String part(int a, int b) => '$a/$b · ${(a * 100 / b).toStringAsFixed(1)}%';
  // ignore: avoid_print
  print(
    '$name · thắng đầu ${part(r.wins, r.levels)} · 3★ đầu ${part(r.triples, r.levels)} · 3★ trong 3 lượt ${part(r.within, r.levels)} · nhiều nhất ${r.most} lượt ở bài ${r.hardest} · dùng lối thoát ${r.relieved} lần · kẹt ${r.stuck}',
  );
  for (final e in r.kinds.entries) {
    final t = e.value;
    // ignore: avoid_print
    print(
      '  ${e.key} | ${t.levels} | ${part(t.wins, t.levels)} | ${part(t.triples, t.levels)}',
    );
  }
}

void main() {
  const wait = Timeout(Duration(minutes: 10));
  test('13 · Người chơi thường, Chương 12–60', () {
    final r = travel(Strategy.normal, until: 60);
    show('Thường', r);
    expect(r.levels, 245);
    expect(r.stuck, isEmpty);
    expect(r.wins * 100, inInclusiveRange(40 * 245, 70 * 245));
  }, timeout: wait);
  test('13 · Đội cố định, Chương 12–60', () {
    final r = travel(Strategy.fixed, until: 60);
    show('Cố định', r);
    expect(r.stuck, isEmpty);
    expect(r.triples * 100, lessThanOrEqualTo(60 * 245));
    for (final e in r.kinds.entries) {
      expect(e.value.wins * 100, greaterThanOrEqualTo(75 * e.value.levels));
    }
  }, timeout: wait);
  test('13 · Người chơi giỏi, Chương 12–60', () {
    final r = travel(Strategy.skilled, until: 60);
    show('Giỏi', r);
    expect(r.stuck, isEmpty);
    expect(r.within * 100, greaterThanOrEqualTo(90 * 245));
  }, timeout: wait);
  test('13 · Chương 61–120 không kẹt bài nào · thường', () {
    final r = travel(Strategy.normal, until: 120, from: 61);
    show('Thường xa', r);
    expect(r.stuck, isEmpty);
  }, timeout: wait);
  test('13 · Chương 61–120 không kẹt bài nào · giỏi', () {
    final r = travel(Strategy.skilled, until: 120, from: 61);
    show('Giỏi xa', r);
    expect(r.stuck, isEmpty);
  }, timeout: wait);
}
