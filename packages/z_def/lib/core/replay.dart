import 'dart:convert';

import 'config.dart';
import 'command.dart';
import 'game.dart';
import 'evolution.dart';
import 'progress.dart';

/// Bản ghi nằm trong bộ nhớ, gồm cả lúc bỏ qua nghỉ và lệnh giữa hai nhịp.
String record(Game game) => jsonEncode({
  if (!game.legacyRules)
    'rules': game.missions
        ? 17
        : game.doctrines.isNotEmpty
        ? 16
        : game.bossActs
        ? 15
        : game.zoneMachines
        ? 14
        : game.freeFusion
        ? 13
        : game.battleModules
        ? 12
        : 11,
  if (game.missions) 'missions': true,
  if (game.bossActs) 'bossActs': true,
  if (game.doctrines.isNotEmpty)
    'doctrines': [for (final d in game.doctrines) d.name],
  if (game.missions ||
      game.zoneMachines ||
      game.bossActs ||
      game.doctrines.isNotEmpty) ...{
    'zoneMachines': game.zoneMachines,
    'freeFusion': game.freeFusion,
    'battleModules': game.battleModules,
  },
  if (game.freeFusion) ...{
    'addedWaves': game.scenario.addedWaves,
    'M': game.scenario.finalPower,
  },
  if (game.scenario.herdShare > 0) 'herdShare': game.scenario.herdShare,
  if (game.gardenRules) 'weather': game.scenario.weather.name,
  if (game.scenario.layout != MapLayout.straight)
    'map': game.scenario.layout.name,
  if (game.scenario.lanes case final m?) 'lanes': m.toJson(),
  if (game.scenario.eased.isNotEmpty) 'eased': game.scenario.eased,
  if (game.challenge != null) 'challenge': game.challenge!.toJson(),
  'seed': game.seed,
  if (!game.synergies) 'synergies': false,
  'tacticSeed': game.tacticSeed,
  'level': game.level,
  'mutations': game.mutations.map((m) => m.name).toList(),
  'progress': game.progress.encode(legacyReplay: game.legacyRules),
  'loadout': game.loadout.toJson(),
  'ticks': game.tick,
  'commands': [
    for (final c in game.commands)
      [c.tick, c.order.name, c.column, c.argument, c.target],
  ],
});

Game replay(Scenario scenario, String source) {
  final data = jsonDecode(source) as Map<String, dynamic>;
  scenario = scenario.original;
  if ((data['rules'] as int? ?? 0) >= 13 && data['addedWaves'] == 2) {
    scenario = scenario.campaign(
      data['level'] as int,
      power: (data['M'] as num).toDouble(),
    );
  }
  if (data['lanes'] case final Map<String, dynamic> lanes) {
    scenario = scenario.withLanes(LaneMap.read(lanes));
  }
  final game = Game(
    scenario
        .forReplay(
          data['weather'] as String?,
          data['map'] as String?,
          data['herdShare'] as int? ?? 0,
        )
        .withChallenge(
          data['challenge'] == null
              ? null
              : Challenge.read(data['challenge'] as Map<String, dynamic>),
        )
        .ease(((data['eased'] as List?) ?? const []).cast<String>()),
    doctrines: {
      if ((data['rules'] as int? ?? 0) >= 16 && data['doctrines'] is List)
        for (final d in Doctrine.values)
          if ((data['doctrines'] as List).contains(d.name)) d,
    },
    missions: (data['rules'] as int? ?? 0) >= 17 && data['missions'] == true,
    bossActs: (data['rules'] as int? ?? 0) >= 15 && data['bossActs'] == true,
    zoneMachines:
        (data['rules'] as int? ?? 0) >= 14 && data['zoneMachines'] == true,
    freeFusion:
        (data['rules'] as int? ?? 0) >= 13 && data['freeFusion'] != false,
    legacyRules: data['rules'] == null,
    battleModules:
        (data['rules'] as int? ?? 0) >= 12 && data['battleModules'] != false,
    synergies: data['synergies'] != false,
    tacticSeed: data['tacticSeed'] as int?,
    seed: data['seed'] as int,
    level: data['level'] as int? ?? 0,
    mutations: (data['mutations'] as List?)
        ?.cast<String>()
        .map(Mutation.values.byName)
        .toList(),
    progress: Progress.decode(data['progress'] as String?),
    loadout: data['loadout'] == null
        ? null
        : Loadout.fromJson(data['loadout'] as Map<String, dynamic>),
  );
  void advance(int until) {
    while (game.tick < until &&
        game.phase != Phase.prepare &&
        game.phase != Phase.choice &&
        !game.over) {
      game.step();
    }
    if (game.tick != until) throw const FormatException('Sai nhịp');
  }

  for (final command in data['commands'] as List) {
    if (command case [
      int tick,
      String name,
      int column,
      int argument,
      int? target,
    ]) {
      advance(tick);
      // Tháp ghép dùng số ngay sau tháp cuối của bản đã ghi.
      final last = switch (data['rules']) {
        9 => 7,
        10 => 10,
        _ => null,
      };
      final oldFusion = name == 'build' && argument == last;
      if (game.issue(
        Order.values.byName(name),
        column,
        oldFusion ? TowerType.values.length : argument,
        target,
      )) {
        continue;
      }
    }
    throw const FormatException('Lệnh không hợp lệ');
  }
  advance(data['ticks'] as int);
  return game;
}
