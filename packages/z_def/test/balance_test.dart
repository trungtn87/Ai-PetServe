import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/balance_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

void main() {
  final scenario = loadScenario();
  test('Bot đo đủ sáu ngưỡng giai đoạn 1', () {
    final report = BalanceReport(BalanceBot(scenario));
    // ignore: avoid_print
    print(report.table);
    final g = report.best.game;
    expect(g.phase, Phase.won);
    expect(g.wall, greaterThanOrEqualTo(300));
    expect(
      g.wall - report.withoutOverload.game.wall,
      greaterThanOrEqualTo(150),
    );
    expect(g.wall - report.basic.game.wall, greaterThanOrEqualTo(100));
    expect(report.best.excess, lessThanOrEqualTo(20 * hz));
    expect(BalanceReport.samples, 200);
    expect(report.wins, lessThanOrEqualTo(20));
    // Bot bỏ qua nghỉ ngay. Đo độc lập từ nhịp phát lệnh Bắt đầu / Đợt tiếp
    // đến lệnh kế tiếp hoặc khi thắng, trước khi làm tròn để in bảng.
    final boundaries = [
      for (final c in g.commands)
        if (c.order == Order.start) c.tick,
      g.tick,
    ];
    expect(boundaries, hasLength(5));
    final elapsed = [
      for (var i = 1; i < boundaries.length; i++)
        boundaries[i] - boundaries[i - 1],
    ];
    expect(elapsed, everyElement(inInclusiveRange(40 * hz, 70 * hz)));
    expect(g.durations, elapsed);
    expect(g.robots, isEmpty);
    expect(
      g.commands.map((c) => c.order),
      containsAll([Order.overload, Order.aim, Order.move, Order.strike]),
    );
    expect(
      report.withoutOverload.game.commands.any(
        (c) => c.order == Order.overload,
      ),
      isFalse,
    );
    expect(
      report.basic.game.commands.any(
        (c) => c.order == Order.aim || c.order == Order.move,
      ),
      isFalse,
    );
  });
  test(
    'Phát lại toàn ván với cùng seed và lệnh, kể cả đổi tháp và quá tải',
    () {
      for (final seed in [0, 1, 42, 173]) {
        final original = BalanceBot(scenario, seed: seed).play().game;
        final log = record(original);
        final copy = replay(scenario, log);
        expect(record(copy), log);
        expect(
          [copy.phase, copy.wall, copy.energy, copy.durations],
          [original.phase, original.wall, original.energy, original.durations],
        );
        expect(
          copy.history.map((t) => (t.column, t.type, t.damage, t.slowTicks)),
          original.history.map(
            (t) => (t.column, t.type, t.damage, t.slowTicks),
          ),
        );
      }
    },
  );
}
