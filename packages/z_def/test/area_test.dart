import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/rng.dart';

Progress _team([int chapters = 45]) {
  final p = Progress();
  for (var i = 1; i <= chapters * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 7;
  }
  for (final m in Module.values) {
    if (p.owns(m.owner)) p.modules[m.name] = 1;
  }
  return p;
}

AreaRun _setup({bool effects = false}) {
  final p = _team()..recipes.add(Fusion.lava);
  final a = Area.fromSnapshot(
    17,
    p,
    weapons: const [
      TowerType.gun,
      TowerType.cannon,
      TowerType.mortar,
      TowerType.beam,
      TowerType.spore,
    ],
    strength: .1,
  );
  return AreaRun(a, effects: effects);
}

void _finish(AreaRun run) {
  while (!run.done && !run.arranging) {
    run.step();
  }
}

void main() {
  test('Cùng loại từ khay và từ sân · cộng cấp, đổi chỗ, giữ quà', () {
    for (final fromTray in [true, false]) {
      for (final (a, b, result) in [
        (1, 1, 2),
        (1, 2, 3),
        (2, 1, 3),
        (2, 2, 3),
        (3, 1, 0),
        (1, 3, 0),
        (2, 3, 0),
        (3, 2, 0),
        (3, 3, 3),
      ]) {
        for (final withGift in [false, if (a == 3 || b == 3) true]) {
          final r = _setup(), s = r.area.seats;
          r.tray.clear();
          Tower gun(int slot, int rank) {
            final t = r.board.preview(slot, TowerType.gun);
            r.board.towers.add(t);
            r.chips = rank - 1;
            while (t.battleLevel < rank) {
              expect(r.upgrade(slot), isTrue);
            }
            return t;
          }

          final add = gun(s[0], a), keep = gun(s[1], b);
          final paired = a == 3 ? add : keep;
          if (withGift) {
            r.board.towers.add(
              r.board.preview(s[2], TowerType.cannon)..battleLevel = 3,
            );
            expect(r.move(s[2], paired.slot), isTrue);
            r.chips = 0;
          }
          if (fromTray) {
            r.board.towers.remove(add);
            r.tray.add(add);
          }
          final drop = r.planDrop(add, keep);
          final fusion = a == 3 && b == 3 && !withGift;
          final swap = result == 0 || withGift;
          expect(
            drop.action,
            swap
                ? AreaAction.swap
                : fusion
                ? AreaAction.fuse
                : AreaAction.upgrade,
          );
          expect(fromTray ? r.put(0, s[1]) : r.move(s[0], s[1]), isTrue);
          final at = r.board.at(s[1])!;
          expect(at, same(drop.tower));
          expect(at.battleLevel, drop.level);
          expect(r.chips, fusion ? 2 : 0);
          if (swap) {
            expect(at, same(add));
            expect(at.battleLevel, a);
            expect(fromTray ? r.tray.single : r.board.at(s[0]), same(keep));
            expect(keep.battleLevel, b);
            if (withGift) {
              expect(paired.gift!.type, TowerType.cannon);
              expect(paired.gift!.slot, paired.slot);
            }
          } else {
            expect(at, same(keep));
            expect(at.battleLevel, result);
            expect(at.doubled, fusion);
            expect(at.module != null, result == 3);
            expect(r.tray, isEmpty);
            expect(r.board.at(s[0]), isNull);
          }
        }
      }
    }
  });

  test('500 khu · rút đủ loại, đúng túi và phát lại cùng thứ tự', () {
    final p = _team();
    for (var seed = 0; seed < 500; seed++) {
      final a = Area.fromSnapshot(seed, p), b = Area.fromSnapshot(seed, p);
      expect(a.map.lanes, b.map.lanes);
      expect(a.seats, b.seats);
      expect(a.lead, b.lead);
      expect(a.kinds, b.kinds);
      expect(a.kinds.toSet(), hasLength(5));
      expect(a.kinds.where(Area.main.contains).length, greaterThanOrEqualTo(3));
      expect(a.kinds.where(Area.air.contains).length, greaterThanOrEqualTo(2));
      expect(a.kinds.any(Area.splashTypes.contains), isTrue);
      expect(a.kinds.where(Area.support.contains).length, lessThanOrEqualTo(1));
      final head = List.generate(3, a.card);
      expect(head.toSet(), hasLength(3));
      expect(head.any(Area.support.contains), isFalse);
      expect(head.any(Area.air.contains), isTrue);
      expect(head.where(Area.main.contains).length, greaterThanOrEqualTo(2));
      final bag = [
        for (final t in a.kinds) ...[t, if (!Area.support.contains(t)) t],
      ];
      for (var turn = 0; turn < 3; turn++) {
        expect(
          List.generate(bag.length, (i) => a.card(turn * bag.length + i)),
          unorderedEquals(bag),
        );
      }
      expect(List.generate(90, a.card), List.generate(90, b.card));
      expect(a.spawns(9), b.spawns(9));
      expect(a.spawns(9).first.type, a.lead);
      if (a.lead == RobotType.heavy) expect(a.spawns(3).first.type, a.lead);
      final swarm = a
          .spawns(9)
          .where((s) => s.type == RobotType.swarm)
          .toList();
      expect(swarm.length % 10, 0);
      for (var j = 0; j < swarm.length; j++) {
        expect(swarm[j].column, swarm[j - j % 10].column);
        expect(swarm[j].tick, lessThan(16 * hz));
      }
      expect(
        a.spawns(9).where((s) => s.type == RobotType.worm).length,
        lessThanOrEqualTo(2),
      );
      expect(
        a.spawns(9).where((s) => s.type == RobotType.nest).length,
        lessThanOrEqualTo(1),
      );
    }
  });

  test('Đội 3, 4, 5 tháp vẫn vào và đánh được', () {
    for (final n in [3, 4, 5]) {
      final p = Progress();
      for (var w = 1; w <= (n == 3 ? 1 : n - 1); w++) {
        p.stars[w] = 2;
      }
      p.towers.addAll({
        TowerType.gun: 3,
        TowerType.cannon: 2,
        TowerType.ice: 3,
      });
      expect(p.opened, hasLength(n));
      for (var i = 0; i < 500; i++) {
        final a = Area.fromSnapshot(i, p);
        expect(a.kinds, unorderedEquals(p.opened));
        expect(List.generate(12, a.card).every(p.owns), isTrue);
        expect(List.generate(3, a.card).toSet(), hasLength(3));
      }
      final a = Area(88, p), r = AreaRun(a);
      AreaBot(a).plan(r, AreaStyle.careful, SeededRng(1));
      expect(r.begin(), isTrue);
      _finish(r);
      expect(r.ticks, greaterThan(0));
    }
  });

  test('Cùng số qua isolate, không đổi tiến trình, tối đa 8 lần', () async {
    final p = _team(3);
    final original = p.encode();
    final a = rateArea(123, p.encode(includeLevels: false));
    final b = await rateInBackground(123, p);
    List<int> values(AreaMarks m) => [
      m.seed,
      m.silver,
      m.fill,
      m.pass,
      m.gold,
      m.cleared,
      m.attempts,
    ];
    expect(values(a), values(b));
    expect(a.cleared >= 8 || a.attempts == 8, isTrue);
    expect(a.pass, (a.silver * .65).round());
    expect(a.gold, (a.silver * 1.2).round());
    expect(const AreaMarks(0, 100, 0, 9, 1, region: 9).pass, 75);
    expect(p.encode(), original);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('Khay, nâng, dời, đổi, ghép hiếm và module riêng qua lượt', () {
    final r = _setup(), s = r.area.seats;
    expect(r.begin(), isFalse);
    expect(r.discard(1), isTrue);
    expect(r.ready, isTrue);
    r.tray
      ..clear()
      ..addAll(
        [
          TowerType.mortar,
          TowerType.mortar,
          TowerType.cannon,
          TowerType.gun,
          TowerType.gun,
        ].map((t) => r.board.preview(s.first, t)),
      );
    expect(r.put(0, s[0]), isTrue);
    expect(r.put(0, s[0]), isTrue);
    expect(r.board.at(s[0])!.battleLevel, 2);
    expect(r.put(0, s[1]), isTrue);
    expect(r.move(s[1], s[2]), isTrue);
    expect(r.move(s[0], s[2]), isTrue);
    expect(r.board.at(s[2])!.type, TowerType.mortar);
    r.chips = 8;
    for (final i in [2, 0, 0]) {
      expect(r.upgrade(s[i]), isTrue);
    }
    expect(r.move(s[0], s[2], swap: true), isTrue);
    expect(r.board.towers, hasLength(2));
    expect(r.move(s[2], s[0]), isTrue);
    expect(r.chips, 7);
    expect(r.board.at(s[2]), isNull);
    for (final i in [1, 3]) {
      r.put(0, s[i]);
      r.upgrade(s[i]);
      r.upgrade(s[i]);
    }
    expect(r.equip(s[1], Module.chain), isTrue);
    expect(r.chips, 3);
    void check() {
      final t = r.board.at(s[0])!;
      expect(t.absorbed, TowerType.cannon);
      expect(t.gift!.type, TowerType.cannon);
      expect(t.fusion, Fusion.lava);
      expect(t.offline, 0);
      expect(t.module, isNotNull);
      expect(t.readyToFuse, isFalse);
      expect(r.board.at(s[1])!.module, Module.chain);
      expect(r.board.at(s[3])!.module, Module.pierce);
      expect(r.board.at(s[3])!.priority, Priority.danger);
    }

    check();
    expect(r.begin(), isTrue);
    check();
    expect(r.board.fusionOpen, isFalse);
    expect(r.equip(s[1], Module.pierce), isFalse);
    expect(r.move(s[0], s[4]), isFalse);
    expect(r.board.issue(Order.overload, s[1]), isFalse);
    _finish(r);
    expect(r.wave, 2);
    expect(r.chips, 4);
    check();
    expect(
      Game(
        const Scenario([[]], 0, {}),
        seed: 1,
        level: 60,
        freeFusion: true,
      ).fusionOpen,
      isFalse,
    );
  });

  test('Đổi vào khay rồi đặt lại vẫn giữ module và quà', () {
    final r = _setup(), s = r.area.seats;
    r.chips = 4;
    r.tray
      ..clear()
      ..addAll(
        [
          TowerType.gun,
          TowerType.cannon,
          TowerType.spore,
        ].map((t) => r.board.preview(s.first, t)),
      );
    for (final i in [0, 1]) {
      r.put(0, s[i]);
      r.upgrade(s[i]);
      r.upgrade(s[i]);
    }
    r.equip(s[0], Module.chain);
    expect(r.put(0, s[1]), isTrue);
    expect(r.tray.single.battleLevel, 3);
    expect(r.put(0, s[0]), isTrue);
    expect(r.chips, 2);
    expect(r.board.at(s[0])!.gift!.type, TowerType.cannon);
    r.tray.add(r.board.preview(s[1], TowerType.spore));
    r.put(0, s[0]);
    expect(r.tray.single.module, Module.chain);
    r.put(0, s[2]);
    expect(r.begin(), isTrue);
    final restored = r.board.at(s[2])!;
    expect(restored.module, Module.chain);
    expect(restored.absorbed, TowerType.cannon);
    expect(restored.gift!.slot, s[2]);
  });

  test('Dựng lại 13 quà đúng luật ghép, độc không phát quà', () {
    for (final type in TowerType.values) {
      final r = _setup(), s = r.area.seats;
      r.chips = 4;
      r.tray
        ..clear()
        ..addAll([TowerType.gun, type].map((t) => r.board.preview(s.first, t)));
      for (final i in [0, 1]) {
        r.put(0, s[i]);
        r.upgrade(s[i]);
        r.upgrade(s[i]);
      }
      expect(r.move(s[1], s[0]), isTrue);
      expect(r.begin(), isTrue);
      final g = r.board, t = g.at(s[0])!;
      expect(t.absorbed, type);
      expect(t.doubled, type == TowerType.gun);
      expect(t.gift?.type, type == TowerType.gun ? null : type);
      expect(t.offline, 0);
      if (type != TowerType.spore) continue;
      final mob = Robot(999, RobotType.heavy, t.column, health: 9999)
        ..poisonTicks = 2 * hz
        ..poisonClock = hz - 1;
      mob.poison.add((source: t, power: t.modulePower));
      t
        ..stored = hz
        ..reload = 10;
      g.robots.add(mob);
      r.step();
      expect(mob.hp, lessThan(9999));
      expect(mob.poison, hasLength(1));
      expect(t.stored, hz + 1);
    }
  });

  test('Giữ nguyên cổng vừa bị đánh qua lượt, không chia máu lại', () {
    final r = _setup();
    AreaBot(r.area).plan(r, AreaStyle.careful, SeededRng(1));
    r.begin();
    final g = r.board;
    g.robots.add(Robot(999, RobotType.breaker, 1)..distance = end);
    _finish(r);
    expect(r.wave, 2);
    expect(r.board.gateWalls, g.gateWalls);
    expect(g.fraction, lessThan(1));
    expect(r.board.fraction, g.fraction);
  });

  test('Điểm hàng 7 và 8, cụm 10, từng đốt, trùm, loại trừ và tường', () {
    final score = AreaScore();
    score.kill(Robot(1, RobotType.soldier, 1)..distance = 7 * units - 1, 1);
    expect(score.above, 20);
    score.kill(Robot(2, RobotType.soldier, 1)..distance = 7 * units, 1);
    expect(score.below, 10);
    for (var i = 0; i < 10; i++) {
      score.kill(Robot(i, RobotType.swarm, 1)..distance = 8 * units, 1);
    }
    expect(score.below, 35);
    score.kill(Robot(3, RobotType.worm, 1), 1.5);
    expect(score.above, closeTo(20 + 520 / 6 * .2 * 2 * 1.5, .001));
    score.kill(BossPart(4, 4, 100, 0), 1);
    score.kill(BossPart(5, 2, 100, 0), 1);
    score.kill(Robot(6, RobotType.swarm, 1, child: true), 1);
    score.kill(Robot(7, RobotType.larva, 1, summoned: true), 1);
    score.kill(Robot(8, RobotType.breaker, 1)..touched = true, 1);
    expect(score.total, 1307);
    score.clear(2, 2, .6);
    expect(score.wall, 135);
  });

  for (final count in [2, 3]) {
    test('Gộp $count · cách 6 giây, chung máu, đủ súng và nâng', () {
      final r = _setup(), a = r.area;
      AreaBot(a).plan(r, AreaStyle.careful, SeededRng(3));
      final before = r.tray.length, next = r.next;
      expect(r.begin(count), isTrue);
      final g = r.board;
      expect(g.scenario.hpPercent, a.health(1));
      expect(g.scenario.addedWaves, 0);
      expect(g.scenario.herdShare, 0);
      expect(g.scenario.waves.single, [
        for (var w = 1; w <= count; w++)
          for (final s in a.spawns(w))
            (tick: s.tick + (w - 1) * 6 * hz, type: s.type, column: s.column),
      ]);
      _finish(r);
      expect(r.wave, count + 1);
      expect(r.chips, count);
      expect(r.tray, hasLength(before + count));
      expect(r.tray[before].type, next);
      expect(r.board.gateWalls, g.gateWalls);
    });
  }

  test('Dừng giữa đợt giữ điểm, bật hiệu ứng không đổi luật', () {
    final results = <int>[];
    for (final effects in [true, false]) {
      final r = _setup(effects: effects);
      AreaBot(r.area).plan(r, AreaStyle.careful, SeededRng(1));
      r.begin(3);
      for (var i = 0; i < 15 * hz; i++) {
        r.step();
      }
      expect(r.board.fighting, isTrue);
      final score = r.score.total;
      expect(score, greaterThan(0));
      r.stop();
      r.step();
      expect(r.score.total, score);
      expect(r.score.wall, 0);
      results.add(score);
    }
    expect(results.first, results.last);
  });

  test('Sau 180 giây bỏ chậm, trói và đi gấp đôi, 300 giây vỡ tường', () {
    final r = _setup()
      ..discard(0)
      ..begin();
    final g = r.board;
    final mob = Robot(9000, RobotType.soldier, 3);
    g.robots.add(mob);
    r.step();
    final step = mob.distance;
    mob
      ..frozen = 300
      ..bound = 300
      ..smoke = 95
      ..smokeTicks = 30;
    g.tick = 180 * hz;
    r.step();
    expect(mob.distance, 3 * step);
    expect(mob.slowed, isFalse);
    g.tick = 300 * hz - 1;
    r.step();
    expect(g.wall, 0);
    expect(r.done, isTrue);
    expect(g.phase, Phase.lost);
  });

  test('160 quái · nhịp luật trung bình dưới 1 ms', () {
    final r = _setup();
    AreaBot(r.area).plan(r, AreaStyle.careful, SeededRng(2));
    r.begin();
    final g = r.board;
    g.robots.addAll([
      for (var i = 0; i < 160; i++)
        Robot(10000 + i, RobotType.heavy, 1 + i % 7, health: 1000000)
          ..distance = units * (4 + i % 5),
    ]);
    for (var i = 0; i < 45; i++) {
      r.step();
    }
    final clock = Stopwatch()..start();
    for (var i = 0; i < 180; i++) {
      r.step();
    }
    clock.stop();
    expect(g.robots.length, greaterThanOrEqualTo(160));
    final ms = clock.elapsedMicroseconds / 180000;
    // ignore: avoid_print
    print('160 quái · $ms ms/nhịp');
    expect(ms, lessThan(1));
  });
}
