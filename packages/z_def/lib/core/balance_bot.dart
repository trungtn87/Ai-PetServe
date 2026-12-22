import 'dart:math';

import 'config.dart';
import 'game.dart';
import 'rng.dart';

class Run {
  Run(this.game, this.excess);
  final Game game;
  final int excess;

  String row(String name) =>
      '$name | ${game.phase.name} | ${game.wall} | ${(excess / hz).toStringAsFixed(1)} | ${game.durations.map((d) => (d / hz).toStringAsFixed(1)).join(" / ")}';
}

class BalanceBot {
  BalanceBot(this.scenario, {this.seed = 1});
  final Scenario scenario;
  final int seed;

  // Lấp dần sáu ô, tập trung Pháo ở cánh chịu đợt Giáp nặng kế tiếp.
  static const trialTowers = [TowerType.gun, TowerType.cannon, TowerType.ice];
  static const swaps = [(2, 3), (6, 5), (2, 3)];
  static const plan = [
    (1, TowerType.cannon),
    (7, TowerType.cannon),
    (6, TowerType.gun),
    (2, TowerType.cannon),
    (3, TowerType.cannon),
    (5, TowerType.ice),
  ];

  Run play({bool overload = true, bool tactics = true, SeededRng? random}) {
    final game = Game(scenario, seed: seed);
    final order = List.of(plan);
    if (random != null) {
      final cells = List.of(slots);
      random.shuffle(cells);
      for (var i = 0; i < cells.length; i++) {
        order[i] = (cells[i], trialTowers[random.nextInt(trialTowers.length)]);
      }
    }
    var built = 0, excess = 0, longest = 0;
    while (!game.over) {
      if (game.tick > hz * 600) throw StateError('Ván quá dài');
      if (game.phase == Phase.choice) game.choose(game.choices.first);
      if (!game.fighting || game.waveTick % hz == 0) {
        while (built < order.length &&
            game.build(order[built].$1, order[built].$2)) {
          built++;
        }
        if (!game.fighting) {
          if (tactics && random == null && game.wave > 0) {
            final (from, to) = swaps[game.wave - 1];
            game.move(from, to);
          }
          game.start();
        }
        _act(game, overload, tactics && random == null, built == order.length);
      }
      if (!game.fighting) continue;
      game.step();
      excess = game.energy > 200 ? excess + 1 : 0;
      longest = max(longest, excess);
    }
    return Run(game, longest);
  }

  void _act(Game game, bool overload, bool tactics, bool full) {
    final scores = List.filled(wallRow, 0);
    for (final r in game.robots) {
      scores[r.row] += min(r.hp, 80);
    }
    final best = scores.reduce(max);
    if (best >= 240 || scores[13] >= 80) game.strike(scores.indexOf(best));
    for (final t in game.towers) {
      if (!game.fighting) break;
      if (tactics && t.type == TowerType.gun) {
        const priority = Priority.danger;
        if (t.priority != priority) game.aim(t.column, priority);
      }
      if (!overload || !full || t.cooldown > 0 || game.energy < overloadCost) {
        continue;
      }
      final targets = game.robots.where(t.covers);
      if (targets.isEmpty) continue;
      if (targets.any((r) => r.type == RobotType.heavy) ||
          targets.length >= 4 ||
          game.energy > 160) {
        game.overload(t.column);
      }
    }
  }
}

class BalanceReport {
  BalanceReport(BalanceBot bot)
    : best = bot.play(),
      basic = bot.play(tactics: false),
      withoutOverload = bot.play(overload: false) {
    final rng = SeededRng(17);
    for (var i = 0; i < samples; i++) {
      if (bot.play(random: rng).game.phase == Phase.won) wins++;
    }
  }
  final Run best, basic, withoutOverload;
  static const samples = 200;
  int wins = 0;
  String get table => [
    'Bot | Kết quả | Tường | >200 điện liên tục (s) | Đợt 1–4 (s)',
    best.row('Giỏi'),
    withoutOverload.row('Không quá tải'),
    basic.row('Mặc định, không dời'),
    'Ngẫu nhiên thắng $wins/$samples',
  ].join('\n');
}
