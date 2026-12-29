import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/command.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/storage.dart';

import 'helpers.dart';
import 'ui_test.dart' show MemorySave;

const _scenario = Scenario(
  [
    [(tick: 5000, column: 1, type: RobotType.soldier)],
  ],
  10,
  {RobotType.soldier: 10},
);
Game _game(Set<Doctrine> doctrines, {int count = 4, int level = 26}) => Game(
  _scenario,
  level: level,
  seed: 1,
  zoneMachines: true,
  doctrines: doctrines,
  loadout: Loadout(
    towers: TowerType.values.take(count),
    skills: [Skill.strike],
  ),
)..start();

int hit(Game g, {int row = 1, bool leader = false, bool surged = false}) {
  final r = Robot(1, RobotType.soldier, 1, health: 10000, leader: leader)
    ..distance = (row - 1) * units;
  g.hurt(r, 1000, source: Tower(1, TowerType.gun)..surged = surged);
  return r.maxHp - r.hp;
}

// Dấu vết trận với luật 15, gồm cả nhịp không có lệnh.
int trace(Game g, void Function() think) {
  int value = 1;
  void add(int n) => value = (value * 31 + n) & 0x7fffffff;
  g.start();
  while (!g.over && g.tick < 1200 * hz) {
    think();
    g.step();
    add(g.tick);
    add(g.wall);
    add((g.energy * 100).round());
    add(g.machine!.chargeTicks);
    for (final t in g.towers) {
      add(t.slot);
      add(t.damage);
      add(t.cooldown);
    }
    for (final r in g.robots) {
      add(r.hp);
      add(r.distance);
    }
  }
  return value;
}

void main() {
  final now = DateTime(2026, 12, 28);
  test('Mọi cấp, nhảy nhiều cấp, thêm cấp sau 24', () {
    final c = CommandProgress();
    for (int l = 1; l <= 26; l++) {
      final amount = l >= 24 ? 1740 : 300 + 60 * l;
      expect(c.level, l);
      expect(commandLevel(c.xp).required, amount);
      expect(rewardAt(l) != null, l >= 2 && l <= 24);
      c.earn(amount - 1);
      expect(c.level, l);
      c.earn(1);
      expect(c.level, l + 1);
    }
    expect((CommandProgress()..earn(360 + 420 + 480)).level, 4);
  });
  test('Chiến dịch, Đánh tiếp, đánh giúp, Lái máy, Săn trùm', () {
    final p = Progress(), c = p.command;
    for (int n = 1; n <= 5; n++) {
      p.stars[n] = 3;
    }
    Payout finish(int stars) =>
        p.finish(level: 6, earnedStars: stars, killsReward: 0, waves: 1);
    finish(0);
    expect(c.xp, 40);
    final pay = finish(1);
    expect(c.xp, 140);
    p.clearExtra(6, 1, pay);
    expect(c.xp, 150);
    for (final won in [false, true]) {
      p.finishDeputy(level: 6, killsReward: 0, waves: 1, won: won, now: now);
      expect(c.xp, won ? 180 : 150);
    }
    final run = PilotRun(floor: 1, level: 1, seed: 1);
    expect(() => p.settlePilot(run, now), throwsArgumentError);
    expect(c.xp, 180);
    run.lost = true;
    p.settlePilot(run, now);
    p.settlePilot(run, now);
    expect(c.xp, 220);
    p.settlePilot(PilotRun(floor: 1, level: 1, seed: 2)..won = true, now);
    expect(c.xp, 320);
    c.hunt(3);
    expect(c.xp, 500);
  });
  test('Chốt khi chưa qua đợt nào không cho kinh nghiệm chỉ huy', () {
    final p = Progress(), b = p.areas;
    for (int n = 1; n <= 15; n++) {
      p.stars[n] = 2;
    }
    b.enter(p, (i) => 100 + i);
    for (final e in b.entries.values) {
      e.complete(
        AreaMarks(e.seed, 1000, 450, 10, 1, region: e.region, boss: e.boss),
      );
    }
    b.settle(p, now, run: b.start(1, p));
    expect(p.command.xp, 0);
  });
  test('Chốt khu một lần, tính theo điểm của ván', () {
    final p = Progress(), b = p.areas;
    for (int n = 1; n <= 15; n++) {
      p.stars[n] = 2;
    }
    b.enter(p, (i) => 100 + i);
    for (final e in b.entries.values) {
      e.complete(
        AreaMarks(e.seed, 1000, 450, 10, 1, region: e.region, boss: e.boss),
      );
    }
    final r = b.start(1, p)..wave = 2;
    r.score.above = 2000;
    b.pass(r, p, (i) => 100 + i);
    b.settle(p, now, run: r);
    expect(b.settle(p, now, run: r), isNull);
    expect(p.command.xp, 100);
    b.settle(p, now, run: b.start(1, p)..wave = 2);
    expect(p.command.xp, 140);
    final data = jsonDecode(p.encode()) as Map..remove('command');
    expect(Progress.decode(jsonEncode(data)).command.xp, 1600);
  });
  test('Mở bản lưu cũ v10, ghi lại một lần, bỏ qua trường hỏng', () async {
    final p = Progress();
    for (int n = 1; n <= 6; n++) {
      p.stars[n] = 1;
    }
    p.hangar.floor = 3;
    final data = jsonDecode(p.encode()) as Map..remove('command');
    final store = MemorySave()..value = jsonEncode(data);
    final campaign = await Campaign.open(store);
    final c = campaign.progress.command;
    expect(c.xp, 800);
    expect(c.backfilled, true);
    expect((jsonDecode(store.value!) as Map)['command']['xp'], 800);
    c.earn(40);
    expect(c.toggle(Doctrine.slayer), true);
    expect(c.toggle(Doctrine.range), false);
    expect(c.applyPaint(TowerType.gun, TowerPaint.bronze), true);
    expect(c.applyPaint(TowerType.gun, TowerPaint.gold), false);
    c.backfilled = false;
    await campaign.save();
    final loaded = (await Campaign.open(store)).progress.command;
    expect(loaded.xp, 840);
    expect(loaded.backfilled, false);
    expect(loaded.doctrines, {Doctrine.slayer});
    expect(loaded.paint(TowerType.gun), TowerPaint.bronze);
    for (final bad in [
      42,
      {'xp': 'sai'},
      {
        'xp': 450,
        'doctrines': ['?', 'elite', 'slayer'],
        'paints': {'gun': 'gold', 'beam': '?'},
      },
    ]) {
      data['command'] = bad;
      final copy = Progress.decode(jsonEncode(data));
      expect(copy.stars, p.stars);
      expect(copy.command.paint(TowerType.gun), isNull);
      expect(
        copy.command.doctrines,
        bad is Map && bad['xp'] == 450 ? {Doctrine.slayer} : isEmpty,
      );
    }
  });
  test('Ô thứ hai ở cấp 12, chốt lúc vào trận', () {
    final c = CommandProgress()..earn(11 * 300 + 60 * 66 - 1);
    expect(c.toggle(Doctrine.slayer), true);
    expect(c.toggle(Doctrine.range), false);
    c.earn(1);
    expect(c.toggle(Doctrine.range), true);
    expect(c.toggle(Doctrine.elite), false);
    final g = _game(c.doctrines);
    c.toggle(Doctrine.slayer);
    expect(hit(g, leader: true), 1482);
    expect(_game(c.doctrines, level: 25).doctrines, isEmpty);
  });
  test('Diệt trùm, Đánh xa, Ít mà tinh, Dồn hỏa lực', () {
    final g = _game({Doctrine.slayer});
    expect(hit(g), 950);
    expect(hit(g, leader: true), 1300);
    final boss = Game(
      const Scenario([[]], 10, {}, boss: true),
      seed: 1,
      level: 30,
      doctrines: {Doctrine.slayer},
    )..start();
    final pod = boss.mother!.pods.first;
    boss.hurt(pod, 100, source: Tower(3, TowerType.gun));
    expect(pod.maxHp - pod.hp, 130);
    expect(boss.mother!.core.maxHp - boss.mother!.core.hp, 130);
    final ranged = _game({Doctrine.range});
    expect(hit(ranged, row: 7), 1140);
    expect(hit(ranged, row: 8), 910);
    expect(hit(_game({Doctrine.elite})), 1110);
    expect(hit(_game({Doctrine.elite}, count: 5)), 940);
    final focus = _game({Doctrine.focus});
    expect(hit(focus), 940);
    expect(hit(focus, surged: true), 1550);
  });
  test('Phản công, đúng 90% và 60% không đổi', () {
    final g = _game({Doctrine.counter});
    g.robots.add(Robot(12, RobotType.soldier, 2)..distance = end);
    expect(hit(g), 950);
    g.steps(20 * hz);
    expect(g.wall, 900);
    expect(hit(g), 1000);
    g.steps(60 * hz);
    expect(g.wall, 600);
    expect(hit(g), 1000);
    g.steps(hz);
    expect(hit(g), 1350);
  });
  test('Thợ máy, Bùng liên hồi, Vốn sớm, kỹ năng không nhân', () {
    final g = _game({Doctrine.mechanic, Doctrine.burst}), old = _game({});
    expect(g.machine!.rechargeTicks, 14 * hz);
    for (final s in Skill.values) {
      expect(
        g.stats(s).cooldownTicks,
        (old.stats(s).cooldownTicks * 1.3).round(),
      );
    }
    expect(g.overloadPrice, 55);
    expect(g.build(2, TowerType.gun), true);
    expect(g.overload(2), true);
    expect(g.at(2)!.cooldown, 13 * hz);
    final rich = _game({Doctrine.capital, Doctrine.range});
    expect(rich.energy, old.energy + 70);
    final r = Robot(10, RobotType.soldier, 1, health: 10000);
    rich.robots.add(r);
    rich.strike(1);
    expect(r.maxHp - r.hp, rich.stats(Skill.strike).power);
    rich.hurt(r, 10000);
    expect(rich.energy, old.energy + 70 + 9);
  });
  for (final d in Doctrine.values) {
    test('Luật 16 · ${d.label}', () {
      final p = Progress();
      p.command
        ..earn(30000)
        ..toggle(d);
      final s = loadScenario(),
          deputy = Deputy(p, s, 56),
          plan = deputy.plans.first;
      final g = deputy.open(plan), bot = Deputy.command(g, plan)..think();
      g.start();
      while (!g.over && g.tick < 1200 * hz) {
        bot.think();
        g.step();
      }
      expect(g.over, true);
      final raw = record(g);
      expect(jsonDecode(raw)['rules'], 16);
      final copy = replay(s, raw);
      expect(copy.doctrines, {d});
      expect([copy.wall, copy.stars], [g.wall, g.stars]);
    });
  }
  test('Không mang học thuyết khớp từng nhịp với bản ba hồi', () {
    final deputy = Deputy(Progress(), loadScenario(), 56);
    final plan = deputy.plans.first;
    final game = deputy.open(plan);
    final bot = Deputy.command(game, plan)..think();
    expect(trace(game, bot.think), 1440130509);
    expect([game.tick, game.over, game.stars, game.wall], [6941, true, 0, 0]);
  });
  test('Luật 9–15 không nạp học thuyết', () {
    final a = _game({})..steps(500);
    final data = jsonDecode(record(a)) as Map;
    data['doctrines'] = ['counter'];
    for (int rules = 9; rules <= 15; rules++) {
      data['rules'] = rules;
      expect(replay(_scenario, jsonEncode(data)).doctrines, isEmpty);
    }
  });
}
