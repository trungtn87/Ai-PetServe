import 'catalog.dart';
import 'chapter_bot.dart';
import 'config.dart';
import 'evolution.dart';
import 'game.dart';
import 'progress.dart';

typedef Duel = ({Mutation mutation, double loss, Game counter});
typedef Adaptation = ({int level, int tries, Game fixed, Game adapted});

/// Tách hiệu suất của một tháp khỏi sao và số máu tường của cả bộ.
double _capacity(Mutation mutation, bool enabled, int seed) {
  final tower = switch (mutation) {
    Mutation.resist => TowerType.ice,
    Mutation.divide => TowerType.antiAir,
    Mutation.scatter => TowerType.cannon,
    _ => TowerType.gun,
  };
  const size = 12;
  final type = tower == TowerType.antiAir
      ? RobotType.flying
      : RobotType.soldier;
  final wave = List<Spawn>.filled(size, (tick: 0, column: 2, type: type));
  final progress = Progress();
  if (tower == TowerType.antiAir) {
    progress.stars.addAll({1: 3, 2: 3, 3: 3});
    progress.towers[tower] = 6;
  }
  if (tower == TowerType.ice) progress.stars[1] = 3;
  final game = Game(
    Scenario([wave], 0, {}, hpPercent: 120),
    seed: seed,
    mutations: [if (enabled) mutation],
    progress: progress,
    loadout: Loadout(towers: [tower], skills: []),
  );
  game.build(2, tower);
  game.start();
  final t = game.towers.single;
  var shots = 0;
  while (!game.over && game.tick < 60 * hz) {
    game.step();
    if (tower == TowerType.ice && game.tick == 17 * hz) {
      // Khoảng cách Băng giữ lại trước khi có robot tới tường.
      return game.robots.fold<double>(
        0,
        (d, r) => d + (game.tick - r.born) * type.speedTenths * 5 - r.distance,
      );
    }
    if (t.reload == t.period - 1 && tower != TowerType.ice) {
      shots++;
      // Sát thương loạt Pháo đầu tiên vào cụm.
      if (mutation == Mutation.scatter) return t.damage.toDouble();
    }
    // Cánh bị bỏ trống có thể không bao giờ vào tầm.
    if (mutation == Mutation.flank && (game.over || game.tick == 32 * hz)) {
      return t.damage.toDouble();
    }
  }
  if (game.phase != Phase.won || shots == 0) {
    throw StateError('Không dọn được nhóm thử');
  }
  return size / shots;
}

class EvolutionReport {
  final progress = Progress();
  final runs = <Adaptation>[];
  final duels = <Duel>[];
  final bot = ChapterBot(catalog);

  EvolutionReport(List<Scenario> levels) {
    final fixed = Loadout(
      towers: [TowerType.gun, TowerType.cannon],
      skills: [Skill.strike],
    );
    for (var n = 1; n <= 5; n++) {
      for (var i = 1; i <= 5; i++) {
        final active = progress.evolution.at(n);
        final kit = n == 1 ? fixed : _kit(n, active);
        final g = bot.play(
          levels[n - 1],
          progress,
          kit,
          novice: true,
          number: n,
        );
        if (g.stars > 0) {
          // Cùng seed, số dư, cấp, biến đổi và tốc độ ra lệnh.
          final other = bot.play(
            levels[n - 1],
            progress,
            fixed,
            novice: true,
            number: n,
          );
          runs.add((level: n, tries: i, fixed: other, adapted: g));
        }
        progress.finish(
          level: n,
          earnedStars: g.stars,
          killsReward: g.partsFromKills,
          waves: g.durations.length,
          stats: g.matchStats,
          day: DateTime(2026, 12, 22),
        );
        _shop();
        if (g.stars > 0) break;
        if (i == 5) return;
      }
    }
    // Lần lượt thử từng biến đổi riêng trên bài 5 với chính ngân sách vừa kiếm.
    for (final m in Mutation.values) {
      var base = 0.0, changed = 0.0;
      for (var seed = 1; seed <= 20; seed++) {
        base += _capacity(m, false, seed);
        changed += _capacity(m, true, seed);
      }
      if (!m.canCounter(progress)) {
        throw StateError('Thiếu cách trị ${m.label}');
      }
      final counter = bot.play(
        levels.last,
        progress,
        _kit(5, [m]),
        mutations: [m],
        coverFlank: m == Mutation.flank,
        upgrades: true,
      );
      duels.add((
        mutation: m,
        loss: 100 * (1 - changed / base),
        counter: counter,
      ));
    }
  }

  void _shop() {
    // Sau khi thắng trùm, dành thưởng mở hai module trị biến đổi
    // trước khi tiêu phần còn lại vào các cấp bị động.
    for (final id in [
      if (progress.stars.containsKey(5)) ...['cluster', 'chain'],
      'pierce',
      'gun',
      'fire',
      'twin',
      'cannon',
      'antiAir',
      'battery',
      'wall',
      'generator',
      'turret',
    ]) {
      final u = catalog.singleWhere(
        (u) => u.id == id && u.category != Category.ammo,
      );
      final target = u.category == Category.module ? 1 : 7;
      while (u.rank(progress) < target && u.buy(progress)) {}
    }
  }

  Loadout _kit(int n, List<Mutation> active) {
    final spreadOnly =
        active.length == 1 && active.single == Mutation.scatter && n < 4;
    final choices = [
      active.contains(Mutation.shield) ? Module.chain : Module.pierce,
      if (!spreadOnly)
        active.contains(Mutation.divide) ? Module.cluster : Module.fire,
      Module.twin,
    ];
    return Loadout(
      towers: [
        TowerType.gun,
        if (n >= 4) TowerType.antiAir,
        if (!spreadOnly) TowerType.cannon,
      ],
      skills: [Skill.strike, if (n >= 3) Skill.repair],
      modules: {
        for (final m in choices)
          if (progress.modules.containsKey(m.name)) m.owner: m.name,
      },
    );
  }

  int get gaps => runs
      .where(
        (r) =>
            r.adapted.progress.evolution.history.length >= 2 &&
            (r.adapted.stars > r.fixed.stars ||
                (r.adapted.wall - r.fixed.wall) * 5 >= r.adapted.maxWall),
      )
      .length;

  // Nhãn cố định để đối chiếu báo cáo với CI 2.0.0.
  static String mutationLabel(Mutation m) => switch (m) {
    Mutation.armor => 'Giáp +3',
    Mutation.shield => 'Khiên 60',
    Mutation.resist => 'Miễn chậm 50%',
    Mutation.divide => 'Chia đôi khi chết',
    Mutation.scatter => 'Tản hàng',
    Mutation.flank => 'Dồn vào cánh yếu',
  };

  String get table => [
    'Bài | Biến đổi | Lượt thắng bot kém | Giữ đồ | Đổi đồ | Tường tối đa',
    for (final r in runs)
      '${r.level} | ${r.adapted.progress.evolution.at(r.level).map(mutationLabel).join(" + ")} | ${r.tries} | ${r.fixed.stars}★ ${r.fixed.wall} | ${r.adapted.stars}★ ${r.adapted.wall} | ${r.adapted.maxWall}',
    'Sau hai lần tiến hóa có $gaps bài chênh từ 1 sao hoặc 20% tường',
    'Biến đổi | Số lần | Hiệu suất giảm | Cách trị trên bài 5',
    for (final d in duels)
      '${mutationLabel(d.mutation)} | ${progress.evolution.history.where((e) => e.mutation == d.mutation).length} | ${d.loss.toStringAsFixed(2)}% | ${d.counter.stars}★ ${d.counter.wall}/${d.counter.maxWall}',
  ].join('\n');
}
