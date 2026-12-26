// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';
import 'phase7_campaign_test.dart' show levels;
import 'phase9_campaign_test.dart' as baseline;
import 'phase9b_campaign_test.dart' show Strategy, finish, expert;
import 'phase13_campaign_test.dart' show LaneReport;

enum Mode { old, auto, adapt }

void adapt(Game g) {
  for (final t in g.towers) {
    if (t.module == null || t.offline > 0) continue;
    final targets = g.robots
        .where((r) => r.hp > 0 && !r.hiddenGhost && t.covers(r))
        .toList();
    if (targets.isEmpty) continue;
    final m = switch (t.type) {
      TowerType.gun
          when targets.length >= 3 || targets.any((r) => r.shield > 0) =>
        Module.chain,
      TowerType.gun
          when targets.length == 1 &&
              (targets.first.armor > 0 || targets.first is BossPart) =>
        Module.pierce,
      TowerType.beam when targets.every((r) => r.shield == 0) => Module.split,
      TowerType.ice => Module.brittle,
      TowerType.coil when targets.any((r) => r.hp > 100) => Module.surge,
      TowerType.vine when targets.length >= 2 => Module.barb,
      _ => null,
    };
    if (m != null && t.module != m) g.switchModule(t.slot, m);
  }
}

// Ghi sát thương mỗi lần đổi, tính cả tháp đã bán.
class Usage {
  final mounts = <Module, int>{}, damage = <Module, int>{};
  final previous = <Tower, ({Module module, int start})>{};
  int total = 0, switches = 0;
  void sample(Game g) {
    for (final t in g.history) {
      final old = previous[t];
      if (old != null && (g.over || old.module != t.module)) {
        damage[old.module] = (damage[old.module] ?? 0) + t.damage - old.start;
      }
      final m = t.module;
      if (m != null && old?.module != m) {
        mounts[m] = (mounts[m] ?? 0) + 1;
        previous[t] = (module: m, start: t.damage);
      }
      if (g.over) total += t.damage;
    }
    if (g.over) {
      previous.clear();
      switches += g.commands.where((c) => c.order == Order.switchModule).length;
    }
  }

  void show(String id) {
    final stats = Module.values
        .map(
          (m) =>
              '${m.name}:${mounts[m] ?? 0}/${damage[m] ?? 0}/${(100 * (damage[m] ?? 0) / total).toStringAsFixed(2)}%',
        )
        .join(' ');
    print('$id · $total sát thương · $switches lần đổi · $stats');
  }
}

List<LaneReport> measure(Strategy strategy, Mode mode, bool far) {
  final fresh = mode != Mode.old;
  final chapters = Chapter.parse(
    File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
    herds: true,
  );
  // Đo Chương 1 riêng, hai bên đều được nâng tháp trong trận.
  final initial = ChapterReport(
    loadChapter(),
    compare: false,
    upgrades: true,
    battleModules: fresh,
  );
  // Cùng bản lưu sau bài 5 của herds_campaign_test, kể cả số linh kiện.
  final last = ChapterReport(loadChapter(), compare: false).experts.last.game;
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  final early = LaneReport(), main = LaneReport();
  final usage = Usage(), opening = Usage();
  final id = '${strategy.name} ${mode.name}';
  void show(String range, LaneReport r) => print(
    '$id $range | ${r.levels} | ${r.wins} | ${r.triples} | ${r.within} | ${r.hardest} x${r.most} | ${r.stuck}',
  );
  void tally(LaneReport r, Game g, int attempt) {
    if (attempt == 1) r.first(g.scenario, g);
    if (attempt > r.most) {
      r.most = attempt;
      r.hardest = g.level;
    }
  }

  final triples = <int>{};
  for (final a
      in strategy == Strategy.normal ? initial.attempts : initial.experts) {
    tally(early, a.game, a.attempt);
    if (a.attempt <= 3 && a.game.stars == 3) triples.add(a.level);
  }
  early.within = triples.length;
  baseline.player.battleModules = fresh;
  final from = far ? 61 : 12;
  for (var n = 6; n <= (far ? 600 : 300); n++) {
    if (stageOf(n) == 1) p.prepare(chapters, levels.last, legacyFusion: true);
    final chapter = chapterOf(n);
    final report = chapter < 12 ? early : main;
    final usageNow = chapter < 12 ? opening : usage;
    final collect = fresh && (chapter < 12 && !far || chapter >= from);
    final count = chapter >= from;
    baseline.player.onDecision = (g) {
      if (collect) usageNow.sample(g);
      if (mode == Mode.adapt) adapt(g);
      if (collect && mode == Mode.adapt) usageNow.sample(g);
    };
    bool won = false, tripled = false;
    for (int attempt = 1; attempt <= 40; attempt++) {
      if ((p.relief[n]?.left ?? 0) > 0) {
        final code = p.battle(n)!.hardships.keys.firstOrNull;
        if (code == null) {
          p.redraw(n);
        } else {
          p.easeRule(n, code);
        }
      }
      final s = p.battle(n)!;
      baseline.prepare(p, expanded: strategy == Strategy.skilled);
      final k = 1 + (attempt - 1) % 3;
      final g = chapter < 12 || strategy == Strategy.fixed
          ? baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true)
          : strategy == Strategy.skilled
          ? expert(p, s, n, k)
          : baseline.run(p, s, n, k);
      if (collect) usageNow.sample(g);
      p.lastModules.addAll(g.equipped);
      finish(p, g);
      if (count || chapter < 12) {
        tally(report, g, attempt);
        if (attempt <= 3 && g.stars == 3) tripled = true;
      }
      if (g.stars == 0) continue;
      won = true;
      if (strategy != Strategy.skilled || (count && tripled) || attempt >= 3) {
        break;
      }
    }
    if (tripled) report.within++;
    if (!won) {
      // Như phase13, ghi kẹt rồi mở bài kế để đo nốt. Không cộng vào số thắng.
      if (count || chapter < 12) report.stuck.add(n);
      p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
    }
    if (n == 55 && !far) show('1-11', early);
  }
  show(far ? '61-120' : '12-60', main);
  if (fresh) {
    if (!far) opening.show('$id 2–11');
    usage.show('$id $from');
  }
  expect(early.levels, 55);
  expect(main.levels, far ? 300 : 245);
  return [early, main];
}

void suite(Strategy strategy, bool far) {
  test('Module cấp 3 · ${strategy.name} · ${far ? "61–120" : "1–60"}', () {
    addTearDown(() {
      baseline.player.battleModules = false;
      baseline.player.onDecision = null;
    });
    final old = measure(strategy, Mode.old, far);
    final auto = measure(strategy, Mode.auto, far);
    final current = strategy == Strategy.skilled
        ? measure(strategy, Mode.adapt, far)
        : auto;
    final r = current.last;
    if (strategy == Strategy.skilled) {
      print(
        'Chênh 3★ trong ba lượt · ${((r.within - auto.last.within) * 100 / r.levels).toStringAsFixed(2)} điểm %',
      );
      expect(
        (r.within - auto.last.within) * 100,
        greaterThanOrEqualTo((far ? 2 : -2.5) * r.levels),
      );
      if (!far) expect(r.within * 100, greaterThanOrEqualTo(90 * r.levels));
    }
    if (!far && strategy == Strategy.normal) {
      expect(
        (old.first.wins - current.first.wins).abs() * 100,
        lessThanOrEqualTo(5 * 55),
      );
      expect(r.wins * 100, inInclusiveRange(60 * r.levels, 70 * r.levels));
    }
    if (strategy == Strategy.fixed) {
      expect(r.triples * 100, lessThanOrEqualTo(60 * r.levels));
    }
    for (final report in {...old, ...auto, ...current}) {
      expect(report.stuck, isEmpty);
    }
  }, timeout: const Timeout(Duration(minutes: 25)));
}
