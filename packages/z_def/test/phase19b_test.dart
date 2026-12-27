import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

final _day = DateTime(2026, 12, 25);
void main() {
  test('Mỗi mốc một lõi ở lần đầu, kỷ lục cũ được tính ngay', () {
    final p = Progress()..siege.best = 9;
    final before = {for (final k in BossKind.values) k: p.coresEarned(k)};
    final pay = p.finishSiege(cleared: 21, now: _day);
    expect(pay.cores, [BossKind.eye, BossKind.giant, BossKind.hound]);
    for (final k in BossKind.values) {
      expect(
        p.coresEarned(k) - before[k]!,
        pay.cores.where((c) => c == k).length,
      );
    }
    expect(p.finishSiege(cleared: 24, now: _day).cores, isEmpty);
    expect(p.finishSiege(cleared: 25, now: _day).cores, [BossKind.queen]);
    final back = Progress.decode(p.encode());
    expect(
      BossKind.values.map(back.coresEarned),
      BossKind.values.map(p.coresEarned),
    );
  });

  test('Vào thẳng mà chưa qua đợt nào thì không có thưởng, không mất lượt', () {
    final p = Progress()..siege.best = 23;
    final pay = p.finishSiege(cleared: 15, start: 16, now: _day);
    expect((pay.parts, pay.left, p.siege.best), (0, 3, 23));
    final next = p.finishSiege(cleared: 16, start: 16, now: _day);
    expect((next.parts, next.left), (Siege.reward(16, full: true), 2));
  });

  test('Bản lưu ván dở của 2.20.0 đọc được, số lạ thì bỏ ván', () {
    final old = Progress.decode(
      File('${packageRoot()}/test/fixtures/save_4056.json').readAsStringSync(),
    ).siege.run!..['wave'] = 7;
    expect(old.keys, isNot(contains('start')));
    expect(Siege.legacy(old), (wave: 7, start: 1, extra: 0));
    expect(Siege.legacy({...old, 'start': 9}), isNull);
    expect(Siege.legacy({...old, 'extra': -1}), isNull);
  });
}
