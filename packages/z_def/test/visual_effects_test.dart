import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

void main() {
  test('Vẽ trận đông quái không đổi kết quả hoặc chuỗi lệnh', () {
    final scenario = Scenario(
      List.filled(4, [
        for (int i = 0; i < 90; i++)
          (tick: i % 5, column: 2, type: RobotType.heavy),
      ]),
      1,
      loadScenario().rewards,
    );
    final game = Game(
      scenario,
      seed: 17,
      effects: true,
      loadout: Loadout(towers: [TowerType.coil], skills: []),
    );
    game.build(2, TowerType.coil);
    game.start();
    int peak = 0;
    while (game.fighting && game.tick < 2000) {
      game.step();
      if (game.shots.length > peak) peak = game.shots.length;
      expect(game.numbers.length, lessThanOrEqualTo(24));
      expect(game.traces.length, lessThanOrEqualTo(24));
    }
    expect(peak, 48);
    final other = replay(scenario, record(game));
    expect(
      [other.wall, other.energy, other.matchStats.toJson()],
      [game.wall, game.energy, game.matchStats.toJson()],
    );
  });
  test('Ẩn số vẫn vẽ đòn đánh và chớp trắng', () {
    final game = Game(
      singleSoldierWaves(),
      seed: 1,
      effects: true,
      progress: Progress()..showDamage = false,
    );
    game.build(2, TowerType.gun);
    game.start();
    while (game.shots.isEmpty && game.tick < 500) {
      game.step();
    }
    expect(game.shots, isNotEmpty);
    final target = game.robots.first;
    expect(target.flashUntil, game.tick + 3);
    expect(game.numbers, isEmpty);
  });
}
