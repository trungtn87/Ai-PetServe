import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put, sandbox;
import 'helpers.dart';
import 'modules_test.dart' show equipped;

void main() {
  test(
    'Thắng lần đầu 2.5 và 3.5, mở tháp và khe theo tiến trình kể cả bản cũ',
    () {
      final p = Progress()
        ..parts = 100000
        ..towers.addAll({
          TowerType.gun: 3,
          TowerType.cannon: 5,
          TowerType.ice: 3,
          TowerType.beam: 4,
        });
      final five = Loadout(towers: TowerType.values.take(5), skills: []);
      for (int n = 1; n <= 15; n++) {
        p.finish(level: n, earnedStars: 0, killsReward: 0, waves: 0);
        expect(p.towerLimit, 4);
        p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 4);
        expect(five.allowed(p, catalog), n == 15);
        for (final t in [TowerType.coil, TowerType.mortar]) {
          final items = catalog.where((u) => u.owner == t || u.id == t.name);
          expect(items, hasLength(4));
          for (final u in items) {
            expect(
              u.unlocked(p),
              n >= (t == TowerType.coil ? 10 : 15) && p.level(t) >= u.body,
            );
            if (n != 15) continue;
            final module = u.category == Category.module;
            expect(
              u.cap,
              module
                  ? 3
                  : u.category == Category.tower
                  ? 10
                  : 5,
            );
            while (u.rank(p) < u.cap) {
              expect(
                u.cost(p),
                module ? research[u.rank(p)] : prices[u.rank(p) - 1],
              );
              expect(u.buy(p), isTrue);
            }
            expect(u.buy(p), isFalse);
          }
        }
      }
      final old = Progress.decode(p.encode());
      expect(old.towerLimit, 5);
      expect(old.modules, p.modules);
      expect(old.towers, p.towers);
      expect(old.ammo, p.ammo);
      final templates = loadTemplates(maps: false);
      final before = templates.first.generate(6, loadChapter().last);
      final saved = Scenario(
        before.waves,
        10,
        before.rewards,
        hpPercent: campaignHp(26),
      );
      for (int n = 16; n <= 25; n++) {
        old.stars[n] = 1;
      }
      old.chapter = 6;
      old.generated[26] = saved;
      final migrated = Progress.decode(old.encode());
      migrated.prepare(templates, loadChapter().last);
      expect(migrated.generated[26]!.challenge, isNotNull);
      expect(
        freezeScenario(migrated.generated[26]!)..remove('challenge'),
        freezeScenario(saved),
      );
      expect(migrated.generated[27]!.enemies, contains(RobotType.digger));
      expect(migrated.parts, p.parts);
      expect(migrated.stars, old.stars);
    },
  );
  test('Giữ ngân sách chuyên dụng 10%, không đổi quân xưởng MOTHER-01', () {
    final chapters = loadTemplates(maps: false), economy = loadChapter().last;
    for (int c = 2; c <= 21; c++) {
      final template = chapters[(c - 2) % 10];
      for (int i = 0; i < 5; i++) {
        final s = template.generate(c * 5 - i, economy);
        final types = s.enemies.where((t) => t.specialist);
        expect(types, hasLength(c < 6 ? 0 : 1));
        if (c >= 6 && c <= 8) {
          expect(
            types.single,
            [RobotType.digger, RobotType.shielder, RobotType.engineer][c - 6],
          );
        }
        for (final w in s.waves) {
          expect(
            w.where((r) => r.type.specialist).length,
            c < 6 ? 0 : w.length ~/ 10,
          );
        }
        if (s.boss) expect(s.production?.specialist ?? false, isFalse);
      }
    }
  });
  test('Sét 3×3 trúng Bay và trừ giáp từng tia, ba cấp Quá áp và Tụ điện', () {
    for (int rank = 1; rank <= 3; rank++) {
      final g = equipped(Module.surge, rank: rank);
      final heavy = put(g, RobotType.heavy, 3);
      final air = put(g, RobotType.flying, 4, y: 9.2);
      final far = put(g, RobotType.soldier, 4, y: 8);
      g.step();
      expect([heavy.hp, air.hp, far.hp], [380, 25, 60]);
      expect(heavy.frozen, [9, 15, 21][rank - 1]);
      g.steps(44);
      expect(heavy.hp, 380);
      g.step();
      expect(heavy.hp, 360);
      final other = equipped(Module.capacitor, rank: rank);
      final tank = put(other, RobotType.heavy, 2);
      for (int i = 0; i < 2; i++) {
        put(other, RobotType.swarm, 2);
      }
      other.steps(46);
      expect(tank.hp, 360 - [5, 7, 10][rank - 1]);
      expect(other.at(2)!.charge, 0);
      expect(other.at(2)!.period, 45);
    }
  });
  test('Súng cối chỉ nửa xa 7 cột, bỏ Bay, đạn xuyên và khói đúng ba giây', () {
    for (int rank = 1; rank <= 3; rank++) {
      final g = equipped(Module.penetrator, rank: rank);
      final tank = Robot(55, RobotType.heavy, 7, mutation: Mutation.armor)
        ..distance = 6 * units;
      g.robots.add(tank);
      final edge = put(g, RobotType.heavy, 7, y: 5.21);
      final far = put(g, RobotType.heavy, 7, y: 5.19);
      final air = put(g, RobotType.flying, 7, y: 6);
      final near = put(g, RobotType.soldier, 7, y: 7);
      g.step();
      expect(
        [tank.hp, edge.hp, far.hp, air.hp, near.hp],
        [rank == 1 ? 283 : 280, 280, 400, 50, 60],
      );
      g.steps(89);
      expect(g.at(2)!.reload, 0);
      final smoke = equipped(Module.smoke, rank: rank);
      final victim = put(smoke, RobotType.heavy, 2, y: 1);
      smoke.step();
      final before = victim.distance;
      smoke.sell(2);
      smoke.steps(90);
      expect(victim.distance - before, 90 * 20 * (9 - rank) ~/ 10);
      smoke.step();
      expect(victim.slowed, isFalse);
    }
  });
  test('Nâng, dời, bán hoàn đúng cả phần lẻ, phát lại từ lệnh và không lưu cấp trận', () {
    final p = Progress()..passives[Passive.battery] = 5;
    final g = Game(singleSoldierWaves(), seed: 1, progress: p)
      ..build(2, TowerType.ice)
      ..start();
    expect(g.upgrade(2), isTrue);
    expect(g.energy, 125);
    expect(g.upgrade(2), isFalse);
    g.steps(hz);
    expect(g.upgrade(2), isTrue);
    expect(g.energy, 16.5);
    g.steps(3 * hz);
    expect(g.upgrade(2), isFalse);
    expect(g.move(2, 3), isTrue);
    expect(g.at(3)!.battleLevel, 3);
    final before = g.energy;
    expect(g.sell(3), isTrue);
    expect(g.energy - before, 131.25);
    expect(g.spent, 287.5);
    final copy = replay(g.scenario, record(g));
    expect(record(copy), record(g));
    expect(copy.energy, g.energy);
    expect(copy.history.single.battleLevel, 3);
    expect(p.parts, 0);
    final restart = Game(g.scenario, seed: 1, progress: p)
      ..build(2, TowerType.ice);
    expect(restart.at(2)!.battleLevel, 1);
  });
  test('Nghỉ bắn 30 nhịp, tăng 25%, cấp 3 bắn hai đích', () {
    final g = sandbox()..build(2, TowerType.gun);
    final a = put(g, RobotType.soldier, 2), b = put(g, RobotType.soldier, 2);
    expect(g.upgrade(2), isTrue);
    g.steps(30);
    expect(a.hp, 60);
    g.step();
    expect(a.hp, 50);
    expect(g.upgrade(2), isFalse);
    g.energy = 75;
    g.upgrade(2);
    g.steps(31);
    expect([a.hp, b.hp], [40, 50]);
  });
  test(
    'Bảy tháp đổi hình tại cấp 4, 7, 10 và hiệu lực riêng của cấp trận 3',
    () {
      for (final type in TowerType.values) {
        expect(
          [for (int i = 1; i <= 10; i++) Tower(2, type, level: i).appearance],
          [0, 0, 0, 1, 1, 1, 2, 2, 2, 3],
        );
      }
      Game top(TowerType t) {
        final g =
            Game(
                sandbox().scenario,
                seed: 1,
                loadout: Loadout(towers: [t], skills: []),
              )
              ..start()
              ..build(2, t);
        g.at(2)!.battleLevel = 3;
        return g;
      }

      final ice = top(TowerType.ice);
      final cooled = put(ice, RobotType.heavy, 4);
      final other = put(ice, RobotType.heavy, 5);
      ice.step();
      expect(
        [cooled.distance, other.distance],
        [10 * units + 10, 10 * units + 20],
      );
      final cannon = top(TowerType.cannon);
      put(cannon, RobotType.heavy, 2);
      final edge = put(cannon, RobotType.soldier, 3, y: 9);
      cannon.step();
      expect(edge.hp, 0);
      final aa = top(TowerType.antiAir);
      final air = put(aa, RobotType.flying, 2);
      aa.step();
      expect(air.hp, 0);
      final beam = top(TowerType.beam);
      put(beam, RobotType.heavy, 2);
      beam.steps(21);
      expect(beam.at(2)!.damageFraction, greaterThan(0));
      expect(beam.at(2)!.damage, 14);
      final coil = top(TowerType.coil);
      put(coil, RobotType.heavy, 2);
      final remote = [
        for (int c = 5; c <= 7; c++) put(coil, RobotType.soldier, c),
      ];
      coil.step();
      expect(remote.map((r) => r.hp), [29, 29, 60]);
      final mortar = top(TowerType.mortar);
      final tank = put(mortar, RobotType.heavy, 7, y: 1);
      mortar.step();
      expect(tank.hp, 110);
    },
  );
  test('Sửa, Cháy, Nguy hiểm và phát khiên hoạt động trong bán kính 1 ô', () {
    final g = sandbox();
    final tank = put(g, RobotType.soldier, 2)..hp = 11;
    final far = put(g, RobotType.soldier, 1)..hp = 11;
    final tech = put(g, RobotType.engineer, 2, y: 9.7);
    put(g, RobotType.shielder, 2);
    final gun = Tower(2, TowerType.gun)..priority = Priority.danger;
    expect(gun.target(g.robots), tech);
    g.steps(30);
    expect([tank.hp, far.hp], [19, 11]);
    tank.burning = Tower(2, TowerType.cannon, module: Module.fire, rank: 1);
    tank.burnTicks = 31;
    g.steps(30);
    expect(tank.hp, 14);
    g.steps(119);
    expect(tech.shield, 0);
    g.step();
    expect(tech.shield, 30000);
    expect(far.shield, 0);
  });
  test('Lặn ở hàng 10, không nhận đạn, Tia hay nổ lan, trồi ở hàng 3', () {
    final g = equipped(Module.split);
    final r = put(g, RobotType.digger, 2, y: 4);
    g.steps(299);
    expect(r.hp, 140);
    expect(r.submerged, isTrue);
    g.step();
    expect(r.submerged, isFalse);
    expect(r.fraction, greaterThan(0));
    final c = equipped(Module.cluster);
    final hidden = put(c, RobotType.digger, 2);
    put(c, RobotType.heavy, 2);
    c.step();
    expect(hidden.hp, 140);
  });

  test('Bốn cặp chỉ tính phần tăng khi có đủ điều kiện', () {
    Game pair(TowerType a, TowerType b, [Module? m]) {
      final p = Progress();
      if (m != null) p.modules[m.name] = 1;
      return Game(
          sandbox().scenario,
          seed: 42,
          progress: p,
          loadout: Loadout(
            towers: [a, b],
            skills: [],
            modules: {if (m != null) m.owner: m.name},
          ),
        )
        ..energy = 500
        ..build(3, a)
        ..build(2, b)
        ..start();
    }

    final blast = pair(TowerType.ice, TowerType.cannon);
    final slow = put(blast, RobotType.heavy, 2);
    final normal = put(blast, RobotType.heavy, 1);
    blast.step();
    expect([slow.hp, normal.hp], [340, 355]);
    expect(blast.bonus, {Combo.blast: 15000});
    final burn = pair(TowerType.cannon, TowerType.gun, Module.fire);
    final tank = put(burn, RobotType.heavy, 2);
    burn.step();
    expect([tank.armor, tank.hp], [2, 349]);
    expect(burn.bonus, {Combo.burn: 3000});
    expect(pair(TowerType.cannon, TowerType.gun).combos, isEmpty);
    final ramp = pair(TowerType.ice, TowerType.beam);
    final r = put(ramp, RobotType.heavy, 2);
    ramp.steps(15);
    expect(ramp.bonus, isEmpty);
    ramp.step();
    final power = ramp.at(2)!.exposure[r.id]!;
    expect(power.power, power.normal * 2);
    expect(ramp.bonus[Combo.ramp], greaterThan(0));
    final ion = pair(TowerType.coil, TowerType.beam, Module.ion);
    final shield = put(ion, RobotType.soldier, 2)..shield = 60000;
    ion.step();
    expect(shield.shield, 60000 - 25000 - 666 * 4);
    expect(ion.bonus, {Combo.ion: 666 * 2});
    expect(pair(TowerType.coil, TowerType.beam).combos, isEmpty);
  });
}
