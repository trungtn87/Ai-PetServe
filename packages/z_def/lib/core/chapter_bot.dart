import 'dart:math';

import 'config.dart';
import 'game.dart';
import 'progress.dart';

/// Dùng cùng lệnh, đồ mang theo và tiến trình như người chơi.
class ChapterBot {
  ChapterBot(this.items, {this.seed = 1, this.rules = const CombatRules()});
  final List<Upgrade> items;
  final int seed;
  final CombatRules rules;

  Game play(
    Scenario level,
    Progress progress,
    Loadout kit, {
    bool novice = false,
  }) {
    if (!kit.allowed(progress, items)) throw ArgumentError('Món chưa mở');
    final game = Game(
      level,
      rules: rules,
      seed: seed,
      progress: progress,
      loadout: kit,
    );
    final buildOrder = [
      2,
      6,
      3,
      5,
      1,
      7,
      ...game.positions.where((s) => slotRow(s) == 13),
    ];
    final types = kit.towers.toList();
    var built = 0;
    while (!game.over) {
      if (game.tick > level.waves.length * hz * 300) {
        throw StateError('Không kết thúc được trận');
      }
      if (!game.fighting || game.waveTick % ((novice ? 4 : 1) * hz) == 0) {
        while (built < buildOrder.length) {
          final type = types[built % types.length];
          final slot = buildOrder[built];
          if (!game.build(slot, type)) break;
          if (!novice && type == TowerType.gun) game.aim(slot, Priority.danger);
          built++;
          if (novice) break;
        }
        if (!game.fighting) game.start();
        if (kit.skills.contains(Skill.repair) && game.wall < game.maxWall) {
          game.cast(Skill.repair);
        }
        if (kit.skills.contains(Skill.emp) &&
            game.robots.any((r) => r.row >= 10)) {
          game.cast(Skill.emp);
        }
        if (kit.skills.contains(Skill.strike) && game.airCooldown == 0) {
          final scores = List.filled(wallRow, 0);
          for (final robot in game.robots) {
            scores[robot.row] += min(robot.hp, 80);
          }
          final best = scores.reduce(max);
          if (best >= 160 || scores[13] > 0) game.strike(scores.indexOf(best));
        }
        if (!novice && built == buildOrder.length) {
          for (final t in game.towers) {
            if (!game.fighting || game.energy < overloadCost) break;
            if (t.cooldown == 0 && game.robots.any(t.covers)) {
              game.overload(t.slot);
            }
          }
        }
      }
      if (game.fighting) game.step();
    }
    return game;
  }

  // Mua theo thứ tự ưu tiên đã định. Không cấp thêm linh kiện khi thua.
  int _spend(Progress p, List<Upgrade> plan) {
    var purchases = 0;
    while (true) {
      final next = plan.where((u) => u.cost(p) != null).firstOrNull;
      if (next == null || !next.buy(p)) return purchases;
      purchases++;
    }
  }

  List<Attempt> campaign(
    List<Scenario> levels,
    Loadout Function(int, Progress) pick,
    List<Upgrade> plan,
  ) {
    final p = Progress();
    final attempts = <Attempt>[];
    for (var level = 1; level <= levels.length; level++) {
      for (var i = 1; i <= 5; i++) {
        final game = play(levels[level - 1], p, pick(level, p), novice: true);
        final result = p.finish(
          level: level,
          earnedStars: game.stars,
          killsReward: game.partsFromKills,
          waves: game.durations.length,
        );
        // Đo sức mua của riêng trận vừa qua, loại linh kiện còn từ trận trước.
        final budget = Progress.decode(p.encode())..parts = result.parts;
        final affordable = _spend(budget, plan);
        final purchases = _spend(p, plan);
        attempts.add(
          Attempt(level, i, game, result.parts, affordable, purchases),
        );
        if (game.phase == Phase.won) break;
        if (i == 5) return attempts;
      }
    }
    return attempts;
  }

  Comparison compare(Scenario level, Progress p, Iterable<Loadout> kits) {
    final games = [for (final kit in kits) play(level, p, kit)];
    if (games.length < 2) throw ArgumentError('Cần ít nhất hai cách mang theo');
    games.sort((a, b) => b.wall.compareTo(a.wall));
    return Comparison(games);
  }
}

class Attempt {
  const Attempt(
    this.level,
    this.attempt,
    this.game,
    this.reward,
    this.affordable,
    this.purchases,
  );
  final int level, attempt, reward, affordable, purchases;
  final Game game;
  String get row =>
      '$level | $attempt | ${game.phase.name} | ${game.wall} | $reward | $affordable | $purchases';
}

class Comparison {
  Comparison(this.ranked);
  final List<Game> ranked;
  Game get best => ranked.first;
  Game get worst => ranked.last;
  bool get meaningful =>
      best.stars > worst.stars || (best.wall - worst.wall) * 4 >= best.maxWall;

  // Tính cả các phương án đồng hạng. Không tính tháp chưa bắn hay làm chậm.
  Iterable<Game> get winners =>
      ranked.where((g) => g.phase == Phase.won && g.wall == best.wall);
  Set<TowerType> get usedTowers => {
    for (final g in winners)
      for (final t in g.history)
        if (t.damage > 0 || t.slowTicks > 0) t.type,
  };

  List<int> get elapsed {
    final starts = [
      for (final c in best.commands)
        if (c.order == Order.start) c.tick,
      best.tick,
    ];
    return [for (var i = 1; i < starts.length; i++) starts[i] - starts[i - 1]];
  }

  bool get paced =>
      best.phase == Phase.won &&
      elapsed.length == best.scenario.waves.length &&
      elapsed.every((d) => d >= 40 * hz && d <= 70 * hz);
  String row(int level) =>
      '$level | ${best.stars}★ ${best.wall} | ${worst.stars}★ ${worst.wall} | ${elapsed.map((d) => (d / hz).toStringAsFixed(1)).join(" / ")}';
}
