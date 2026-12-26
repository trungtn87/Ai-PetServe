// ignore_for_file: avoid_print
// dart run tool/fusion_report.dart log-bot.txt log-cap.txt
// Đọc cả log -r expanded. Một lần chạy lại thay mẫu trước có cùng khóa.
import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/elements.dart';

String number(double v) => v.toStringAsFixed(2).replaceFirst('.', ',');

void main(List<String> files) {
  final games = <(String, String, int), Map<int, List<int>>>{};
  final pairs = <(String, String), List<double>>{};
  final bots = RegExp(
    r'(normal|fixed|skilled) (old|random|damage) ([0-9]+) (55|300|600) (near|far) \| (.*)',
  );
  final names = TowerType.values.map((t) => t.name).toSet();
  for (final file in files) {
    for (final line in File(file).readAsLinesSync()) {
      final m = bots.firstMatch(line);
      if (m != null) {
        final last = int.parse(m[4]!);
        if ((last == 600) != (m[5] == 'far')) continue;
        final parts = m[6]!.split(' | ');
        final sample = parts.take(9).map(int.parse).toList();
        if (parts.last != '[]') stderr.writeln('Bài kẹt · $line');
        games.putIfAbsent((m[1]!, m[2]!, last), () => {})[int.parse(m[3]!)] =
            sample;
        continue;
      }
      final parts = line.trim().split(' ');
      if ((parts.length == 3 || parts.length == 5) &&
          names.contains(parts[0]) &&
          names.contains(parts[1])) {
        pairs[(parts[0], parts[1])] = parts.skip(2).map(double.parse).toList();
      }
    }
  }
  if (games.isNotEmpty) {
    print(
      '| Chương | Bot | Ghép | Hạt giống | Thắng ngay % | 3★ ngay % | 3★ ≤3 lượt % | Giây ×1 | Ghép/trận | Hết việc % | Đánh tiếp |',
    );
    print('|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|');
    const ranges = {55: '4–11', 300: '12–60', 600: '61–120'};
    const counts = {55: 40, 300: 245, 600: 300};
    const modes = {
      'old': '2.26.0',
      'random': 'Ngẫu nhiên',
      'damage': 'Theo sát thương',
    };
    const players = {'normal': 'Thường', 'fixed': 'Cố định', 'skilled': 'Giỏi'};
    for (final last in ranges.keys) {
      for (final player in players.keys) {
        for (final mode in modes.keys) {
          final set = games[(player, mode, last)];
          if (set == null) continue;
          String avg(double Function(List<int>) fn) =>
              number(set.values.map(fn).reduce((a, b) => a + b) / set.length);
          final row = [
            ranges[last],
            players[player],
            modes[mode],
            (set.keys.toList()..sort()).join(', '),
            for (int i = 0; i < 3; i++) avg((s) => 100 * s[i] / counts[last]!),
            avg((s) => s[5] / hz / s[3]),
            avg((s) => s[4] / s[3]),
            avg((s) => 100 * s[6] / s[5]),
            set.values.any((s) => s[7] == 0) ? '—' : avg((s) => s[8] / s[7]),
          ];
          print('| ${row.join(" | ")} |');
        }
      }
    }
  }
  if (pairs.isEmpty) return;
  const types = TowerType.values;
  print('\n| Giữ / Nhập | ${types.map((t) => t.label).join(" | ")} |');
  print('|---|${'---:|' * types.length}');
  for (final base in types) {
    final row = <String>[base.label];
    for (final add in types) {
      final ratio = pairs[(base.name, add.name)]?.first;
      row.add(ratio == null ? '—' : number(ratio));
      if (ratio != null && (ratio < 1.15 || ratio > 2.5)) {
        stderr.writeln('${base.label} / ${add.label} · $ratio');
      }
    }
    print('| ${row.join(" | ")} |');
  }
  print('\n| Công thức | Thường | Hiếm | Hơn thường % |');
  print('|---|---:|---:|---:|');
  for (final f in Fusion.values) {
    final result = pairs[(f.base.name, f.other.name)];
    if (result == null || result.length < 3) continue;
    print(
      '| ${f.label} | ${number(result[0])} | ${number(result[1])} | ${number((result[2] - 1) * 100)} |',
    );
    if (result[2] < 1.2 || result[2] > 1.6) {
      stderr.writeln('${f.label} · ${result[2]}');
    }
  }
}
