import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';
import 'phase7_campaign_test.dart' show levels;
import 'phase9_campaign_test.dart' as baseline;
import 'phase9b_campaign_test.dart' show Strategy, finish, expert;
import 'phase13_campaign_test.dart' show LaneReport;

class Results {
  final near = LaneReport(), far = LaneReport();
  final tops = List.generate(5, (_) => <TowerType, int>{});
  void first(int chapter, Game g) {
    if (chapter < 12 || chapter > 60) return;
    final row = tops[BossKind.zone(chapter)];
    final damage = g.matchStats.damage;
    if (damage.isEmpty) return;
    final t = damage.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    row[t] = (row[t] ?? 0) + 1;
  }
}

Results measure(Strategy strategy, bool enabled, {bool distant = false}) {
  final result = Results();
  final chapters = Chapter.parse(
    File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
    herds: enabled,
  );
  final last = ChapterReport(loadChapter(), compare: false).experts.last.game;
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  final replayed = <int>{};
  final until = distant ? 120 : 60;
  for (var n = 6; n <= until * 5; n++) {
    if (stageOf(n) == 1) p.prepare(chapters, levels.last);
    final chapter = chapterOf(n);
    final report = chapter <= 60 ? result.near : result.far;
    bool won = false, tripled = false;
    for (int attempt = 1; attempt <= 40; attempt++) {
      if ((p.relief[n]?.left ?? 0) > 0) {
        final code = p.battle(n)!.hardships.keys.firstOrNull;
        if (code == null ? p.redraw(n) : p.easeRule(n, code)) report.relieved++;
      }
      final s = p.battle(n)!;
      baseline.prepare(p, expanded: strategy == Strategy.skilled);
      final k = 1 + (attempt - 1) % 3;
      final g = chapter < 12 || strategy == Strategy.fixed
          ? baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true)
          : strategy == Strategy.skilled
          ? expert(p, s, n, k)
          : baseline.run(p, s, n, k);
      if (enabled &&
          strategy == Strategy.normal &&
          chapter >= 12 &&
          g.encountered.isNotEmpty &&
          replayed.add(BossKind.zone(chapter))) {
        final copy = replay(thawScenario(freezeScenario(s)), record(g));
        expect([copy.stars, copy.wall], [g.stars, g.wall]);
      }
      finish(p, g);
      if (chapter >= (distant ? 61 : 12)) {
        if (attempt == 1) {
          report.first(s, g);
          result.first(chapter, g);
        }
        if (attempt <= 3 && g.stars == 3) tripled = true;
        if (attempt > report.most) {
          report.most = attempt;
          report.hardest = n;
        }
      }
      if (g.stars == 0) continue;
      won = true;
      if (strategy != Strategy.skilled || tripled || attempt >= 3) break;
    }
    if (chapter >= 12 && tripled) report.within++;
    if (!won) {
      report.stuck.add(n);
      break;
    }
  }
  if (enabled && strategy == Strategy.normal) expect(replayed, hasLength(5));
  return result;
}

void compare(Strategy strategy) {
  final old = measure(strategy, false), fresh = measure(strategy, true);
  for (final far in [false, true]) {
    if (far && strategy == Strategy.fixed) continue;
    // Như phase13, trước chương bắt đầu đo, bot giỏi chơi lại cả bài
    // đã thắng để tích lũy tài nguyên.
    final a = far ? measure(strategy, false, distant: true).far : old.near;
    final b = far ? measure(strategy, true, distant: true).far : fresh.near;
    String row(LaneReport r) =>
        '${r.wins}/${r.levels} | ${r.triples} | ${r.within} | ${r.most} | ${r.stuck}';
    // ignore: avoid_print
    print(
      '${strategy.name} ${far ? "61–120" : "12–60"} | thắng đầu | 3★ đầu | 3★ ≤3 | lượt tối đa | kẹt\nCũ | ${row(a)}\nMới | ${row(b)}',
    );
    for (final r in [a, b]) {
      expect(r.stuck, isEmpty);
      expect(r.levels, far ? 300 : 245);
    }
  }
  final r = fresh.near;
  if (strategy == Strategy.normal) {
    for (int z = 0; z < 5; z++) {
      String rank(Map<TowerType, int> scores) =>
          (scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .map((e) => '${e.key.name} ${e.value}')
              .join(', ');
      // ignore: avoid_print
      print('Khu $z | ${rank(old.tops[z])} | ${rank(fresh.tops[z])}');
    }
    expect(r.wins * 100, inInclusiveRange(60 * 245, 70 * 245));
    expect(r.most, lessThanOrEqualTo(8));
  } else if (strategy == Strategy.fixed) {
    expect(r.triples * 100, lessThanOrEqualTo(60 * 245));
  } else {
    expect(r.within * 100, greaterThanOrEqualTo(90 * 245));
  }
}

void main() => test(
  'Bầy quái · thường và phát lại năm khu',
  () => compare(Strategy.normal),
  timeout: const Timeout(Duration(minutes: 30)),
);
