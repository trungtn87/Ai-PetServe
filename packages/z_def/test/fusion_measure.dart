// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/rng.dart';

import 'helpers.dart';
import 'module_measure.dart' show adapt;
import 'phase7_campaign_test.dart' show levels;
import 'phase9_campaign_test.dart' as baseline;
import 'phase9b_campaign_test.dart' show Strategy, finish, expert;

enum MachinePolicy { before, save, immediate, never }

enum Pairing { old, damage, random }

class Sample {
  int wins = 0,
      triples = 0,
      within = 0,
      games = 0,
      pairs = 0,
      ticks = 0,
      idle = 0;
  int extended = 0, cleared = 0;
  final stuck = <int>[];
  void show(String name) {
    print(
      '$name | $wins | $triples | $within | $games | $pairs | $ticks | $idle | $extended | $cleared | $stuck',
    );
  }
}

// Không vay năng lượng. Nếu chưa đủ thì xây lại ngay ở lần quyết định sau.
class Decisions {
  Decisions(this.mode, this.expert, this.rng);
  final Pairing mode;
  final bool expert;
  final SeededRng rng;
  final pending = <int, TowerType>{};
  int idle = 0;
  void think(Game g) {
    if (expert) adapt(g);
    for (final slot in pending.keys.toList()) {
      if (g.build(slot, pending[slot]!)) pending.remove(slot);
    }
    if (g.towers.length != g.positions.length ||
        g.towers.any((t) => t.battleLevel < 3)) {
      return;
    }
    if (g.surgeOpen && g.surgePick != null) {
      if (!g.surge(g.surgePick!.slot)) return;
    }
    final ready = g.towers.where((t) => t.readyToFuse).toList();
    if (!g.fusionOpen || ready.length < 2) {
      if (!g.surgeOpen &&
          (!g.freeFusion || g.towers.where((t) => !t.paired).length < 2)) {
        idle += hz;
      }
      return;
    }
    if (mode == Pairing.random) {
      rng.shuffle(ready);
    } else {
      ready.sort((a, b) => b.damage.compareTo(a.damage));
    }
    final keep = ready.first;
    final add = ready.reversed.where((t) => t != keep && !t.surged).firstOrNull;
    if (add != null &&
        g.fuse(keep.slot, add.slot) &&
        !g.build(add.slot, add.type)) {
      pending[add.slot] = add.type;
    }
  }

  void extend(Game g, Sample report) {
    report.extended++;
    final start = g.tick;
    while (g.canExtend) {
      g.extend();
      g.start();
      while (!g.over) {
        if (g.tick - start > hz * 10800) {
          throw StateError('Kẹt Đánh tiếp ${g.level}');
        }
        if (g.waveTick % hz == 0) {
          if (g.mech!.ready) g.call();
          if (g.wall < g.maxWall) g.cast(Skill.repair);
          if (g.robots.any((r) => r.row >= 10)) g.cast(Skill.emp);
          if (g.robots.isNotEmpty && g.airCooldown == 0) {
            g.strike(g.robots.first.row);
          }
          for (final t in g.towers) {
            if (t.battleLevel < 3) g.upgrade(t.slot);
          }
          g.useMachine();
          think(g);
          for (final t in g.towers) {
            if (t.cooldown == 0 && g.robots.any(t.covers)) g.overload(t.slot);
          }
        }
        g.step();
      }
    }
    report.cleared += g.cleared;
  }
}

List<Sample> measureFusion(
  Strategy strategy,
  Pairing mode,
  int seed, {
  bool far = false,
  bool overtime = true,
  MachinePolicy policy = MachinePolicy.save,
  bool allChapters = false,
  bool byZone = false,
  void Function(Game game, int attempt, int parts)? onBattle,
}) {
  final chapters = Chapter.parse(
    File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
    herds: true,
  );
  final last = ChapterReport(loadChapter(), compare: false).experts.last.game;
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  final reports = [Sample(), Sample(), Sample()];
  final skilled = strategy == Strategy.skilled;
  final control = Platform.environment['CHEST_CONTROL'] == '1';
  int earned = 0;
  baseline.player
    ..seed = seed
    ..zoneMachines =
        mode != Pairing.old &&
        policy != MachinePolicy.before &&
        policy != MachinePolicy.never
    ..immediateMachine = policy == MachinePolicy.immediate
    ..freeFusion = mode != Pairing.old
    ..battleModules = true;
  for (int n = 6; n <= (far ? 600 : 300); n++) {
    if (stageOf(n) == 1) {
      p.prepare(chapters, levels.last, legacyFusion: mode == Pairing.old);
    }
    final chapter = chapterOf(n);
    final report =
        reports[chapter < 12
            ? 0
            : chapter < 61
            ? 1
            : 2];
    final count = allChapters
        ? chapter >= 4
        : far
        ? chapter >= 61
        : chapter >= 4;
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
      final current = p.battle(n)!;
      final s = policy == MachinePolicy.before
          ? current.original.campaign(
              n,
              power: chapter < 12 || chapter > 60 ? 2 : 4.3,
            )
          : current;
      baseline.prepare(p, expanded: skilled, reserveStarCores: control);
      final k = 1 + (attempt - 1) % 3;
      final bot = Decisions(mode, skilled, SeededRng(n * 101 + seed));
      baseline.player.onDecision = bot.think;
      final g = chapter < 12 || strategy == Strategy.fixed
          ? baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true)
          : skilled
          ? expert(p, s, n, k)
          : baseline.run(p, s, n, k);
      p.lastModules.addAll(g.equipped);
      final before = p.parts;
      finish(p, g);
      if (count) {
        earned += p.parts - before;
        onBattle?.call(g, attempt, p.parts - before);
        if (attempt == 1) {
          if (g.stars > 0) report.wins++;
          if (g.stars == 3) report.triples++;
        }
        if (attempt <= 3 && g.stars == 3) tripled = true;
        report.games++;
        report.ticks += g.tick;
        report.pairs += g.commands.where((c) => c.order == Order.fuse).length;
        report.idle +=
            bot.idle *
            (chapter >= 12 && strategy == Strategy.normal && k == 1 ? 4 : 1);
        final extended = report.extended, cleared = report.cleared;
        final runs = g.machine?.runs ?? 0, ticks = g.tick, stars = g.stars;
        if (!won &&
            g.canExtend &&
            strategy != Strategy.fixed &&
            mode != Pairing.random &&
            overtime) {
          bot.extend(g, report);
        }
        if (byZone) {
          print(
            'ZM ${policy.name} ${strategy.name} $seed $n ${BossKind.zone(chapter)} $attempt $stars $ticks $runs ${report.extended - extended} ${report.cleared - cleared}',
          );
        }
      }
      if (g.stars == 0) continue;
      won = true;
      if (!skilled || chapter >= 12 && count && tripled || attempt >= 3) break;
    }
    if (tripled) report.within++;
    if (!won) {
      report.stuck.add(n);
      p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
    }
    if (n == 55 || n == 300 || n == 600) {
      report.show(
        '${strategy.name} ${mode.name} $seed $n ${far ? "far" : "near"}',
      );
    }
  }
  // Không mở rương khi đánh. Tính giá trị nếu nhận hết sau Chương 60.
  if (!far && mode == Pairing.damage && seed == 1) {
    final ready = p.readyChapters.toList();
    final perfect = ready.where((c) => p.chestTier(c) == 2).length;
    final bonus = ready.fold<int>(0, (sum, c) => sum + p.chestParts(c));
    final games = reports[0].games + reports[1].games;
    print(
      'Rương ${strategy.name} · giữ lõi=$control · $games trận · ${ready.length}/57 · $perfect/57 · $bonus/$earned',
    );
    expect(bonus, greaterThan(0));
    expect(bonus * 10, lessThanOrEqualTo(earned));
  }
  return reports;
}

// Mặc định CI đánh chiến dịch. Chạy đủ bảng bằng FUSION_REPORT=1.
// Tách theo nhóm, hạt giống và cách ghép để dễ chạy song song.
void suiteFusion(Strategy strategy, bool far) {
  final full = Platform.environment['FUSION_REPORT'] == '1';
  final seeds = full ? [1, 2, 3] : [1];
  for (final mode in full ? Pairing.values : [Pairing.damage]) {
    for (final seed in seeds) {
      test(
        'Ghép · ${strategy.name} · ${far ? "61–120" : "4–60"} · ${mode.name} · $seed',
        () {
          final result = measureFusion(
            strategy,
            mode,
            seed,
            far: far,
            overtime: full,
          );
          for (final r in result) {
            expect(r.stuck, isEmpty);
          }
          if (!far && strategy != Strategy.fixed && mode == Pairing.damage) {
            expect(result[1].pairs, greaterThanOrEqualTo(2 * result[1].games));
          }
        },
        timeout: const Timeout(Duration(minutes: 25)),
      );
    }
  }
}
