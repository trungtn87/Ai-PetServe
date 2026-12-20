// Chạy bot đo cân bằng và in bảng kết quả:
//   dart run tool/balance.dart [--config tệp.json] [--maps thư-mục] [--strict]
// (chạy trong thư mục packages/giu_cong).
import 'dart:io';

import 'package:giu_cong/core/core.dart';

void main(List<String> args) {
  String option(String name, String fallback) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final config = parseConfig(File(option('--config', 'assets/config.json')).readAsStringSync());
  final mapDir = option('--maps', 'assets/maps');
  final maps = [
    for (final f in mapFiles) parseMap(File('$mapDir/$f').readAsStringSync()),
  ];
  for (final map in maps) {
    final errors = validateMap(map, config);
    if (errors.isNotEmpty) {
      stderr.writeln('Map ${map.id} hỏng:\n${errors.join('\n')}');
      exitCode = 1;
      return;
    }
  }
  final watch = Stopwatch()..start();
  final report = BalanceBot(config).run(maps);
  stdout.writeln(formatReport(report, config));
  stdout.writeln('Thời gian chạy: ${watch.elapsedMilliseconds} ms');
  if (args.contains('--strict') && !report.passed) exitCode = 1;
}
