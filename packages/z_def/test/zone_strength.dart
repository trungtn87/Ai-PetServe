// Chạy bằng dart run test/zone_strength.dart, cùng đội và lịch cho sáu phép đo.
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';

import 'helpers.dart';

bool holds(List<List<Spawn>> wave, int zone, int hp, int seed) {
  final game = Game(
    Scenario(wave, 10, const {}, hpPercent: hp).campaign(56),
    seed: seed,
    freeFusion: true,
    machines: zone >= 0,
    level: 56 + 5 * zone,
  )..energy = 5000;
  for (final c in slots) {
    game.build(c, c == 2 || c == 6 ? TowerType.cannon : TowerType.gun);
  }
  game.start();
  while (!game.over) {
    if (!game.fighting) game.start();
    if (game.waveTick % hz == 0) game.machine?.decide();
    game.step();
    if (game.tick > 1800 * hz) throw StateError('Đợt quá dài');
  }
  return game.phase == Phase.won;
}

void main() {
  final totals = List.filled(6, 0);
  for (int seed = 1; seed <= 3; seed++) {
    final templates = loadTemplates();
    final economy = loadChapter().last;
    for (int n = 0; n < 20; n++) {
      final level = 56 + (seed - 1) * 20 + n;
      final wave = templates[(chapterOf(level) - 2) % templates.length]
          .generate(level, economy)
          .waves;
      for (int zone = -1; zone < 5; zone++) {
        int low = 0, high = 200;
        while (high - low > 1) {
          final mid = (low + high) ~/ 2;
          if (holds(wave, zone, mid, seed)) {
            low = mid;
          } else {
            high = mid;
          }
        }
        totals[zone + 1] += low;
      }
    }
    // ignore: avoid_print
    print(
      'Hạt 1–$seed · máu ${totals.map((v) => v / (2000 * seed)).toList()} · tỉ lệ ${totals.map((v) => v / totals.first).toList()}',
    );
  }
}
