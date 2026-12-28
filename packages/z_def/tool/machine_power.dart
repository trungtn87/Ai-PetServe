// ignore_for_file: avoid_print
// dart run tool/machine_power.dart [seed] [first] [count]
// Cùng 60 lịch, sáu ghế, bộ tháp và thời tiết cho cả sáu lần dò.
// Đổi số chương để chọn máy, tắt thay loài theo khu để giữ nguyên đối thủ.
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'fusion_pairs.dart' show chapters, economy;

const team = [
  TowerType.gun,
  TowerType.coil,
  TowerType.beam,
  TowerType.cannon,
  TowerType.gun,
  TowerType.cannon,
];

double threshold(Scenario s, int seed, int zone) {
  final level = 56 + 5 * (zone < 0 ? 0 : zone);
  bool survives(int hp) {
    final arena = Scenario(
      s.waves,
      0,
      s.rewards,
      chapterName: s.chapterName,
      hpPercent: hp,
      weather: s.weather,
      lanes: s.lanes,
      leader: s.leader,
    ).campaign(level);
    final g = Game(
      arena,
      seed: seed,
      level: level,
      zoneMachines: zone >= 0,
      freeFusion: true,
      battleModules: true,
      loadout: Loadout(towers: team.toSet(), skills: []),
    )..energy = 10000;
    final p = g.progress;
    for (final t in team) {
      p.towers[t] = 10;
      p.ammo[t] = 5;
      p.apex[t] = Apex.of(t).first;
      p.modules[Module.values.firstWhere((m) => m.owner == t).name] = 3;
    }
    g.start();
    for (final (i, t) in team.indexed) {
      final slot = g.seats[i];
      if (!g.build(slot, t)) throw StateError('Ô $slot');
      for (int j = 0; j < 2; j++) {
        if (!g.upgrade(slot)) throw StateError('Nâng $slot');
        g.at(slot)!.offline = 0;
      }
    }
    final watch = BattleWatch(3600);
    while (!g.over) {
      if (watch.stalled(g)) throw StateError('Kẹt ở $hp');
      if (g.phase == Phase.rest) g.start();
      if (g.phase == Phase.choice) g.choose(g.choices.first);
      if (g.waveTick % hz == 0) g.useMachine();
      g.step();
    }
    return g.wall > 0;
  }

  int low = 0, high = s.robotHp;
  while (survives(high)) {
    low = high;
    high *= 2;
  }
  for (int i = 0; i < 6 && high > low + 1; i++) {
    final mid = (low + high) ~/ 2;
    if (survives(mid)) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return low / s.robotHp;
}

void main(List<String> args) {
  final seed = args.isEmpty ? 1 : int.parse(args.first);
  final first = args.length > 1 ? int.parse(args[1]) : 0;
  final count = args.length > 2 ? int.parse(args[2]) : 60;
  final totals = List.filled(6, 0.0);
  for (int i = first; i < first + count; i++) {
    final n = 56 + 4 * i + ((i * 4 + 1) % 5 == 0 ? 1 : 0);
    final s = chapters[(chapterOf(n) - 2) % 10].generate(n, economy);
    final row = [for (int z = -1; z < 5; z++) threshold(s, seed, z)];
    print('$seed $n ${row.join(" ")}');
    for (int j = 0; j < 6; j++) {
      totals[j] += row[j];
    }
  }
  for (final (i, total) in totals.indexed) {
    print(
      '${i == 0 ? "Tắt" : ZoneMachine.values[i - 1].label} · ${total / count} · ×${total / totals.first}',
    );
  }
}
