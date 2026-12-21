import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

void main() {
  test('Kiểm bộ đo bằng dữ liệu giả, tách khỏi số đo Chương 1', () {
    const gun = Upgrade(Category.tower, 'gun', 'Súng máy', cap: 10);
    const cannon = Upgrade(Category.tower, 'cannon', 'Pháo', cap: 10);
    final bot = ChapterBot([gun, cannon]);
    final gunKit = Loadout(towers: [TowerType.gun], skills: []);
    final cannonKit = Loadout(towers: [TowerType.cannon], skills: []);
    const level = Scenario(
      [
        [(tick: 40 * hz, column: 2, type: RobotType.flying)],
      ],
      10,
      {RobotType.flying: 1},
      parts: {RobotType.flying: 1},
    );
    final runs = bot.campaign([level], (_, p) => gunKit, [gun]);
    expect(runs.single.game.phase, Phase.won);
    expect(runs.single.reward, 232);
    expect(runs.single.purchases, 4);
    expect(runs.single.affordable, 4);
    final failed = bot.campaign([level, level], (_, p) => cannonKit, [cannon]);
    expect(failed, hasLength(5));
    expect(failed.last.level, 1);
    final comparison = bot.compare(level, Progress(), [gunKit, cannonKit]);
    expect(comparison.meaningful, isTrue);
    expect(comparison.usedTowers, {TowerType.gun});
    expect(comparison.elapsed, comparison.best.durations);
    expect(comparison.paced, isTrue);
  });
}
