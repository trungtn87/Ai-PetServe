// ignore_for_file: avoid_print
// dart run tool/machine_report.dart log1 log2 ... (test/machine_measure.dart)
// Mỗi hạt có trọng số bằng nhau, kể cả khi có nhiều trận phải đánh lại.
import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';

class _Sample {
  int levels = 0,
      wins = 0,
      first = 0,
      games = 0,
      ticks = 0,
      runs = 0,
      extra = 0,
      cleared = 0;
  final within = <int>{}, stuck = <int>[];
  void add(
    int n,
    int attempt,
    int stars,
    int time,
    int uses,
    int extended,
    int passed,
  ) {
    if (attempt == 1) {
      levels++;
      if (stars > 0) wins++;
      if (stars == 3) first++;
    }
    if (attempt <= 3 && stars == 3) within.add(n);
    if (attempt == 40 && stars == 0) stuck.add(n);
    games++;
    ticks += time;
    runs += uses;
    extra += extended;
    cleared += passed;
  }
}

void main(List<String> files) {
  final rows = <(String, int, int), Map<int, _Sample>>{};
  final seen = <(String, int, int, int)>{};
  for (final file in files) {
    for (final line in File(file).readAsLinesSync()) {
      if (!line.startsWith('ZM ')) continue;
      final words = line.split(' ');
      final label = '${words[1]} ${words[2]}';
      final [seed, n, zone, attempt, stars, time, uses, extended, passed] =
          words.skip(3).map(int.parse).toList();
      if (!seen.add((label, seed, n, attempt))) {
        throw FormatException('Trùng mẫu $line');
      }
      final group = n <= 55
          ? 0
          : n <= 300
          ? 1
          : 2;
      for (final area in [-1, zone]) {
        final seeds = rows.putIfAbsent((label, group, area), () => {});
        seeds
            .putIfAbsent(seed, _Sample.new)
            .add(n, attempt, stars, time, uses, extended, passed);
      }
    }
  }
  print(
    '| Bot | Chương | Máy | Hạt | Bài | Thắng đầu % | 3★ đầu % | 3★ ≤3 % | Giây | Lượt | Đánh tiếp | Kẹt |',
  );
  print('|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|');
  for (final key in rows.keys) {
    final (label, group, area) = key;
    final seeds = rows[key]!;
    final samples = seeds.values;
    final name = area < 0 ? 'Chung' : ZoneMachine.values[area].label;
    final range = const ['4–11', '12–60', '61–120'][group];
    if (area < 0 &&
        samples.any((s) => s.levels != const [40, 245, 300][group])) {
      throw StateError('Thiếu bài $label $range');
    }
    String avg(double Function(_Sample s) f) =>
        (samples.map(f).reduce((a, b) => a + b) / samples.length)
            .toStringAsFixed(2);
    final values = [
      label,
      range,
      name,
      (seeds.keys.toList()..sort()).join(','),
      samples.first.levels,
      avg((s) => 100 * s.wins / s.levels),
      avg((s) => 100 * s.first / s.levels),
      avg((s) => 100 * s.within.length / s.levels),
      avg((s) => s.ticks / hz / s.games),
      avg((s) => s.runs / s.games),
      samples.any((s) => s.extra == 0) ? '—' : avg((s) => s.cleared / s.extra),
      samples.expand((s) => s.stuck).join(','),
    ];
    print('| ${values.join(" | ")} |');
  }
}
