import 'battle_log.dart';
import 'config.dart';
import 'game.dart';
import 'game_map.dart';

/// Bản ghi một ván: map + seed + lệnh xây theo đợt.
class Replay {
  const Replay({required this.mapId, required this.seed, required this.builds});

  final String mapId;
  final int seed;
  final List<BuildCommand> builds;

  Map<String, Object?> toJson() => {
        'map': mapId,
        'seed': seed,
        'builds': [for (final b in builds) b.toJson()],
      };

  factory Replay.fromJson(Map<String, Object?> json) => Replay(
        mapId: json['map']! as String,
        seed: (json['seed']! as num).toInt(),
        builds: [
          for (final b in json['builds']! as List)
            BuildCommand.fromJson(b as Map<String, Object?>),
        ],
      );
}

class GameResult {
  const GameResult({
    required this.won,
    required this.coreHp,
    required this.leaks,
    required this.planIds,
    required this.energyLeft,
    required this.ticks,
    required this.builds,
    required this.skipped,
  });

  final bool won;
  final int coreHp;
  final List<LeakEvent> leaks;

  /// Phương án AI đã chọn ở từng đợt đã đánh.
  final List<String> planIds;
  final int energyLeft;
  final int ticks;

  /// Lệnh xây đã thực hiện được.
  final List<BuildCommand> builds;

  /// Lệnh xây bị bỏ qua (ô đã có tháp hoặc thiếu điện).
  final List<BuildCommand> skipped;

  LeakSource? get mainSource => mainLeakSource(leaks);
}

/// Chạy lại ván từ bản ghi. Chạy tới hết [untilWave] (mặc định cả ván).
Game playReplay(GameConfig config, GameMap map, Replay replay, {int? untilWave, bool recordEffects = false}) {
  final game = Game(config: config, map: map, seed: replay.seed, recordEffects: recordEffects);
  final last = untilWave ?? config.waveCount;
  while (!game.isOver && game.wave <= last) {
    for (final b in replay.builds) {
      if (b.wave == game.wave) game.build(b.slotId, b.type);
    }
    game.startWave();
    game.runWave();
  }
  return game;
}

GameResult runReplay(GameConfig config, GameMap map, Replay replay) {
  final game = playReplay(config, map, replay);
  final done = game.commands.map((c) => c.toString()).toSet();
  return GameResult(
    won: game.phase == GamePhase.won,
    coreHp: game.coreHp,
    leaks: List.unmodifiable(game.leaks),
    planIds: [
      for (var i = 0; i < game.plans.length && i < game.wave; i++) game.plans[i].plan.id,
    ],
    energyLeft: game.energy,
    ticks: game.totalTicks,
    builds: List.unmodifiable(game.commands),
    skipped: [
      for (final b in replay.builds)
        if (!done.contains(b.toString()) && b.wave <= game.wave) b,
    ],
  );
}

/// Trạng thái cuối và nhật ký trận theo từng dòng, để so hai lần chạy.
String describeGameState(Game game) => [
      'phase=${game.phase.name}',
      'wave=${game.wave}',
      'hp=${game.coreHp}',
      'energy=${game.energy}',
      'ticks=${game.totalTicks}',
      'kills=${game.kills}',
      'plans=${game.plans.map((p) => p.plan.id).join(',')}',
      ...game.leaks.map((e) => e.toLine()),
    ].join('\n');
