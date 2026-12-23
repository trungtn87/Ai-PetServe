import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

String fixture(String name) =>
    File('${packageRoot()}/test/fixtures/$name.json').readAsStringSync();

void main() {
  test('Mười tháp có nhãn nguyên tố riêng', () {
    expect(
      {for (final t in TowerType.values) t.label: t.element.label},
      {
        'Gai bắn': 'Cây',
        'Đá lăn': 'Đất',
        'Sương giá': 'Nước',
        'Gió lốc': 'Gió',
        'Tia nắng': 'Ánh sáng',
        'Mây sấm': 'Sấm',
        'Núi lửa': 'Lửa',
        'Nấm độc': 'Độc',
        'Dây leo': 'Cây',
        'Đầm lầy': 'Nước',
      },
    );
  });

  test('Chữ trên màn hình, danh mục và chương chỉ dùng chủ đề khu vườn', () {
    final banned = RegExp(
      r'robot|điện|linh kiện|súng|pháo|tên lửa|máy|xưởng',
      caseSensitive: false,
    );
    void check(String value) =>
        expect(value, isNot(matches(banned)), reason: value);
    for (final file in Directory(
      '${packageRoot()}/lib/ui',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final line in file.readAsLinesSync()) {
        // Chỉ kiểm phần chữ, bỏ chú thích và định danh nội bộ.
        final source = line.split('//').first;
        for (final match in RegExp(
          r"""['"]([^'"]*)['"]""",
        ).allMatches(source)) {
          check(match[1]!);
        }
      }
    }
    check(File('${packageRoot()}/assets/chapters.json').readAsStringSync());
    for (final value in [
      for (final level in loadChapter()) level.name,
      for (final t in TowerType.values) ...[
        t.label,
        t.element.label,
        TowerLimit.ban(t).label,
      ],
      for (final g in TowerGroup.values) ...[g.label, TowerLimit.only(g).label],
      const TowerLimit.three().label,
      for (final r in RobotType.values) ...[r.label, r.scout],
      for (final p in Priority.values) p.label,
      for (final r in Rule.values) r.label,
      for (final v in Variant.values) v.label(1),
      for (final m in Mutation.values) ...[m.label, m.hint],
      for (final u in catalog) ...[u.label, u.description],
      for (final a in Apex.values) ...[a.label, a.effect],
      for (final t in Tactic.values) ...[t.label, t.detail],
      for (final c in Combo.values) ...[c.label, c.detail],
    ]) {
      check(value);
    }
  });

  // Dữ liệu giả tạo bằng Progress.encode và record của 1f39136.
  test('Mở và ghi lại bản 2.0.0 mà không thay dữ liệu', () {
    final raw = fixture('save_4039');
    final p = Progress.decode(raw);
    expect(p.opened, TowerType.values.take(7).toSet());
    for (final t in TowerType.values.take(7)) {
      expect(p.level(t), 10);
      expect(p.rounds(t), 5);
      expect(p.apex[t], Apex.of(t).elementAt(t.index % 2));
      expect(p.refinement(t), t.index + 1);
    }
    expect(p.wallRank, 6);
    expect(p.modules, {'pierce': 3});
    expect(p.stars, {for (int i = 1; i <= 15; i++) i: i % 3 + 1});
    expect(p.evolution.history.single.displayReason, endsWith('từ Gai bắn.'));
    expect(p.encode(legacyReplay: true), raw);
    expect(Progress.decode(p.encode()).encode(), p.encode());
  });

  for (final (seed, wall, energy, ticks, kills) in [
    (1, 447, 9, 7099, 479),
    (17, 0, 436, 2956, 133),
    (41, 341, 9, 7128, 479),
  ]) {
    test('Phát lại ván 4039 · seed $seed', () {
      final raw = fixture('replay_4039_$seed');
      final g = replay(loadScenario(), raw);
      expect(
        [g.wall, g.energy, g.tick, g.killed],
        [wall, energy, ticks, kills],
      );
      expect(record(g), raw);
    });
  }
}
