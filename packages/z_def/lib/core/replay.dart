import 'dart:convert';

import 'config.dart';
import 'game.dart';

/// Bản ghi nằm trong bộ nhớ, gồm cả lúc bỏ qua nghỉ và lệnh giữa hai nhịp.
String record(Game game) => jsonEncode({
  'seed': game.seed,
  'ticks': game.tick,
  'commands': [
    for (final c in game.commands)
      [c.tick, c.order.name, c.column, c.argument, c.target],
  ],
});

Game replay(Scenario scenario, String source) {
  final data = jsonDecode(source) as Map<String, dynamic>;
  final game = Game(scenario, seed: data['seed'] as int);
  void advance(int until) {
    while (game.tick < until && game.phase != Phase.prepare && !game.over) {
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
      if (game.issue(Order.values.byName(name), column, argument, target)) {
        continue;
      }
    }
    throw const FormatException('Lệnh không hợp lệ');
  }
  advance(data['ticks'] as int);
  return game;
}
