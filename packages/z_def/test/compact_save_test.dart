import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/backup.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';
import 'save_comparison.dart';

void main() {
  test('Drive v9 tới Chương 60 giữ từng nhịp, cột và quái', () {
    final p = Progress();
    final chapters = loadTemplates(paths: true);
    final economy = loadChapter().last;
    for (int c = 2; c <= 60; c++) {
      for (int n = (c - 2) * 5 + 1; n <= (c - 1) * 5; n++) {
        p.stars[n] = 3;
      }
      p.chapter = c;
      p.prepare(chapters, economy);
    }
    expect(p.generated, hasLength(295));
    final old = jsonDecode(p.encode()) as Map<String, dynamic>;
    old['schema'] = 9;
    for (final e in p.generated.entries) {
      old['generated']['${e.key}']['waves'] = [
        for (final wave in e.value.waves)
          [
            for (final r in wave) [r.tick, r.column, r.type.name],
          ],
      ];
    }
    final source = jsonEncode(old);
    final restored = DriveCopy(source, DateTime.utc(2026)).progress;
    expect(restored.herds, isEmpty);
    final saved = restored.encode();
    final size = utf8.encode(saved).length;
    // ignore: avoid_print
    print('Chương 60: ${utf8.encode(source).length} → $size byte');
    expect(size, lessThan(700000));
    final decoded = jsonDecode(saved) as Map<String, dynamic>;
    expect(expandSave(decoded), {...old, 'schema': 10});
    final back = Progress.decode(saved);
    for (final e in p.generated.entries) {
      expect(back.generated[e.key]!.waves, e.value.waves);
    }
    back.herds.add('bomb');
    expect(Progress.decode(back.encode()).herds, {'bomb'});
  });

  test('Mã cố định, nhịp trùng, đảo thứ tự, hỏng hay cắt đợt', () {
    final row = [
      for (final type in const [
        RobotType.soldier,
        RobotType.runner,
        RobotType.heavy,
        RobotType.swarm,
        RobotType.flying,
        RobotType.breaker,
        RobotType.engineer,
        RobotType.shielder,
        RobotType.digger,
        RobotType.nest,
        RobotType.larva,
        RobotType.moth,
        RobotType.worm,
      ])
        (tick: 16384, column: columns, type: type),
      (tick: 0, column: 1, type: RobotType.soldier),
    ];
    final s = Scenario(List.filled(4, row), 10, loadScenario().rewards);
    final data = freezeScenario(s);
    expect(thawScenario(data).waves, s.waves);
    final waves = data['waves'] as List;
    final first = waves.first as String;
    expect(first, 'B4CAAQ8AFwAfACcALwA3AD8ARwBPAFcAXwBnAIGAgAFgUw==');
    for (final invalid in [
      '',
      '%',
      first.substring(4),
      'AAAA${first.substring(4)}',
    ]) {
      waves[0] = invalid;
      expect(() => thawScenario(data), throwsFormatException);
    }
  });
}
