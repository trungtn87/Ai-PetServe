import 'package:flutter_test/flutter_test.dart';
import 'package:giu_cong/core/core.dart';

import 'helpers.dart';

/// Bot đo cân bằng theo 5 bước của phép đo ưu tiên. In bảng kết quả vào log CI.
void main() {
  final config = loadConfig();
  final maps = loadMaps();
  late BalanceReport report;
  late int elapsedMs;

  setUpAll(() {
    final watch = Stopwatch()..start();
    report = BalanceBot(config).run(maps);
    elapsedMs = watch.elapsedMilliseconds;
    // ignore: avoid_print
    print('${formatReport(report, config)}\nThời gian chạy bot: $elapsedMs ms');
  });

  test('Cả bộ đo chạy dưới 2 phút', () => expect(elapsedMs, lessThan(120000)));

  test('Bước 2: mỗi map thắng đẹp được khi đọc đúng báo trước', () {
    for (final run in report.best) {
      expect(run.result.won, isTrue, reason: run.map.name);
      expect(run.result.coreHp, greaterThanOrEqualTo(report.thresholds.minWinHp), reason: run.map.name);
    }
  });

  test('Bước 3: đội hình tốt nhất mang sang map khác thì thua hoặc mất thêm từ 4 máu', () {
    for (final row in report.transfers) {
      expect(row.playsWorse, isTrue, reason: '${row.from.name} → ${row.to.name}');
    }
  });

  test('Bước 4: nguồn mất máu khớp lý do ghi sẵn trong tệp map', () {
    for (final row in report.transfers) {
      expect(row.expectation, isNotNull, reason: '${row.from.name} → ${row.to.name} chưa ghi lý do');
      expect(row.reasonMatches, isTrue, reason: '${row.from.name} → ${row.to.name}');
    }
  });

  test('Bước 5: bot không nhìn báo trước thua ở ít nhất 2/3 map', () {
    expect(report.step5NoRead, isTrue);
  });

  test('Bước 5: không quá 10% trong 200 cách xây ngẫu nhiên thắng mỗi map', () {
    for (final row in report.random) {
      expect(row.runs, 200);
      expect(row.winRate, lessThanOrEqualTo(0.10), reason: row.map.name);
    }
  });

  test('Bot đo cho cùng kết quả mỗi lần chạy', () {
    final again = BalanceBot(config).bestRun(maps.first);
    expect(again.replay.builds.map((b) => b.toString()).toList(),
        report.best.first.replay.builds.map((b) => b.toString()).toList());
  });
}
