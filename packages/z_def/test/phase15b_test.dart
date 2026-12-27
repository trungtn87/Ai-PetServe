import 'dart:convert';
import 'dart:io';

import 'package:z_def/core/backup.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/area_session.dart';

import 'helpers.dart';

class _Save implements ZDefStorage {
  _Save([this.value]);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async => value = save;
  @override
  Future<void> deleteSave() async => value = null;
}

final _day = DateTime(2026, 12, 25, 9);

/// Tiến trình mẫu: mới chơi, Chương 3, Chương 10 và Chương 45.
Progress _at(int stage) {
  final p = Progress();
  final chapters = const [0, 3, 10, 45][stage];
  for (var i = 1; i <= chapters * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    if (towerUnlock[t]! > chapters * 5) continue;
    p.towers[t] = const [1, 4, 7, 10][stage];
    p.ammo[t] = const [1, 2, 3, 5][stage];
  }
  if (stage == 0) return p;
  for (final x in [Passive.wall, Passive.generator, Passive.battery]) {
    p.passives[x] = const [0, 1, 3, 5][stage];
  }
  for (final s in Skill.values) {
    p.skills[s] = const [1, 2, 3, 5][stage];
  }
  for (final m in Module.values) {
    if (p.owns(m.owner)) p.modules[m.name] = stage;
  }
  if (stage < 3) return p;
  p.passives[Passive.turret] = 2;
  for (final t in p.opened) {
    p.apex[t] = Apex.of(t).first;
    p.refined[t] = 20;
  }
  p.recipes.addAll(Fusion.values.where(p.hasParents));
  return p;
}

void main() {
  final fixture = File('${packageRoot()}/test/fixtures/save_4070.json')
      .readAsStringSync();
  test('Ván lưu hỏng thì bỏ, bản lưu cũ vẫn mở được', () {
    final good = Progress.decode(fixture).siege.run!;
    expect(Siege.legacy(null), isNull);
    for (final raw in [
      {'seed': 1},
      {...good, 'wall': 0},
      {
        ...good,
        'cards': ['lạ'],
      },
      {
        ...good,
        'towers': [{}],
      },
    ]) {
      final p = Progress()..parts = 90;
      expect(jsonDecode(p.encode()), isNot(contains('siege')));
      p.siege
        ..best = 12
        ..run = raw;
      final q = Progress.decode(p.encode());
      expect(q.closeLegacy(_day), isNull);
      expect(q.siege.run, isNull);
      expect((q.siege.best, q.parts, q.siege.runs), (12, 90, 0));
    }
    expect(
      jsonDecode(
        Progress.decode(fixture).encode(includeLevels: false),
      )['siege'],
      isNot(contains('run')),
    );
  });
  test(
    'Ván thật từ mã 2.29.0 chốt một lần, giữ lõi, lượt và Trụ vững',
    () async {
      final day = DateTime(2026, 12, 27), save = _Save(fixture);
      final c = await Campaign.open(save), p = c.progress;
      expect(DriveCopy(fixture, day).progress.areas.fresh, isTrue);
      expect(p.siege.left(day), 2);
      expect(p.siege.run!['wave'], 5);
      expect(p.siege.best, 20);
      expect(p.parts, 300);
      final cores = BossKind.values.map(p.coresEarned).toList();
      expect(cores.reduce((a, b) => a + b), 13);
      expect(Medal.holdout.tier(p), 2);
      p.spentCores[BossKind.eye] = 1;
      p.fitted[TowerType.gun] = (kind: BossKind.hound, level: 1);
      final session = AreaSession(
        c,
        clock: () => day,
        rate: (seed, _, _, _) async => AreaMarks(seed, 1000, 300, 8, 1),
      );
      expect(session.open()!.parts, 40);
      expect(session.open(), isNull);
      session.dispose();
      await c.leave();
      final q = (await Campaign.open(save)).progress;
      expect(q.closeLegacy(day), isNull);
      expect(q.parts, 340);
      expect(q.siege.left(day), 1);
      expect(q.siege.run, isNull);
      expect(q.siege.best, 20);
      expect(q.fitted, p.fitted);
      expect(q.spentCores, p.spentCores);
      expect(Medal.holdout.tier(q), 2);
      expect(BossKind.values.map(q.coresEarned), cores);
      expect(q.areas.entries.keys, [1, 2]);
    },
  );
  test('Thưởng theo số đợt, ba ván đầu trong ngày nhận đủ', () {
    final p = Progress();
    final pays = [
      for (var i = 0; i < 4; i++) p.finishSiege(cleared: 12, now: _day),
    ];
    expect([for (final x in pays) x.parts], [170, 170, 170, 56]);
    expect([for (final x in pays) x.record], [true, false, false, false]);
    expect((p.siege.best, p.parts, pays.last.left), (12, 566, 0));
    final next = _day.add(const Duration(days: 1));
    // Chưa qua đợt nào thì không mất lượt.
    expect(p.finishSiege(cleared: 0, now: next).left, 3);
    expect(p.finishSiege(cleared: 3, now: next).left, 2);
    // Lượt của Sinh tồn không trừ vào Lái máy.
    expect(p.hangar.left(next), 3);
  });

  test('Đội tự chọn luôn hợp lệ và có tháp chống bay khi đã mở', () {
    for (var stage = 0; stage < 4; stage++) {
      final p = _at(stage), team = SiegeRun.team(p);
      expect(team.allowed(p, catalog), isTrue, reason: 'Mức $stage');
      expect(team.size, lessThanOrEqualTo(p.towerLimit));
      expect(
        team.towers.contains(TowerType.antiAir),
        p.owns(TowerType.antiAir),
      );
    }
  });
}
