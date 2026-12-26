import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

const field = Scenario(
  [
    [(tick: 100000, column: 1, type: RobotType.soldier)],
  ],
  5,
  {},
);
const gun = TowerType.gun, cannon = TowerType.cannon, fan = TowerType.antiAir;

Game pair(
  TowerType base,
  TowerType add, {
  int level = 16,
  Challenge? goal,
  bool enabled = true,
}) {
  final g = Game(
    field.withChallenge(goal),
    level: level,
    seed: 1,
    freeFusion: enabled,
    battleModules: true,
    loadout: Loadout(towers: {base, add}, skills: []),
  )..energy = 20000;
  g.build(3, base);
  g.build(2, add);
  for (final t in g.towers) {
    t.battleLevel = 3;
  }
  return g;
}

Robot dummy(
  Game g, {
  RobotType type = RobotType.soldier,
  int row = 10,
  Herd? herd,
  int health = 100000,
}) {
  final r = Robot(100 + g.robots.length, type, 3, herd: herd, health: health)
    ..distance = (row - 1) * units
    ..frozen = 20000;
  g.robots.add(r);
  return r;
}

void main() {
  test('169 chiều ghép, không cần tra đội khi quyết định', () {
    for (final base in TowerType.values) {
      for (final add in TowerType.values) {
        final g = pair(base, add)..start();
        final t = g.at(3)!, factor = t.factor, energy = g.energy;
        expect(g.fuse(3, 2), isTrue);
        expect(g.energy, energy);
        expect(g.at(2), isNull);
        expect(t.offline, hz);
        expect(t.factor, closeTo(factor * (base == add ? 1.7 : 1), .001));
        expect(t.gift?.type, base == add ? null : add);
        dummy(g, row: base == TowerType.mortar ? 5 : 12);
        g.steps(hz * 11);
        expect(g.build(2, add), isTrue);
        g.at(2)!.battleLevel = 3;
        expect(g.fuse(2, 3), isFalse);
        expect(g.fuse(3, 2), isFalse);
      }
    }
  });
  test('Từ chối khi chưa mở, chuẩn bị, chọn thẻ, thiếu cấp, ngừng hay nhập Siêu tháp', () {
    for (final g in [
      pair(gun, cannon, level: 15),
      pair(gun, cannon, enabled: false),
    ]) {
      g.start();
      expect(g.fuse(3, 2), isFalse);
    }
    final g = pair(gun, cannon);
    expect(g.fuse(3, 2), isFalse);
    g.start();
    g.phase = Phase.choice;
    expect(g.fuse(3, 2), isFalse);
    g.phase = Phase.battle;
    for (final t in g.towers) {
      t.battleLevel = 2;
      expect(g.fuse(3, 2), isFalse);
      t
        ..battleLevel = 3
        ..offline = 1;
      expect(g.fuse(3, 2), isFalse);
      t.offline = 0;
    }
    expect(g.surge(2), isTrue);
    expect(g.fuse(3, 2), isFalse);
    expect(g.fuse(2, 3), isTrue);
  });
  test('Giữ module, ngọc, lõi, chỗ, ưu tiên và Siêu tháp qua ghép hiếm', () {
    final g = pair(
      cannon,
      gun,
      goal: const Challenge(ChallengeId.noMain, main: 'grove'),
    );
    g.progress
      ..recipes.add(Fusion.grove)
      ..modules.addAll({'fire': 2, 'cluster': 3});
    g.progress.fitted[cannon] = (kind: BossKind.eye, level: 1);
    g.progress.mounted[cannon] = [Gem(GemKind.damage, BigInt.one)];
    final keep =
        Tower(
            3,
            cannon,
            level: 13,
            module: Module.fire,
            rank: 2,
            refinement: 6,
            core: g.progress.fitted[cannon],
            enhancements: Enhancements(g.progress, cannon),
            battleModules: true,
          )
          ..battleLevel = 3
          ..priority = Priority.danger
          ..damage = 21;
    g.towers[0] = g.history[0] = keep;
    final refund = keep.refund;
    g.start();
    expect(g.surge(3), isTrue);
    expect(g.fuse(3, 2), isTrue);
    expect(g.challengeMet, isFalse);
    expect(g.champion, same(keep));
    expect(g.surgeOpen, isFalse);
    expect(g.matchStats.damage[cannon], 21000);
    expect(keep.fusion, Fusion.grove);
    expect(keep.module, Module.fire);
    expect(keep.modulePower, 1);
    expect(keep.level, 13);
    expect(keep.refinement, 6);
    expect(keep.priority, Priority.danger);
    expect(keep.enhancements!.damage, 4);
    expect(keep.core, g.progress.fitted[cannon]);
    expect(keep.gift!.surged, isFalse);
    g.steps(hz);
    expect(g.switchModule(3, Module.cluster), isTrue);
    g.steps(hz);
    expect(g.move(3, 2), isTrue);
    expect(keep.gift!.slot, 2);
    final energy = g.energy;
    expect(g.sell(2), isTrue);
    expect(g.energy, energy + refund);
  });
  test('Ngược chiều, chưa học và thử thách theo đội', () {
    for (final c in [
      const Challenge(ChallengeId.threeTowers),
      const Challenge(ChallengeId.steady),
      const Challenge(ChallengeId.noMain, main: "grove"),
    ]) {
      final g = pair(cannon, gun, goal: c)..start();
      g.phase = Phase.rest;
      expect(g.fuse(3, 2), isTrue);
      expect(g.at(3)!.fusion, isNull);
      expect(g.challengeMet, isTrue);
    }
    final g = pair(gun, cannon)..start();
    g.progress.recipes.add(Fusion.grove);
    expect(g.fuse(3, 2), isTrue);
    expect(g.at(3)!.fusion, isNull);
  });
  test('Cấm tháp, nhóm và giới hạn chỉ xét đội. Không bốc cấm ghép hiếm', () {
    for (final rule in const [
      TowerLimit.ban(fan),
      TowerLimit.only(TowerGroup.explosive),
      TowerLimit.three(),
    ]) {
      final g =
          Game(
              Scenario(field.waves, 5, {}, limit: rule),
              seed: 1,
              level: 16,
              freeFusion: true,
              loadout: Loadout(towers: [gun, cannon], skills: []),
            )
            ..energy = 1000
            ..start();
      g.progress.recipes.add(Fusion.grove);
      g.build(2, gun);
      g.build(3, cannon);
      for (final t in g.towers) {
        t.battleLevel = 3;
      }
      expect(g.fuse(3, 2), isTrue);
      expect(g.at(3)!.fusion, Fusion.grove);
      for (int n = 16; n < 120; n++) {
        expect(
          Challenge.draw(
            n,
            RobotType.soldier,
            {gun, cannon},
            rule,
            'grove',
            {Fusion.grove},
          )?.main,
          isNull,
        );
      }
    }
  });
  test('Điểm yếu tính một lần, quà theo hệ tháp nhập', () {
    final g =
        pair(
            gun,
            cannon,
            goal: Challenge(ChallengeId.feared, element: cannon.element),
          )
          ..start()
          ..fuse(3, 2);
    g.at(3)!.credit(70000);
    g.at(3)!.gift!.credit(30000);
    expect(g.fearedPercent, 30);
    expect(g.totalDamage, 100);
  });
  test('13 quà có tác dụng, không tích quá bốn giây', () {
    for (final add in TowerType.values) {
      final g = pair(add == gun ? cannon : gun, add)
        ..start()
        ..fuse(3, 2);
      final t = g.at(3)!, gift = t.gift!;
      g.steps(hz * 7);
      if (add != TowerType.jar && add != TowerType.kennel) {
        expect(t.stored, 4 * hz);
      }
      final r = dummy(g);
      g.steps(5 * hz);
      switch (add) {
        case TowerType.ice:
          expect(r.frostTicks, greaterThan(0));
        case TowerType.kennel:
          expect(g.dogs.isNotEmpty || gift.damage > 0, isTrue);
        case TowerType.jar:
          expect(g.waiting(gift).length, inInclusiveRange(1, 3));
        default:
          expect(gift.damage, greaterThan(0), reason: add.name);
      }
    }
  });
  test('Giáp tính theo thời gian ở cả hai tốc độ', () {
    for (final type in [RobotType.heavy, RobotType.soldier]) {
      int power(TowerType base) {
        final g = pair(base, TowerType.coil)
          ..start()
          ..fuse(3, 2);
        dummy(g, type: type);
        g.steps(41 * hz);
        return g.at(3)!.gift!.damage;
      }

      final fast = power(gun), slow = power(cannon);
      expect(slow, closeTo(fast, fast * .1));
      expect(fast, greaterThan(0));
    }
  });
  test('Gió đẩy mỗi hai giây, tự hạ Mắt bay, không thấy Bóng ma', () {
    final g = pair(cannon, fan)
      ..start()
      ..fuse(3, 2);
    final r = dummy(g, type: RobotType.flying, health: 65);
    final start = r.distance;
    g.steps(hz * 2);
    expect(r.distance, start - units * 4 ~/ 10);
    g.steps(hz);
    expect(r.distance, start - units * 4 ~/ 10);
    g.steps(hz);
    expect(r.hp, 0);
    final ghost = pair(TowerType.beam, gun)
      ..start()
      ..fuse(3, 2);
    dummy(ghost, row: 2, herd: Herd.ghost);
    ghost.steps(4 * hz);
    expect(ghost.at(3)!.gift!.damage, 0);
  });
  test('Gió trên vùng làm chậm, Khổng lồ lùi nửa đoạn', () {
    for (final base in [TowerType.ice, TowerType.swamp]) {
      for (final type in [RobotType.soldier, RobotType.heavy]) {
        final g = pair(base, fan)
          ..start()
          ..fuse(3, 2);
        final r = dummy(g, type: type, row: 12);
        final initial = r.distance;
        g.steps(hz * 2);
        expect(
          initial - r.distance,
          units * (type == RobotType.heavy ? 14 : 28) ~/ 100,
        );
      }
    }
  });
  test('Gió gặp Súng băng đôi, cùng một con phải đợi 2,6 giây', () {
    final g = pair(TowerType.ice, TowerType.ice)
      ..start()
      ..fuse(3, 2);
    for (final t in [Tower(1, gun), Tower(2, fan)]) {
      t.battleLevel = 3;
      g.towers.add(t);
      g.history.add(t);
    }
    expect(g.fuse(1, 2), isTrue);
    final r = dummy(g)
      ..column = 2
      ..frozen = 0;
    g.steps(hz + 1);
    expect(r.chilling?.doubled, isTrue);
    expect(r.gustUntil, g.tick + 26 * hz ~/ 10);
  });
  test('160 quái, sáu tháp ghép dưới 1 ms mỗi nhịp', () {
    final g = Game(field, level: 16, seed: 1, freeFusion: true)..start();
    for (final c in slots) {
      final keep = Tower(c, gun)..battleLevel = 3,
          add = Tower(100 + c, TowerType.coil)..battleLevel = 3;
      g.towers.addAll([keep, add]);
      g.history.addAll([keep, add]);
      expect(g.fuse(c, 100 + c), isTrue);
    }
    for (var i = 0; i < 160; i++) {
      dummy(g, health: 1000000).column = i % 7 + 1;
    }
    g.steps(300);
    final sw = Stopwatch()..start();
    g.steps(1200);
    sw.stop();
    // ignore: avoid_print
    print('160 quái: ${sw.elapsedMicroseconds / 1200} µs/nhịp');
    expect(sw.elapsedMicroseconds / 1200, lessThan(1000));
  });
}
