// ignore_for_file: avoid_print
// dart run tool/fusion_pairs.dart [gun cannon ...] hoặc [rare].
// Dò ngưỡng vỡ tường, mỗi lượt chỉ thay máu, không đổi lịch hoặc hạt giống.
import 'dart:async';
import 'dart:io';

import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

const levels = [116, 132, 148, 163, 181, 207, 229, 251];
final chapters = Chapter.parse(
  File('assets/chapters.json').readAsStringSync(),
  herds: true,
);
final economy = Scenario.parse(
  File('assets/levels/bai_5.json').readAsStringSync(),
);
final stages = {
  for (final n in levels)
    n: chapters[(chapterOf(n) - 2) % 10].generate(n, economy),
};
const support = [TowerType.gun, TowerType.cannon, TowerType.coil];

bool survives(
  int n,
  int health,
  TowerType base,
  TowerType? other,
  bool rare,
  int seed,
) {
  final s = stages[n]!;
  // Sáu ghế, không rút giới hạn đội hay luật cấm để thử được mọi cặp.
  final arena = Scenario(
    s.waves,
    0,
    s.rewards,
    chapterName: s.chapterName,
    hpPercent: health,
    herdShare: s.herdShare,
    weather: s.weather,
    lanes: s.lanes,
    leader: s.leader,
  ).campaign(n);
  final g = Game(
    arena,
    seed: seed,
    level: n,
    freeFusion: true,
    battleModules: true,
    loadout: Loadout(towers: {...support, base, ?other}, skills: []),
  );
  final p = g.progress;
  for (final t in TowerType.values) {
    p.towers[t] = 10;
    p.ammo[t] = 5;
    p.apex[t] = Apex.of(t).first;
    p.modules[Module.values.firstWhere((m) => m.owner == t).name] = 3;
  }
  if (rare) p.recipes.add(recipeFor(base, other!)!);
  g.energy = 10000;
  void place(int slot, TowerType type) {
    if (!g.build(slot, type)) throw StateError('Ô $slot');
    g.upgrade(slot);
    g.at(slot)!.offline = 0;
    g.upgrade(slot);
    g.at(slot)!.offline = 0;
  }

  // Liên thanh và Cột điện giữ hai cửa sát tường cho cả đội chỉ đánh đất.
  final slots = [
    for (final i in [2, 3, 4, 0, 5, 1]) g.seats[i],
  ];
  g.start();
  for (var i = 0; i < 3; i++) {
    place(slots[i], base);
    if (other != null) {
      place(slots[3], other);
      if (!g.fuse(slots[i], slots[3])) throw StateError('Không ghép được');
      g.at(slots[i])!.offline = 0;
    }
  }
  for (var i = 0; i < 3; i++) {
    place(slots[i + 3], support[i]);
  }
  final watch = BattleWatch(3600);
  while (!g.over) {
    if (g.phase == Phase.choice) g.choose(g.choices.first);
    if (g.phase == Phase.rest) g.start();
    if (watch.stalled(g)) {
      throw TimeoutException(
        'Bài $n, máu $health%, đợt ${g.wave}, tường ${g.wall}, ${g.robots.length} quái',
      );
    }
    g.step();
  }
  return g.wall > 0;
}

double threshold(TowerType base, TowerType? other, {bool rare = false}) {
  var total = 0.0;
  for (final n in levels) {
    final hp = stages[n]!.robotHp;
    int low = 0, high = hp;
    bool wins(int value) => survives(n, value, base, other, rare, 1);
    while (wins(high)) {
      low = high;
      high *= 2;
    }
    for (int i = 0; i < 6 && high - low > 1; i++) {
      final mid = (low + high) ~/ 2;
      if (wins(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    total += low / hp;
  }
  return total / levels.length;
}

void main(List<String> args) {
  for (final base in TowerType.values) {
    final onlyRare = args.contains('rare');
    final picks = args.where((arg) => arg != 'rare');
    if (picks.isNotEmpty && !picks.contains(base.name)) continue;
    final recipes = Fusion.values.where((f) => f.base == base);
    if (onlyRare && recipes.isEmpty) continue;
    final normal = threshold(base, null);
    for (final other in TowerType.values) {
      final f = recipeFor(base, other);
      if (onlyRare && f == null) continue;
      try {
        final pair = threshold(base, other);
        final elite = f == null ? null : threshold(base, other, rare: true);
        print(
          '${base.name} ${other.name} ${pair / normal} ${elite == null ? "" : "${elite / normal} ${elite / pair}"}',
        );
      } on TimeoutException catch (e) {
        // Báo riêng cặp không đo được. Không tính hết giờ là thắng hay thua.
        stderr.writeln('${base.name} ${other.name} · ${e.message}');
        exitCode = 1;
      }
    }
  }
}
