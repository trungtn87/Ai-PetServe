import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/backup.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import '../tool/area_balance.dart' show sampleTeam;
import '../tool/area_income.dart' show campaignSample;
import 'helpers.dart';

final now = DateTime(2026, 12, 27);
AreaEntry entry(int id, {int seed = 17}) => AreaEntry(
  id,
  AreaMarks(
    seed,
    1000,
    250,
    8,
    1,
    region: District.region(id),
    boss: District.boss(id),
  ),
  const [
    TowerType.gun,
    TowerType.cannon,
    TowerType.mortar,
    TowerType.spore,
    TowerType.beam,
  ],
  .1,
);

AreaPay finish(Progress p, int id, int score, {int waves = 3}) {
  final e = p.areas.entries.putIfAbsent(id, () => entry(id));
  final r = AreaRun(e.build(p))..wave = waves + 1;
  r.score.wall = score;
  p.areas.save(id, r);
  r.stop();
  return p.finishArea(id, r, now);
}

void main() {
  test('Máy đánh giúp giữ kết quả bài 11 của 050309f trên cả ba đội', () {
    final team1 = campaignSample(1);
    expect(team1.plans, [0, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(
      (team1.tick, team1.kills, team1.wall, team1.parts),
      (1413, 49, 0, 33),
    );
    final team2 = campaignSample(2);
    expect(team2.plans, [
      898,
      943,
      0,
      0,
      0,
      0,
      0,
      0,
      898,
      893,
      896,
      898,
      898,
      659,
      0,
      0,
      0,
      863,
      0,
    ]);
    expect(
      (team2.tick, team2.kills, team2.wall, team2.parts),
      (6470, 340, 1227, 375),
    );
    final team3 = campaignSample(3);
    expect(team3.plans, [
      915,
      1000,
      1000,
      1000,
      943,
      808,
      768,
      1000,
      1000,
      771,
      909,
      931,
      771,
      927,
      879,
      915,
      992,
      927,
      916,
      915,
      879,
      1000,
      994,
      960,
    ]);
    expect(
      (team3.tick, team3.kills, team3.wall, team3.parts),
      (5874, 340, 1500, 375),
    );
  });
  test('Các cạnh chung 2–3–2–3, không mở chéo vùng', () {
    final edges = [
      [2, 3, 4],
      [1, 4, 5],
      [1, 4, 6],
      [1, 2, 3, 5, 6, 7],
      [2, 4, 7],
      [3, 4, 7, 8, 9],
      [4, 5, 6, 9, 10],
      [6, 9, 11],
      [6, 7, 8, 10, 11],
      [7, 9, 11],
      [8, 9, 10],
    ];
    for (final base in [0, 11, 1100]) {
      for (final (i, row) in edges.indexed) {
        expect(
          District.neighbors(base + i + 1),
          unorderedEquals(row.map((n) => base + n)),
        );
      }
    }
    final p = sampleTeam(2), b = p.areas;
    expect(b.open, {1, 2});
    expect(b.replace(entry(6)), isFalse);
    expect(b.replace(entry(1)), isTrue);
    expect(b.replace(entry(1, seed: 31)), isTrue);
    expect(finish(p, 1, 649).opened, 0);
    expect(finish(p, 1, 650).opened, 2);
    expect(b.replace(entry(1)), isFalse);
    for (final id in [3, 6, 8]) {
      finish(p, id, 700);
    }
    expect(b.open, contains(11));
    expect(b.open, isNot(contains(12)));
    for (final seed in [12, 71]) {
      expect(b.replace(entry(11, seed: seed)), isTrue);
      expect(b.entries[11]!.build(p).bossKind, BossKind.eye);
    }
    final old = p.coresEarned(BossKind.eye);
    expect(finish(p, 11, 549).first, isFalse);
    expect(finish(p, 11, 550).first, isTrue);
    expect(b.region, 2);
    expect(b.open, containsAll([1, 2, 11, 12, 13]));
    expect(finish(p, 11, 850).first, isFalse);
    expect(p.coresEarned(BossKind.eye), old + 1);
    expect(p.siege.best, 0);
    p.fitted[TowerType.gun] = (kind: BossKind.eye, level: 1);
    final back = Progress.decode(p.encode());
    expect(back.areas.open, b.open);
    expect(back.coresEarned(BossKind.eye), old + 1);
    final a = back.areas.entries[1]!.build(back);
    expect(a.seed, 31);
    expect(back.fitted[TowerType.gun]?.kind, BossKind.eye);
    expect(AreaRun(a).board.progress.fitted, back.fitted);
    back.towers[TowerType.gun] = 10;
    expect(back.areas.entries[1]!.build(back).power, a.power);
  });
  test('Mốc lõi của ván cũ chỉ tính phần vượt kỷ lục', () {
    final p = Progress()..siege.best = 9;
    final raw = File('${packageRoot()}/test/fixtures/save_4067.json')
        .readAsStringSync();
    final before = {for (final k in BossKind.values) k: p.coresEarned(k)};
    SiegePay close(int wave) {
      p.siege.run = Progress.decode(raw).siege.run!..['wave'] = wave;
      return p.settleLegacy(now)!;
    }

    final pay = close(22);
    expect(pay.cores, [BossKind.eye, BossKind.giant, BossKind.hound]);
    for (final k in BossKind.values) {
      expect(
        p.coresEarned(k) - before[k]!,
        pay.cores.where((c) => c == k).length,
      );
    }
    expect(close(25).cores, isEmpty);
    expect(close(26).cores, [BossKind.queen]);
    final back = Progress.decode(p.encode());
    expect(
      BossKind.values.map(back.coresEarned),
      BossKind.values.map(p.coresEarned),
    );
  });
  test(
    'Bản 2.26.0 · Drive cũ, chốt đúng một lần, không mất lõi, huy hiệu, lượt',
    () {
      final raw = File('${packageRoot()}/test/fixtures/save_4067.json')
          .readAsStringSync();
      final p = DriveCopy(raw, now).progress;
      expect(p.areas.entries, isEmpty);
      final before = p.parts;
      final cores = BossKind.values.map(p.cores).toList();
      expect(p.siege.left(now), 2);
      expect(p.settleLegacy(now)!.parts, 95);
      for (var i = 0; i < 4; i++) {
        final again = Progress.decode(p.encode());
        expect(again.settleLegacy(now), isNull);
        expect(again.siege.left(now), 1);
        expect(again.parts, before + 95);
        expect(again.siege.best, 23);
        expect(again.fitted[TowerType.gun]!.kind, BossKind.eye);
        expect(again.spentCores[BossKind.giant], 1);
        expect(BossKind.values.map(again.cores), cores);
        expect(Medal.holdout.tier(again), 2);
      }
      final old = DriveCopy(raw, now).progress;
      old.siege.run!
        ..['wave'] = 16
        ..['start'] = 16;
      expect(old.settleLegacy(now)!.parts, 0);
      expect(old.siege.left(now), 2);
      for (final bad in [
        {'wave': -1},
        {'extra': -1},
        {'start': 9},
      ]) {
        final x = Progress.decode(raw);
        x.siege.run!.addAll(bad);
        expect(x.settleLegacy(now), isNull);
        expect(x.parts, before);
      }
    },
  );
  test('Thưởng, xếp hạng 5 ván, nhiệm vụ và huy hiệu', () {
    final p = sampleTeam(2);
    expect(finish(p, 1, 10, waves: 0).parts, 0);
    expect(p.questCount(Quest.slay, now), 1);
    expect(Quest.purge.goal, 400);
    expect(p.siege.left(now), 3);
    final parts = [
      for (final score in [900, 900, 700, 1200, 450, 980])
        finish(p, 1, score).parts,
    ];
    expect(parts, [105, 45, 45, 15, 15, 15]);
    expect(p.gifts.daily.done[Quest.slay], 3);
    expect(p.siege.left(now.add(const Duration(days: 1))), 3);
    final best = Progress.decode(p.encode()).areas.entries[1]!.best;
    expect(best.map((r) => r.score), [1200, 980, 900, 900, 700]);
    expect(best.first.date, now.millisecondsSinceEpoch);
    for (var i = 2; i <= 50; i++) {
      p.areas.entries[i] = entry(i)..passed = true;
      expect(
        Medal.holdout.tier(p),
        i < 5
            ? 0
            : i < 20
            ? 1
            : i < 50
            ? 2
            : 3,
      );
    }
  });
  test('Trùm, thời tiết, đột biến và cô lập hạt giống', () async {
    final p = sampleTeam(2);
    final layouts = <BattleMap>{};
    for (var i = 1; i <= 200; i++) {
      final a = Area.fromSnapshot(i, p, region: 6, boss: true);
      layouts.add(a.map);
      expect(a.mutations.toSet(), hasLength(2));
      if (a.mutations.contains(Mutation.shield)) {
        for (var w = 5; w <= 20; w++) {
          expect(a.spawns(w).any((s) => s.type == RobotType.shielder), isFalse);
        }
      }
      expect(a.bossAt(6), isTrue);
      expect(a.bossAt(12), isTrue);
      expect(a.bossAt(18), isTrue);
      expect(Area.fromSnapshot(i, p, region: 3).mutations, hasLength(1));
      expect(Area.fromSnapshot(i, p, region: 2).mutations, isEmpty);
    }
    expect(layouts, unorderedEquals(MapLayout.values));
    final a = Area.fromSnapshot(14, p, boss: true);
    final r = AreaRun(a);
    expect(r.tray, hasLength(6));
    r.tray.clear();
    r.wave = 4;
    expect(r.canGroup(2), isTrue);
    expect(r.begin(3), isFalse);
    r.wave = 5;
    expect(r.begin(2), isFalse);
    r.wave = 6;
    expect(r.begin(2), isFalse);
    expect(r.begin(), isTrue);
    expect(r.board.scenario.bossHp, 50);
    expect(r.board.mother!.kind, BossKind.eye);
    final m = rateArea(
      14,
      p.encode(includeLevels: false),
      region: 3,
      boss: true,
    );
    final bg = await rateInBackground(14, p, region: 3, boss: true);
    expect(
      (bg.seed, bg.silver, bg.fill, bg.pass),
      (m.seed, m.silver, m.fill, (m.silver * .55).round()),
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('Giữ từng cổng và cấp, module, quà trên sân lẫn trong khay, mở lại giữa lượt gộp', () {
    final p = sampleTeam(3), book = p.areas;
    final e = entry(1, seed: 171);
    book.replace(e);
    p.recipes.add(Fusion.lava);
    final a = e.build(p), s = a.seats;
    final r = AreaRun(a);
    book.save(1, r);
    expect(
      Progress.decode(p.encode()).areas.resume(p).tray.map((t) => t.type),
      r.tray.map((t) => t.type),
    );
    r.tray.clear();
    r.chips = 8;
    for (final (i, type) in [
      TowerType.mortar,
      TowerType.cannon,
      TowerType.gun,
      TowerType.spore,
    ].indexed) {
      r.tray.add(r.board.preview(s[i], type));
      r.put(0, s[i]);
      r.upgrade(s[i]);
      r.upgrade(s[i]);
    }
    r.equip(s[2], Module.chain);
    r.move(s[3], s[2]);
    r.move(s[1], s[0]);
    r.tray.add(r.board.preview(s[1], TowerType.beam));
    r.put(0, s[2], swap: true);
    expect(r.tray.single.gift!.type, TowerType.spore);
    final raw = r.checkpoint();
    final gates = raw['gates'] as List;
    expect(gates.length, greaterThan(1));
    for (var i = 0; i < gates.length; i++) {
      gates[i] -= 17 + 33 * i;
    }
    final altered = AreaCheckpoint.restore(a, raw);
    book.save(1, altered);
    final save = p.encode();
    expect(p.encode(includeLevels: false), isNot(contains('"areas"')));
    final back = DriveCopy(save, now).progress;
    final restored = back.areas.resume(back);
    expect(restored.checkpoint(), raw);
    expect(restored.tray.single.module, Module.chain);
    expect(restored.tray.single.gift!.type, TowerType.spore);
    expect(restored.board.at(s[0])!.fusion, Fusion.lava);
    expect(restored.begin(2), isTrue);
    back.areas.save(1, restored);
    final atStart = restored.checkpoint();
    for (int i = 0; i < 70; i++) {
      restored.step();
    }
    final copy = Progress.decode(back.encode());
    final other = copy.areas.resume(copy);
    expect(other.board.tick, 0);
    expect(other.checkpoint(), atStart);
    expect(other.move(s[0], s[1]), isFalse);
    for (final v in [restored, other]) {
      while (!v.done && !v.arranging) {
        v.step();
      }
    }
    expect(other.score.total, restored.score.total);
    expect(other.wave, 3);
    expect(other.checkpoint(), restored.checkpoint());
    expect(other.next, restored.next);
  });

  test('Vỡ tường xóa ván dở và giữ kết quả, không thể trả hai lần', () {
    final p = sampleTeam(1);
    final e = entry(1);
    p.areas.replace(e);
    final r = AreaRun(e.build(p))..wave = 15;
    r.tray.clear();
    r.begin();
    p.areas.save(1, r);
    while (!r.done && !r.arranging) {
      r.step();
    }
    expect(r.done, isTrue);
    p.finishArea(1, r, now);
    expect(() => p.finishArea(1, r, now), throwsStateError);
    final back = Progress.decode(p.encode());
    expect(back.areas.active, isNull);
    expect(back.areas.entries[1]!.best.single.score, r.score.total);
  });

  test('Tách khu và ván dở hỏng khỏi tiến trình', () {
    final p = sampleTeam(2)..parts = 749;
    final e = entry(1);
    p.areas
      ..replace(e)
      ..replace(entry(2));
    final r = AreaRun(e.build(p));
    r.put(0, r.area.seats.first);
    p.areas.save(1, r);
    Progress change(void Function(dynamic) mutate) {
      final json = jsonDecode(p.encode());
      mutate(json['areas']);
      final back = Progress.decode(jsonEncode(json));
      expect(back.parts, 749);
      expect(back.areas.entries[2], isNotNull);
      expect(back.areas.active, isNull);
      return back;
    }

    for (final mutate in <void Function(dynamic)>[
      (v) => v['chips'] = -1,
      (v) => v['score'][0] = -1,
      (v) => v['gates'][0] = 0,
      (v) => v['field'][0][0] = -1,
      (v) => v['field'].add(v['field'][0]),
      (v) => v['tray'][0][1] = 4,
      (v) => v['field'][0][1] = 999,
      (v) => v['tray'].add(v['tray'][0]),
      (v) => v['fight'] = 7,
    ]) {
      expect(change((d) => mutate(d['run'][1])).areas.entries.length, 2);
    }
    expect(change((d) => d['list'][0][3][0] = 888).areas.entries.length, 1);
    expect(change((d) => d['list'][0][0] = 9).areas.entries.length, 1);
  });

  test('100 khu có đủ năm ván không quá 30 KB', () {
    final p = sampleTeam(3);
    final original = utf8.encode(p.encode()).length;
    for (var i = 1; i <= 100; i++) {
      final e = AreaEntry.measured(
        i,
        AreaMarks(
          1010234567 + i,
          135680,
          114789,
          15,
          1,
          region: District.region(i),
          boss: District.boss(i),
        ),
        p,
      )..passed = true;
      for (var j = 0; j < 5; j++) {
        e.best.add((score: 145678 - j, date: now.millisecondsSinceEpoch - j));
      }
      p.areas.entries[i] = e;
    }
    final data = p.encode(), delta = utf8.encode(data).length - original;
    // ignore: avoid_print
    print('100 khu · $delta byte');
    expect(delta, lessThanOrEqualTo(30000));
    expect(Progress.decode(data).areas.entries, hasLength(100));
  });
}
