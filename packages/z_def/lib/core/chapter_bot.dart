import 'dart:math';

import 'config.dart';
import 'command.dart';
import 'evolution.dart';
import 'catalog.dart';
import 'game.dart';
import 'progress.dart';

/// Đội chỉ đánh đất có thể phải dùng nhiều lượt Không kích mới hạ xong
/// quái bay. Sau ngân sách ban đầu, chỉ tiếp tục khi trận còn tiến triển.
class BattleWatch {
  BattleWatch(int seconds) : _deadline = seconds * hz;
  int _deadline, _wave = 0, _kills = 0, _hp = 0;

  bool stalled(Game game) {
    if (game.tick <= _deadline) return false;
    if (!game.freeFusion || game.tick > 3 * 3600 * hz) return true;
    final hp = game.robots.fold<int>(0, (sum, r) => sum + r.hp);
    final stuck = game.wave == _wave && game.killed == _kills && hp >= _hp;
    _wave = game.wave;
    _kills = game.killed;
    _hp = hp;
    _deadline += 300 * hz;
    return stuck;
  }
}

/// Dùng cùng lệnh, đồ mang theo và tiến trình như người chơi.
class ChapterBot {
  ChapterBot(this.items, {this.seed = 1, this.legacyRules = false});
  final bool legacyRules;
  final List<Upgrade> items;
  int seed;
  bool freeFusion = false;
  bool missions = true, focusMission = true;
  bool zoneMachines = false;
  Set<Doctrine>? doctrines;
  bool bossActs = true, focusBoss = true;
  bool immediateMachine = false;
  bool battleModules = false;
  void Function(Game)? onDecision;

  Game play(
    Scenario level,
    Progress progress,
    Loadout kit, {
    bool novice = false,
    bool upgrades = false,
    void Function(Game)? onTick,
    int number = 0,
    bool coverFlank = false,
    int? tacticSeed,
    int? tickLimit,
    Tactic? preferred,
    List<TowerType>? formation,
    int? fusionIndex,
    bool? podsFirst,
    bool skipRest = true,
    List<Mutation>? mutations,
  }) {
    if (!kit.allowed(progress, items, level.limit)) {
      throw ArgumentError('Món chưa mở');
    }
    if (battleModules) {
      kit = Loadout(
        towers: kit.towers,
        fusion: freeFusion ? null : kit.fusion,
        skills: kit.skills,
        modules: progress.defaultsFor(kit.towers),
      );
    }
    final game = Game(
      level,
      seed: seed,
      legacyRules: legacyRules,
      battleModules: battleModules,
      freeFusion: freeFusion,
      // Các bảng cũ trước ghép tự do không có hai đợt thêm.
      missions: missions && freeFusion,
      zoneMachines: zoneMachines,
      doctrines: doctrines ?? progress.command.doctrines,
      bossActs: zoneMachines && bossActs && level.boss,
      tacticSeed: tacticSeed,
      progress: progress,
      loadout: kit,
      level: number,
      mutations: mutations,
    );
    final missionOrders = focusMission && game.mission != null
        ? MissionOrders()
        : null;
    final orders = game.bossActs && focusBoss ? BossOrders() : null;
    level = game.scenario;
    final buildOrder = level.lanes != null
        ? [...game.positions]
        : [
            2,
            6,
            3,
            5,
            if (game.positions.contains(1)) 1,
            if (game.positions.contains(7)) 7,
            ...game.positions.where((s) => slotRow(s) == 13),
          ];
    final types = kit.towers.toList();
    final watch = BattleWatch(level.waves.length * 300);
    var built = 0;
    while (!game.over) {
      if (tickLimit != null && game.tick >= tickLimit) break;
      if (watch.stalled(game)) {
        throw StateError(
          'Không kết thúc được trận $number · hạt $seed · đợt ${game.wave} · tường ${game.wall} · giận ${game.rage} · ${game.towers.map((t) => t.label).toList()} · ${game.robots.take(6).map((r) => (r.type, r.hp, r.distance, r.submerged, r.frozen, r.bound)).toList()}',
        );
      }
      if (game.phase == Phase.choice) {
        game.choose(
          [
            ?preferred,
            Tactic.energy,
            Tactic.power,
            Tactic.discharge,
            Tactic.refresh,
            Tactic.scout,
            Tactic.focus,
            Tactic.barrier,
            Tactic.mend,
          ].firstWhere(game.choices.contains),
        );
      }
      if (!skipRest && game.phase == Phase.rest) {
        game.step();
        onTick?.call(game);
        continue;
      }
      if (!game.fighting || game.waveTick % ((novice ? 4 : 1) * hz) == 0) {
        if (coverFlank && game.phase == Phase.rest && game.freeMove) {
          // Đổi cánh cho Súng máy và Phòng không khi nghỉ.
          game.move(2, 6);
        }
        while (built < buildOrder.length) {
          // Hai ô ngoài cùng bổ sung tháp cánh đối diện.
          final type = formation != null
              ? formation[built]
              : types.length == 4
              ? types[const [0, 1, 2, 3, 1, 0, 0, 1][built]]
              : types[built % types.length];
          final slot = buildOrder[built];
          if (!freeFusion && fusionIndex == built) {
            if (!game.buildFusion(slot)) break;
          } else if (!game.build(slot, type)) {
            break;
          }
          if (!novice && type == TowerType.gun) game.aim(slot, Priority.danger);
          built++;
          if (novice) break;
        }
        if (!game.fighting) game.start();
        if (game.mother case final m? when podsFirst != null) {
          for (final t in game.towers) {
            final targets = [if (podsFirst) ...m.pods, m.core];
            final r = targets.where((r) => r.hp > 0 && t.covers(r)).firstOrNull;
            if (r != null && t.focus != r.id) {
              game.aim(t.slot, Priority.focus, r.id);
            }
          }
        }
        orders?.think(game);
        missionOrders?.think(game);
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
        if (upgrades && built == buildOrder.length) {
          // Nâng đều lên cấp 2 rồi hoàn thành từng tháp theo thứ tự đặt.
          for (final rank in [1, 2]) {
            for (final t in game.towers) {
              if (t.battleLevel == rank && game.upgrade(t.slot) && novice) {
                break;
              }
            }
          }
        }
        if (!immediateMachine) game.useMachine();
        onDecision?.call(game);
        if (!novice && game.tick > level.waves.length * hz * 150) _cover(game);
        final saving = upgrades && game.surgeOpen && game.surgePick != null;
        if (saving) game.surge(game.surgePick!.slot);
        if (!novice &&
            built == buildOrder.length &&
            // Đợt cuối để dành cho Siêu tháp trước.
            !(saving && game.surgeOpen) &&
            (!upgrades ||
                game.towers.every((t) => t.battleLevel == 3) ||
                game.energy >= 150)) {
          for (final t in game.towers) {
            if (!game.fighting || game.energy < game.overloadPrice) break;
            if (t.cooldown == 0 && game.robots.any(t.covers)) {
              game.overload(t.slot);
            }
          }
        }
      }
      // Đối chứng bấm ngay khi nút sáng, kể cả giữa hai lần bot nghĩ.
      if (immediateMachine && game.machine?.ready == true) {
        game.activateMachine();
      }
      if (game.fighting) {
        game.step();
        onTick?.call(game);
      }
    }
    return game;
  }

  /// Trận kéo quá lâu, trung bình 2 phút rưỡi mỗi đợt, vì còn con đánh tường
  /// ở chỗ không tháp nào với tới: bán tháp gần đó, xây tháp với tới, như
  /// người chơi vẫn làm.
  void _cover(Game game) {
    for (final r in game.robots) {
      if (r.hp <= 0 || r.row < 13 || r.submerged) continue;
      if (game.towers.any((t) => t.type.damage > 0 && t.covers(r))) continue;
      final near = [...game.positions]
        ..sort(
          (a, b) => (slotColumn(a) - r.column).abs().compareTo(
            (slotColumn(b) - r.column).abs(),
          ),
        );
      for (final slot in near) {
        for (final type in game.loadout.towers) {
          if (type.damage == 0 || !game.preview(slot, type).covers(r)) continue;
          game.sell(slot);
          if (game.build(slot, type)) return;
        }
      }
      return;
    }
  }

  // Mua theo thứ tự ưu tiên đã định. Không cấp thêm linh kiện khi thua.
  int spend(Progress p, List<Upgrade> plan) {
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
    Loadout Function(int, Progress) pick, {
    bool upgrades = false,
    required bool novice,
    required int Function(int, Progress) upgrade,
  }) {
    final limit = novice ? 5 : 1;
    final p = Progress();
    final attempts = <Attempt>[];
    for (var level = 1; level <= levels.length; level++) {
      for (var i = 1; i <= limit; i++) {
        final game = play(
          levels[level - 1],
          p,
          pick(level, p),
          novice: novice,
          upgrades: upgrades,
          number: level,
        );
        final result = p.finish(
          level: level,
          earnedStars: game.stars,
          killsReward: game.partsFromKills,
          waves: game.durations.length,
        );
        final won = game.phase == Phase.won;
        final hasNextGame = won ? level < levels.length : i < limit;
        final purchases = hasNextGame ? upgrade(level, p) : 0;
        attempts.add(Attempt(level, i, game, result.parts, purchases));
        if (won) break;
        if (i == limit) return attempts;
      }
    }
    return attempts;
  }

  Comparison compare(Scenario level, Progress p, Iterable<Loadout> kits) {
    final games = [for (final kit in kits) play(level, p, kit)];
    if (games.length < 2) throw ArgumentError('Cần ít nhất hai cách mang theo');
    games.sort((a, b) {
      if (a.phase != b.phase) return a.phase == Phase.won ? -1 : 1;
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
    this.purchases,
  );
  final int level, attempt, reward, purchases;
  final Game game;
  String get row =>
      '$level | ${game.scenario.hpPercent}% | $attempt | ${game.phase.name} | ${game.wall}/${game.maxWall} | ${game.stars} | $reward | $purchases';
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
  ChapterReport(
    List<Scenario> levels, {
    this.legacyRules = false,
    bool compare = true,
    bool battleModules = false,
    bool upgrades = false,
  }) {
    final bot = ChapterBot(catalog, legacyRules: legacyRules)
      ..battleModules = battleModules;
    final plan = [
      for (final id in [
        'battery',
        'wall',
        'gun',
        'antiAir',
        'twin',
        'pierce',
        'cannon',
      ])
        catalog.firstWhere((u) => u.id == id && u.category != Category.ammo),
    ];
    attempts = bot.campaign(
      levels,
      (n, p) => _kit(n, p, novice: true),
      novice: true,
      upgrades: upgrades,
      upgrade: (_, p) => bot.spend(p, plan),
    );
    experts = bot.campaign(
      levels,
      (n, p) => _kit(n, p, novice: false),
      novice: false,
      upgrades: upgrades,
      upgrade: _standard,
    );
    if (!compare) return;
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
    for (final item in catalog.where((u) => u.unlocked(replay))) {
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

  static Loadout _kit(int n, Progress p, {required bool novice}) {
    final types = n < 4
        ? [TowerType.gun, TowerType.cannon]
        : novice
        ? [TowerType.gun, TowerType.antiAir, TowerType.cannon]
        : [TowerType.cannon, TowerType.gun, TowerType.antiAir];
    return Loadout(
      towers: types,
      skills: [Skill.strike, if (n >= 3) Skill.repair],
      modules: {
        for (final m in Module.values)
          if (p.modules.containsKey(m.name) && types.contains(m.owner))
            m.owner: m.name,
      },
    );
  }

  // Cấp mục tiêu sau từng bài, mua bằng đúng số dư trên tiến trình mới.
  // Bot giỏi chốt trước kế hoạch, không thử các bộ rồi chọn ván thắng.
  final bool legacyRules;
  int _standard(int level, Progress p) {
    const targets = [
      {'gun': 4, 'cannon': 3},
      {'pierce': 1, 'gun': 5, 'cannon': 4},
      {'antiAir': 4, 'twin': 1, 'battery': 2, 'wall': 2, 'generator': 2},
      {'gun': 6, 'cannon': 5, 'antiAir': 5, 'wall': 4},
    ];
    var count = 0;
    for (final e in targets[level - 1].entries) {
      if (!legacyRules && level == 3 && e.key == 'generator' && p.parts < 72) {
        if (catalog.firstWhere((u) => u.id == e.key).buy(p)) count++;
        continue;
      }
      final u = catalog.singleWhere(
        (u) => u.id == e.key && u.category != Category.ammo,
      );
      while (u.rank(p) < e.value) {
        if (!u.buy(p)) {
          throw StateError('Không mua được ${u.label} sau bài $level');
        }
        count++;
      }
    }
    return count;
  }

  late final List<Attempt> attempts, experts;
  Iterable<Attempt> get firstLosses => attempts.where(
    (a) => a.level >= 2 && a.attempt == 1 && a.game.phase == Phase.lost,
  );
  int replayCost = 0;
  final comparisons = <Comparison>[];

  Iterable<Loadout> _choices() sync* {
    final open = TowerType.values.where((t) => towerUnlock[t]! <= 5);
    for (final omit in open) {
      final four = open.where((t) => t != omit).toList();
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
  static const header =
      'Bài | Máu robot | Lần | Kết quả | Tường | Sao | Linh kiện | Đã nâng';
  String get table => [
    'Chương 1 · Bot chơi kém',
    header,
    for (final a in attempts) a.row,
    'Thua lần đầu ở bài ${firstLosses.map((a) => a.level).join(", ")}',
    'Chương 1 · Bot giỏi · Nâng cấp chuẩn',
    header,
    for (final a in experts) a.row,
    'Chơi lại · 240 bộ mỗi bài · Chi $replayCost linh kiện',
    'Bài | Tốt nhất | Kém nhất | Thời gian từng đợt ×1 (s) | Số bộ đồng hạng đầu',
    for (final (i, c) in comparisons.indexed)
      '${c.row(i + 1)} | ${c.winners.length}',
    'Tháp ${towers.length}/5 · Module ${modules.length}/10 · Kỹ năng ${skills.length}/3 · Chênh lệch đạt ở ${comparisons.where((c) => c.meaningful).length}/5 bài',
  ].join('\n');
}
