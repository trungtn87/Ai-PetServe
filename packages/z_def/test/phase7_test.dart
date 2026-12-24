import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

import 'core_rules_test.dart' show put, sandbox;
import 'helpers.dart';
import 'progression_test.dart' show Store;

const gun = TowerType.gun,
    cannon = TowerType.cannon,
    ice = TowerType.ice,
    aa = TowerType.antiAir,
    beam = TowerType.beam,
    coil = TowerType.coil,
    mortar = TowerType.mortar;

Progress won(int count) {
  final p = Progress();
  for (int i = 1; i <= count; i++) {
    p.stars[i] = 2;
  }
  return p;
}

Game duel(Apex a, {int rank = 0}) {
  final t = a.owner;
  final p = won(15)..parts = 600;
  for (final type in TowerType.values) {
    p.towers[type] = 10;
  }
  p.ammo[t] = 5;
  expect(p.choose(a), isTrue);
  if (rank > 0) p.refined[t] = rank;
  return Game(
      sandbox().scenario,
      seed: 1,
      progress: p,
      loadout: Loadout(towers: [t], skills: [Skill.strike]),
    )
    ..build(2, t)
    ..start();
}

Robot target(
  Game game,
  int col, {
  double y = 10,
  RobotType type = RobotType.soldier,
  int hp = 10000,
}) {
  final r = Robot(100 + game.robots.length, type, col, health: hp)
    ..distance = (y * units).round();
  game.robots.add(r);
  return r;
}

double loss(Robot r) => r.maxHp - r.hp + r.fraction / 1000;

void main() {
  test('Từng tháp cần cả bài thắng và thân cha, lưu lại không tự mở', () {
    expect(Progress().opened, {gun, cannon});
    for (final (t, gate, parent, need) in [
      (ice, 1, cannon, 2),
      (aa, 3, gun, 3),
      (beam, 4, ice, 3),
      (coil, 10, beam, 4),
      (mortar, 15, cannon, 5),
      (TowerType.spore, 60, mortar, 4),
      (TowerType.vine, 85, gun, 6),
      (TowerType.swamp, 115, ice, 6),
    ]) {
      final p = won(gate - 1)..towers[parent] = need;
      expect(p.owns(t), isFalse);
      p.towers[parent] = need - 1;
      p.stars[gate] = 2;
      expect(Progress.decode(p.encode()).owns(t), isFalse);
      p.towers[parent] = need;
      expect(Progress.decode(p.encode()).owns(t), isTrue);
    }
  });
  test('Thân, đạn, hai module, đỉnh và tinh luyện của cả mười nhánh', () {
    for (final t in TowerType.values) {
      final p = won(115)..parts = 100000;
      for (final parent in TowerType.values) {
        p.towers[parent] = 6;
      }
      p.towers[t] = 1;
      final branch = catalog.where((u) => u.tower == t).toList();
      expect(branch.map((u) => u.body), [0, 2, 4, 6]);
      for (int n = 1; n <= 10; n++) {
        expect(p.level(t), n);
        for (final u in branch) {
          expect(u.unlocked(p), n >= u.body);
          if (n < u.body) expect(u.buy(p), isFalse);
        }
        expect(p.choose(Apex.of(t).first), isFalse);
        if (n == 9) {
          p.ammo[t] = 5;
          expect(p.choose(Apex.of(t).first), isFalse);
          p.ammo[t] = 4;
        }
        expect(branch.first.buy(p), n < 10);
      }
      expect(branch[1].buy(p), isTrue);
      expect(p.refine(t), isFalse);
      final a = Apex.of(t).first, b = Apex.of(t).last;
      p.parts = 599;
      expect(p.choose(a), isFalse);
      p.parts = 1399;
      expect(p.choose(a), isTrue);
      expect(p.parts, 799);
      expect(p.choose(a), isFalse);
      expect(p.refine(t), isTrue);
      expect(p.choose(b), isFalse);
      p.parts++;
      expect(p.choose(b), isTrue);
      final copy = Progress.decode(p.encode());
      expect(copy.parts, 0);
      expect(copy.apex, {t: b});
      expect(copy.refined, {t: 1});
    }
  });
  test(
    '4038 giữ cả tháp chưa nâng, cấp, đạn, module dưới mốc và bài cũ',
    () async {
      final old = won(17)
        ..chapter = 4
        ..parts = 1234
        ..towers[gun] = 2
        ..ammo[aa] = 4
        ..modules['twin'] = 3;
      final templates = loadTemplates(maps: false),
          economy = loadChapter().last;
      final map = jsonDecode(old.encode()) as Map..remove('legacy');
      final saved = freezeScenario(templates[2].generate(18, economy))
        ..remove('limit')
        ..remove('challenge');
      map['generated'] = {'18': saved};
      final store = Store()..data = jsonEncode(map);
      final c = await Campaign.open(store);
      expect(c.corrupt, isFalse);
      c.progress.prepare(templates, economy);
      await c.save();
      final p = (await Campaign.open(store)).progress;
      expect(p.parts, 1234);
      expect(p.opened, containsAll(TowerType.values.take(7)));
      expect(p.towerLimit, 5);
      expect(p.towers, old.towers);
      expect(p.ammo, old.ammo);
      expect(p.modules, old.modules);
      expect(p.generated[18]!.challenge, isNotNull);
      expect(freezeScenario(p.generated[18]!)..remove('challenge'), saved);
      final kit = Loadout(towers: [aa], skills: [], modules: {aa: 'twin'});
      expect(kit.allowed(p, catalog), isTrue);
      expect(
        Game(economy, progress: p, loadout: kit, seed: 1).preview(2, aa).rank,
        3,
      );
    },
  );
  test('Giá nguyên kể cả bậc cao, Băng, sát thương, Tường và thưởng', () {
    expect([0, 1, 2, 3, 128, 129, 1000000000].map(refinePrice), [
      500,
      560,
      627,
      702,
      997417322,
      maxRefinePrice,
      maxRefinePrice,
    ]);
    final p = duel(Apex.rapid, rank: 1000000000).progress
      ..parts = 2 * maxRefinePrice;
    expect(p.refine(gun), isTrue);
    expect(p.refine(null), isFalse);
    p.passives[Passive.wall] = 5;
    expect(p.refine(null), isTrue);
    expect(p.parts, maxRefinePrice - 500);
    final g = Game(sandbox().scenario, progress: p, seed: 1);
    expect(g.progress.refinement(gun), 1000000001);
    expect(g.maxWall, 1530);
    final combat = duel(Apex.rapid, rank: 2);
    expect(combat.towers.single.factor, closeTo(1.9 * 1.06, .00001));
    expect(duel(Apex.linger, rank: 14).slow, 74);
    expect(duel(Apex.linger, rank: 15).slow, 75);
    final chilled = duel(Apex.linger, rank: 18);
    expect(chilled.slow, 75);
    expect(chilled.progress.iceHold, 2 * hz + 9);
    for (final (level, reward) in [
      (55, 100),
      (56, 102),
      (60, 102),
      (61, 104),
      (300, 198),
    ]) {
      expect(
        won(level - 1)
            .finish(level: level, earnedStars: 1, killsReward: 0, waves: 1)
            .parts,
        reward,
      );
    }
  });
  test('Liên thanh và Nòng xuyên', () {
    final g = duel(Apex.rapid);
    final front = target(g, 2);
    g.steps(hz);
    expect(loss(front), closeTo(7 * 8 * 1.9, .001));
    final other = duel(Apex.through);
    final group = [
      for (int i = 0; i < 3; i++) target(other, 2, y: 11 - i.toDouble()),
    ];
    other.step();
    expect(group.map(loss), [15.2, 15.2, 0]);
  });
  test('Pháo nặng và Song pháo', () {
    final g = duel(Apex.heavy);
    final r = target(g, 2);
    g.step();
    expect(loss(r), 142.5);
    expect(g.towers.single.reload, 59);
    final other = duel(Apex.doubleShot);
    final a = target(other, 1), b = target(other, 4);
    other.step();
    expect([loss(a), loss(b)], [95, 95]);
  });
  test('Băng lâu và Băng vỡ lan một ô', () {
    final g = duel(Apex.linger);
    final r = target(g, 2);
    g.step();
    g.sell(2);
    g.steps(60);
    expect(r.slowed, isTrue);
    g.step();
    expect(r.slowed, isFalse);
    final other = duel(Apex.shatter);
    final victim = put(other, RobotType.soldier, 4, y: 10.1);
    final near = target(other, 5, y: 10.1), far = target(other, 6, y: 10.1);
    other.step();
    expect(near.slowed, isFalse);
    expect(other.strike(victim.row), isTrue);
    other.step();
    expect(near.slowed, isTrue);
    expect(far.slowed, isFalse);
  });
  test('Tên lửa dò trúng Bay và Chạy, Lưới chặn đủ ba phát', () {
    final g = duel(Apex.homing);
    final r = target(g, 2, type: RobotType.flying);
    g.step();
    expect(loss(r), 79.8);
    final fast = duel(Apex.homing);
    final runner = target(fast, 2, type: RobotType.runner);
    fast.step();
    expect(loss(runner), 23.94);
    final net = duel(Apex.net);
    final air = target(net, 2, type: RobotType.flying);
    final ground = Tower(2, cannon);
    net.steps(40);
    expect(ground.covers(air), isFalse);
    net.step();
    expect(ground.covers(air), isTrue);
    net.sell(2);
    net.steps(89);
    expect(ground.covers(air), isTrue);
    net.step();
    expect(ground.covers(air), isFalse);
  });
  test('Hội tụ tích gấp đôi, Tia quét đúng giây thứ 3', () {
    final g = duel(Apex.focus);
    final r = target(g, 2);
    g.steps(hz);
    expect(g.towers.single.exposure[r.id]!.power, 2 * 28 * hz);
    final other = duel(Apex.sweep);
    final side = target(other, 3);
    other.steps(89);
    expect(loss(side), 0);
    other.step();
    expect(loss(side), 38);
  });
  test('Bão sét 5×5, Điện xích bốn lần giảm dần', () {
    final g = duel(Apex.storm);
    target(g, 2);
    final near = target(g, 4, y: 8), far = target(g, 5);
    g.step();
    expect([loss(near), loss(far)], [47.5, 0]);
    final other = duel(Apex.arc);
    target(other, 1);
    final group = [for (int i = 3; i <= 7; i++) target(other, i)];
    other.step();
    expect(group.map(loss), [38, 30.4, 24.32, 19.456, 0]);
  });
  test('Cối xa đánh hàng 5–14 và Cối cháy theo ô đúng 4 giây', () {
    final g = duel(Apex.range);
    expect(
      [
        for (int i = 0; i <= 10; i++)
          g.towers.single.covers(target(g, 2, y: i.toDouble())),
      ],
      [...List.filled(10, true), false],
    );
    final other = duel(Apex.flame);
    target(other, 2, y: 2.1);
    other.step();
    other.sell(2);
    final next = target(other, 2, y: 2.1)..frozen = 150;
    final side = target(other, 3, y: 2.1)..frozen = 150;
    other.steps(120);
    expect(loss(next), 40);
    expect(loss(side), 0);
    other.steps(20);
    expect(loss(next), 40);
  });
  test(
    'Hạn chế theo seed, đúng lịch, không cấm cách trị duy nhất và luôn còn đồ',
    () {
      final templates = loadTemplates(maps: false),
          economy = loadChapter().last;
      final seen = <String>{};
      final second = <bool>{};
      for (int n = 6; n <= 300; n++) {
        final c = chapterOf(n), stage = stageOf(n);
        final template = templates[(c - 2) % 10];
        final s = template.generate(n, economy);
        // Biến thể cấm tháp chương xa dùng chung chỗ giới hạn, kiểm riêng.
        final rule = s.has(Variant.ban) ? null : s.limit;
        if (c < 4 ||
            stage == 1 ||
            stage == 4 ||
            stage == 5 ||
            c < 12 && stage == 2) {
          expect(rule, isNull);
        }
        if (c >= 4 && stage == 3) expect(rule, isNotNull);
        if (c >= 12 && stage == 2) second.add(rule != null);
        expect(thawScenario(freezeScenario(s)).limit?.code, s.limit?.code);
        if (rule == null) continue;
        seen.add(rule.code);
        for (final open in [
          {gun},
          {gun, cannon, aa},
          TowerType.values.toSet(),
        ]) {
          final l = template.drawLimit(n, open)!;
          expect(l.allows(l.suggest(open, 5)), isTrue);
          if (template.main.contains(RobotType.flying)) {
            expect(l.banned, isNot(aa));
          }
          if (template.main.contains(RobotType.heavy) && open.length == 3) {
            expect(l.banned, isNot(cannon));
          }
        }
      }
      expect(second, hasLength(2));
      expect(seen, containsAll(['three', 'kinetic', 'explosive', 'energy']));
      expect(seen.any((s) => TowerType.values.any((t) => t.name == s)), isTrue);
      expect(const TowerLimit.three().allows([aa, gun, cannon, ice]), isFalse);
      expect(
        const TowerLimit.only(TowerGroup.kinetic).allows([gun, aa, ice]),
        isTrue,
      );
      expect(
        const TowerLimit.only(TowerGroup.kinetic).allows([gun, ice, cannon]),
        isFalse,
      );
    },
  );
}
