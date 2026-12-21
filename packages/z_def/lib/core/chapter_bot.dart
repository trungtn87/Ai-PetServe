import 'dart:math';

import 'config.dart';
import 'catalog.dart';
import 'game.dart';
import 'progress.dart';

/// Dùng cùng lệnh, đồ mang theo và tiến trình như người chơi.
class ChapterBot {
  ChapterBot(this.items, {this.seed = 1});
  final List<Upgrade> items;
  final int seed;

  Game play(
    Scenario level,
    Progress progress,
    Loadout kit, {
    bool novice = false,
  }) {
    if (!kit.allowed(progress, items)) throw ArgumentError('Món chưa mở');
    final game = Game(level, seed: seed, progress: progress, loadout: kit);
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
          // Hai ô ngoài cùng bổ sung tháp cánh đối diện.
          final type = types.length == 4
              ? types[const [0, 1, 2, 3, 1, 0, 0, 1][built]]
              : types[built % types.length];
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
      final available = plan.where((u) => u.cost(p) != null);
      if (available.isEmpty) return purchases;
      final next = available
          .where(
            (u) =>
                (available.first.category != Category.module ||
                    u.category == Category.module) &&
                u.cost(p)! <= p.parts,
          )
          .firstOrNull;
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
    games.sort((a, b) {
      final byWall = b.wall.compareTo(a.wall);
      return byWall == 0 ? a.tick.compareTo(b.tick) : byWall;
    });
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

/// Đo lần đầu bằng tiến trình mới, sau đó chơi lại với cùng một ngân sách
/// để so mọi bộ đủ 4 tháp, mỗi tháp 1 module và 2 kỹ năng.
class ChapterReport {
  ChapterReport(List<Scenario> levels) {
    final bot = ChapterBot(catalog);
    final plan = [
      for (final id in [
        'fire',
        'pierce',
        'gun',
        'cannon',
        'antiAir',
        'wall',
        'battery',
        'twin',
      ])
        catalog.firstWhere((u) => u.id == id && u.category != Category.ammo),
    ];
    attempts = bot.campaign(levels, (n, p) {
      final types = [
        TowerType.gun,
        if (n >= 4) TowerType.antiAir,
        TowerType.cannon,
      ];
      return Loadout(
        towers: types,
        skills: [Skill.strike, if (n >= 3) Skill.repair],
        modules: {
          for (final m in Module.values)
            if (p.modules.containsKey(m.name) && types.contains(m.owner))
              m.owner: m.name,
        },
      );
    }, plan);
    final replay = Progress();
    for (final a in attempts) {
      final g = a.game;
      replay.finish(
        level: a.level,
        earnedStars: g.stars,
        killsReward: g.partsFromKills,
        waves: g.durations.length,
      );
    }
    if (replay.stars.length != 5) return;
    final budget = replay.parts;
    for (final item in catalog) {
      final target = switch (item.category) {
        Category.tower => 6,
        Category.module => 1,
        Category.passive when item.id == Passive.battery.name => 3,
        Category.passive
            when item.id == Passive.wall.name ||
                item.id == Passive.generator.name =>
          2,
        _ => 0,
      };
      while (item.rank(replay) < target) {
        if (!item.buy(replay)) {
          throw StateError('Thiếu linh kiện mua ${item.label}');
        }
      }
    }
    replayCost = budget - replay.parts;
    for (final level in levels) {
      comparisons.add(bot.compare(level, replay, _choices()));
    }
  }

  late final List<Attempt> attempts;
  int replayCost = 0;
  final comparisons = <Comparison>[];

  Iterable<Loadout> _choices() sync* {
    for (final omit in TowerType.values) {
      final four = TowerType.values.where((t) => t != omit).toList();
      for (var mask = 0; mask < 16; mask++) {
        final mods = {
          for (int i = 0; i < 4; i++)
            four[i]: Module.values
                .where((m) => m.owner == four[i])
                .elementAt((mask >> i) & 1)
                .name,
        };
        for (final skip in Skill.values) {
          yield Loadout(
            towers: four,
            skills: Skill.values.where((s) => s != skip),
            modules: mods,
          );
        }
      }
    }
  }

  Iterable<Game> get winners => comparisons.expand((c) => c.winners);
  Set<Module> get modules => {
    for (final g in winners)
      for (final t in g.history)
        if (t.module != null && (t.damage > 0 || t.slowTicks > 0)) t.module!,
  };
  Set<Skill> get skills => {
    for (final g in winners)
      for (final c in g.commands)
        for (final s in Skill.values)
          if (c.order.name == s.name) s,
  };
  Set<TowerType> get towers => comparisons.expand((c) => c.usedTowers).toSet();
  String get table => [
    'Chương 1 · Bot chơi kém',
    'Bài | Lần | Kết quả | Tường | Linh kiện | Sức mua theo kế hoạch | Đã nâng',
    for (final a in attempts) a.row,
    'Chơi lại · 240 bộ mỗi bài · Chi $replayCost linh kiện',
    'Bài | Tốt nhất | Kém nhất | Thời gian từng đợt ×1 (s) | Số bộ đồng hạng đầu',
    for (final (i, c) in comparisons.indexed)
      '${c.row(i + 1)} | ${c.winners.length}',
    'Tháp ${towers.length}/5 · Module ${modules.length}/10 · Kỹ năng ${skills.length}/3 · Chênh lệch đạt ở ${comparisons.where((c) => c.meaningful).length}/5 bài',
  ].join('\n');
}
