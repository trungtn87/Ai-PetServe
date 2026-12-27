import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';
import 'herds_test.dart' as herd show put;

const gun = TowerType.gun;
const field = Scenario(
  [
    [(tick: 60 * hz, column: 2, type: RobotType.soldier)],
  ],
  10,
  {},
  herdShare: 35,
);

Game battle(TowerType type, {Progress? progress, TowerType? partner}) {
  final p =
      progress ??
      (Progress()
        ..modules.addAll({
          for (final m in Module.values)
            if (m.owner == type) m.name: 2,
        }));
  final team = [type, ?partner];
  return Game(
      field,
      seed: 1,
      battleModules: true,
      progress: p,
      loadout: Loadout(towers: team, skills: [], modules: p.defaultsFor(team)),
    )
    ..energy = 3000
    ..build(2, type)
    ..start();
}

Tower promote(Game g, [int slot = 2]) {
  for (int i = 0; i < 2; i++) {
    expect(g.upgrade(slot), isTrue);
    g.steps(hz);
  }
  return g.at(slot)!;
}

void main() {
  test('Giá cấp 3 chỉ giảm khi có module, bán hoàn nửa tiền đã chi', () {
    for (final fresh in [true, false]) {
      for (final learned in [true, false]) {
        final p = Progress();
        if (learned) p.modules['chain'] = 1;
        final g =
            Game(
                field,
                seed: 1,
                progress: p,
                battleModules: fresh,
                loadout: Loadout(
                  towers: [gun],
                  skills: [],
                  modules: p.defaultsFor([gun]),
                ),
              )
              ..energy = 500
              ..build(2, gun)
              ..start();
        final t = g.at(2)!;
        g.upgrade(2);
        g.steps(hz);
        expect(t.upgradeCost, fresh && learned ? 60 : 75);
        g.upgrade(2);
        expect(t.refund, g.spent / 2);
        expect(t.factor, fresh && learned ? 1.25 * 1.6 : 1.25);
      }
    }
  });

  test('Thưởng nghiên cứu một lần ở cả ba cấp trận', () {
    for (final count in [0, 1, 2]) {
      final p = Progress()..modules['fire'] = 2;
      if (count >= 1) p.modules['chain'] = 1;
      if (count == 2) p.modules['pierce'] = 3;
      final g = battle(gun, progress: p), t = g.at(2)!;
      for (int level = 1; level <= 3; level++) {
        expect(t.battleLevel, level);
        expect(t.modulePower, count == 0 ? 1.0 : 1.6);
        if (level < 3) {
          expect(g.upgrade(2), isTrue);
          g.steps(hz);
        }
      }
    }
  });

  test('Sinh tồn có hệ số module từ lúc đặt, tự gắn ở cấp 3', () {
    final p = Progress()..modules['chain'] = 2;
    final r = AreaRun(Area(1, p))..chips = 2;
    final slot = r.area.seats.first;
    r.tray[0] = r.board.preview(slot, gun);
    r.put(0, slot);
    final t = r.board.at(slot)!;
    expect(t.module, isNull);
    expect(t.modulePower, 1.6);
    r.upgrade(slot);
    r.upgrade(slot);
    expect(t.module, Module.chain);
    expect(t.modulePower, 1.6);
  });

  test('Chỉ nhắc xuyên giáp khi vừa mang súng vừa nghiên cứu', () {
    for (final type in [gun, TowerType.cannon]) {
      for (final learned in [false, true]) {
        final p = Progress();
        if (learned) p.modules['pierce'] = 1;
        final g = battle(type, progress: p)..contacts[RobotType.heavy] = 1;
        expect(
          g.lossHint.contains(
            'Nâng Súng liên thanh lên cấp 3 rồi đổi sang Đạn xuyên giáp',
          ),
          type == gun && learned,
        );
      }
    }
  });

  test('Lớp độc đã bám giữ sức sau khi chuyển sang Vòi phun dài', () {
    final g = battle(TowerType.spore), t = promote(g);
    final target = put(g, RobotType.soldier, 2);
    g.step();
    expect(target.poison, hasLength(1));
    final initial = t.factor;
    expect(g.switchModule(2, Module.spores), isTrue);
    expect(t.factor, lessThan(initial));
    g.steps(hz);
    expect(
      t.damage * 1000 + t.damageFraction,
      (TowerType.spore.damage * initial * 1000).round(),
    );
  });

  test('Cấp trận, ưu tiên gần nhất, cấp cao, thứ tự khai báo và chỉ một', () {
    for (final (ranks, last, expected)
        in <(Map<String, int>, Module?, Module?)>[
          ({}, null, null),
          ({'chain': 1}, null, Module.chain),
          ({'chain': 3, 'pierce': 2}, null, Module.chain),
          ({'chain': 2, 'pierce': 2}, null, Module.pierce),
          ({'chain': 1, 'pierce': 3}, Module.chain, Module.chain),
        ]) {
      final p = Progress()
        ..towers[gun] = 10
        ..modules.addAll(ranks);
      if (last != null) p.lastModules[gun] = last;
      final g = battle(gun, progress: p), t = g.at(2)!;
      expect(g.preview(3, gun).module, isNull);
      for (int n = 1; n <= 2; n++) {
        expect([t.battleLevel, t.module, t.rank], [n, null, 0]);
        expect(g.switchModule(2, Module.pierce), isFalse);
        expect(g.upgrade(2), isTrue);
        g.steps(hz);
      }
      expect([t.module, t.rank], [expected, ranks[expected?.name] ?? 0]);
      if (ranks.length < 2) expect(g.switchModule(2, Module.pierce), isFalse);
    }
  });

  test('Đổi miễn phí, ngừng đúng một giây, độc lập, bán và xây lại', () {
    final g = battle(gun);
    final a = promote(g);
    g.build(3, gun);
    final b = promote(g, 3);
    final energy = g.energy, count = g.commands.length;
    expect(g.switchModule(2, Module.pierce), isFalse);
    expect(g.switchModule(2, Module.twin), isFalse);
    expect(g.issue(Order.switchModule, 2, -1), isFalse);
    expect(g.switchModule(2, Module.chain), isTrue);
    expect(
      [g.commands.length, g.energy, a.offline, a.module, b.module],
      [count + 1, energy, hz, Module.chain, Module.pierce],
    );
    put(g, RobotType.heavy, 1);
    g.steps(hz - 1);
    expect(g.switchModule(2, Module.pierce), isFalse);
    g.step();
    expect([a.offline, a.damage], [0, 0]);
    g.step();
    expect(a.damage, greaterThan(0));
    g.build(5, gun);
    expect(promote(g, 5).module, Module.chain);
    expect(g.sell(2), isTrue);
    expect(g.build(2, gun), isTrue);
    expect([g.at(2)!.battleLevel, g.at(2)!.module], [1, null]);
  });

  test('Tháp ghép không nhận module', () {
    const f = Fusion.rain;
    final p = Progress()
      ..chapter = 24
      ..recipes.add(f)
      ..modules['surge'] = 3
      ..modules['capacitor'] = 1;
    for (var i = 1; i <= 115; i++) {
      p.stars[i] = 2;
    }
    for (final t in TowerType.values) {
      if (!p.owns(t)) continue;
      p.towers[t] = 10;
      p.ammo[t] = 5;
      p.apex[t] = Apex.of(t).first;
    }
    final g =
        Game(
            field,
            seed: 1,
            battleModules: true,
            level: 116,
            progress: p,
            loadout: Loadout(towers: [], skills: [], fusion: f),
          )
          ..energy = 1000
          ..buildFusion(2)
          ..start();
    expect(g.at(2)!.modulePower, 1.0);
    expect(promote(g).module, isNull);
    expect(g.at(2)!.modulePower, 1.0);
    expect(g.switchModule(2, Module.capacitor), isFalse);
  });

  test('Nhện tơ trói sau khi đổi, giữ đủ hai giây', () {
    final g = battle(gun), t = promote(g);
    expect(g.switchModule(2, Module.chain), isTrue);
    herd.put(g, Herd.spider, born: g.tick - 4 * hz, hp: 5000);
    g.step();
    expect(t.offline, 2 * hz - 1);
    expect(g.switchModule(2, Module.pierce), isFalse);
    g.steps(2 * hz - 2);
    expect(t.offline, 1);
    expect(g.switchModule(2, Module.pierce), isFalse);
    g.step();
    expect(g.switchModule(2, Module.pierce), isTrue);
  });

  test('Xả Tụ điện và bắt đầu lại chu kỳ Đóng băng', () {
    final coil = battle(TowerType.coil), c = promote(coil);
    coil.switchModule(2, Module.capacitor);
    coil.steps(hz);
    c.charge = 45;
    expect(coil.switchModule(2, Module.surge), isTrue);
    coil.steps(hz);
    expect(coil.switchModule(2, Module.capacitor), isTrue);
    expect(c.charge, 0);
    final g = battle(TowerType.ice), t = promote(g);
    final r = put(g, RobotType.heavy, 2, y: 9);
    g.steps(8 * hz);
    expect(r.frozen, greaterThan(0));
    g.steps(2 * hz);
    expect(g.switchModule(2, Module.brittle), isTrue);
    expect(t.iceTicks, 0);
    g.steps(hz);
    expect(g.switchModule(2, Module.freeze), isTrue);
    g.steps(9 * hz - 1);
    expect(r.frozen, 0);
    g.step();
    expect(r.frozen, greaterThan(0));
  });

  test('Đạn cháy chỉ phối hợp khi gắn, lửa cũ giữ đúng cấp', () {
    final p = Progress()..modules.addAll({'cluster': 3, 'fire': 1});
    final g = battle(TowerType.cannon, partner: gun, progress: p);
    final t = promote(g);
    expect(g.switchModule(2, Module.fire), isTrue);
    g.steps(hz);
    final r = put(g, RobotType.heavy, 2);
    g.step();
    expect(r.shredded, isTrue);
    expect(g.switchModule(2, Module.cluster), isTrue);
    final before = r.hp;
    g.steps(hz);
    expect(r.hp, before - 5);
    expect(r.shredded, isTrue);
    g.robots.clear();
    t.reload = 0;
    final fresh = put(g, RobotType.heavy, 2);
    g.step();
    expect(fresh.burnTicks, 0);
    expect(fresh.shredded, isFalse);
  });

  test('Laser phá màng bật tắt theo từng tháp', () {
    final g = battle(TowerType.beam, partner: TowerType.coil);
    promote(g);
    final r = put(g, RobotType.heavy, 2)
      ..charged = true
      ..shield = 10000000;
    g.step();
    final first = g.bonus[Combo.ion]!;
    expect(first, greaterThan(0));
    expect(g.switchModule(2, Module.split), isTrue);
    g.steps(hz + 2);
    expect(g.bonus[Combo.ion], first);
    expect(g.switchModule(2, Module.ion), isTrue);
    g.steps(hz + 2);
    expect(g.bonus[Combo.ion], greaterThan(first));
    expect(r.shield, greaterThan(0));
  });

  test('Tên lạ và sai chủ bị bỏ qua, lưu v10 cũ vẫn mở', () {
    final p = Progress()..modules['chain'] = 1;
    final raw = jsonDecode(p.encode()) as Map;
    expect(raw['schema'], 10);
    expect(Progress.decode(p.encode()).lastModules, isEmpty);
    raw['lastModules'] = {
      'cannon': 'chain',
      'unknown': 'fire',
      'gun': 'unknown',
    };
    expect(Progress.decode(jsonEncode(raw)).lastModules, isEmpty);
    p.lastModules[gun] = Module.chain;
    expect(Progress.decode(p.encode()).lastModules, p.lastModules);
  });

  test('Phát lại 11 có bầy và 12 có đổi, Đánh tiếp giữ lựa chọn', () {
    for (final fresh in [false, true]) {
      final p = Progress()
        ..modules.addAll({'pierce': 2, 'chain': 3})
        ..passives[Passive.battery] = 5;
      final g =
          Game(
              field,
              seed: 1,
              level: 26,
              battleModules: fresh,
              progress: p,
              loadout: Loadout(
                towers: [gun],
                skills: [],
                modules: {gun: 'pierce'},
              ),
            )
            ..build(2, gun)
            ..start();
      expect(g.at(2)!.module, fresh ? null : Module.pierce);
      final t = promote(g);
      expect(g.switchModule(2, Module.chain), fresh);
      g.steps(120 * hz);
      expect(g.phase, Phase.won);
      final data = jsonDecode(record(g));
      expect([data['rules'], data['herdShare']], [fresh ? 12 : 11, 35]);
      final copy = replay(field, record(g));
      expect(
        [copy.stars, copy.wall, copy.at(2)!.module, copy.energy],
        [g.stars, g.wall, t.module, g.energy],
      );
      if (!fresh) expect([g.stars, g.wall], [3, 1000]);
      expect(g.extend(), isTrue);
      expect(g.at(2)!.module, fresh ? Module.chain : Module.pierce);
    }
  });
}
