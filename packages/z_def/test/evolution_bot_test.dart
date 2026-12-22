import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/evolution_bot.dart';
import 'package:z_def/core/game.dart';

import 'helpers.dart';

void main() {
  test('Giai đoạn 3 · hiệu suất, đổi đồ, vượt chương và giới hạn lặp', () {
    final report = EvolutionReport(loadChapter());
    // ignore: avoid_print
    print(report.table);
    expect(report.runs.map((r) => r.level), [1, 2, 3, 4, 5]);
    for (final r in report.runs) {
      expect(r.tries, inInclusiveRange(1, 5));
      expect(r.adapted.stars, greaterThan(0));
      expect(r.fixed.progress.encode(), r.adapted.progress.encode());
      expect(r.fixed.plan.waves, r.adapted.plan.waves);
    }
    expect(report.gaps, greaterThanOrEqualTo(2));
    expect(
      report.duels.map((d) => d.mutation),
      unorderedEquals(Mutation.values),
    );
    final history = report.progress.evolution.history;
    expect(history.length, inInclusiveRange(2, 4));
    for (final d in report.duels) {
      expect(d.loss, inInclusiveRange(15, 35), reason: d.mutation.label);
      expect(
        d.counter.stars,
        greaterThanOrEqualTo(2),
        reason: d.mutation.label,
      );
      expect(
        history.where((e) => e.mutation == d.mutation).length,
        lessThanOrEqualTo(2),
      );
      final kit = d.counter.loadout;
      expect(d.counter.mutations, [d.mutation]);
      switch (d.mutation) {
        case Mutation.armor:
          expect(kit.modules[TowerType.gun], 'pierce');
        case Mutation.shield:
          expect(kit.modules[TowerType.gun], 'chain');
        case Mutation.resist:
          expect(kit.towers, contains(TowerType.cannon));
        case Mutation.divide:
          expect(kit.modules[TowerType.cannon], 'cluster');
        case Mutation.scatter:
          expect(kit.towers, contains(TowerType.gun));
        case Mutation.flank:
          expect(d.counter.commands.any((c) => c.order == Order.move), isTrue);
      }
    }
  });
}
