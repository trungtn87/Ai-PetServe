import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

const gun = TowerType.gun, cannon = TowerType.cannon, coil = TowerType.coil;
Progress garden(int chapter) {
  final p = Progress()..chapter = chapter;
  for (int i = 1; i <= (chapter - 1) * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 10;
    p.ammo[t] = 5;
    if (p.owns(t)) p.apex[t] = Apex.of(t).first;
  }
  return p;
}

void main() {
  test('Bản thật từ mã 4040 giữ tiến trình và mở ô theo chương đã thắng', () {
    final raw = File('${packageRoot()}/test/fixtures/save_4040.json')
        .readAsStringSync();
    final p = Progress.decode(raw);
    expect(jsonDecode(p.encode()), {'schema': 10, ...jsonDecode(raw) as Map});
    expect(p.sockets, 2);
    expect(p.decoded(Mutation.flank), isTrue);
    expect(p.showDamage, isTrue);
    expect(p.mastery, isEmpty);
    expect(p.resistance, isEmpty);
    expect(p.recipes, isEmpty);
  });
  test('Thực thi bốn chiêu Nữ chúa và phát lại cả thời gian hiệu lực', () {
    for (final move in QueenMove.values) {
      final level = Iterable.generate(
        49,
        (i) => (12 + i) * 5,
      ).firstWhere((n) => QueenMove.at(n).first == move);
      const scenario = Scenario([[]], 10, {}, boss: true);
      final game = Game(scenario, seed: 9, level: level);
      game.build(2, gun);
      game.build(5, gun);
      game.start();
      game.step();
      final core = game.mother!.core;
      switch (move) {
        case QueenMove.eggs:
          expect(
            game.robots.where((r) => r.type == RobotType.swarm),
            hasLength(10),
          );
        case QueenMove.film:
          expect(game.robots.every((r) => r.shield == 60000), isTrue);
        case QueenMove.dive:
          expect(core.hidden, 3 * hz);
          game.steps(3 * hz - 1);
          expect(core.submerged, isTrue);
          game.step();
          expect(core.submerged, isFalse);
        case QueenMove.venom:
          expect(game.at(2)!.venom, 0);
          expect(game.at(5)!.venom, 2 * hz - 1);
          game.steps(2 * hz - 1);
          expect(game.at(5)!.venom, 0);
      }
      final copy = replay(scenario, record(game));
      expect(copy.queenMoves, game.queenMoves);
      expect(
        copy.robots.map((r) => [r.type, r.shield, r.distance, r.submerged]),
        game.robots.map((r) => [r.type, r.shield, r.distance, r.submerged]),
      );
    }
  });
  test('Ngọc và lịch sử sai không được âm thầm ghi đè', () {
    final base = jsonDecode(garden(12).encode()) as Map;
    for (final invalid in [
      {
        'mounted': {
          'gun': [
            ['speed', '1', null],
            ['damage', '2', null],
          ],
        },
      },
      {
        'resistance': {'gun': 4},
      },
      {
        'victories': List.filled(6, {'gun': 0}),
      },
      {
        // Chưa có Bể axit.
        'recipes': ['toxicSwamp'],
      },
      {
        'mastery': {
          'gun': {
            'points': '0',
            'level': 2,
            'selected': [0, 0],
          },
        },
      },
      {
        'gems': [
          ['hunter', '30', null],
        ],
      },
    ]) {
      expect(
        () => Progress.decode(jsonEncode({...base, ...invalid})),
        throwsFormatException,
      );
    }
  });
  test('Hai mốc thưởng độc lập, đúng bậc, cùng seed khi chơi lại', () {
    for (final (chapter, rank) in [
      (11, 0),
      (12, 1),
      (21, 1),
      (22, 2),
      (31, 2),
      (32, 3),
      (41, 3),
      (42, 4),
      (51, 4),
      (52, 5),
      (80, 5),
    ]) {
      final n = chapter * 5;
      final p = garden(chapter);
      for (int i = n - 4; i < n; i++) {
        p.stars[i] = 1;
      }
      final copy = Progress.decode(p.encode());
      void complete(Progress p, int stars) =>
          p.finish(level: n, earnedStars: stars, killsReward: 0, waves: 4);
      complete(p, 0);
      expect(p.gems, isEmpty);
      complete(p, 1);
      complete(p, 2);
      expect(p.gems, hasLength(rank == 0 ? 0 : 1));
      complete(p, 3);
      complete(p, 3);
      complete(copy, 3);
      expect(p.gems, hasLength(rank == 0 ? 0 : 2));
      expect(p.gems.map((g) => g.toJson()), copy.gems.map((g) => g.toJson()));
      for (final g in p.gems) {
        expect(g.rank, BigInt.from(rank));
      }
    }
    expect({
      for (int i = 60; i <= 300; i += 5) Gem.drop(i, 0).kind,
    }, GemKind.values.toSet());
  });

  test(
    'Ô theo chương, tháo miễn phí, ghép đúng quái và bậc lớn hơn 64 bit',
    () {
      for (final (c, count) in [
        (11, 0),
        (12, 1),
        (21, 1),
        (22, 2),
        (31, 2),
        (32, 3),
      ]) {
        final p = garden(c);
        for (int i = 0; i <= count; i++) {
          final g = Gem(GemKind.range, BigInt.from(99));
          p.gems.add(g);
          expect(p.equip(gun, g), i < count);
        }
        if (count > 0) {
          expect(Enhancements(p, gun).range, 10);
          expect(p.detach(gun, p.mounted[gun]!.first), isTrue);
          expect(p.parts, 0);
        }
      }
      final n = BigInt.one << 128;
      final p = garden(32);
      Gem hunter() => Gem(GemKind.hunter, n, RobotType.digger);
      p.gems.addAll([
        hunter(),
        hunter(),
        Gem(GemKind.hunter, n, RobotType.heavy),
        Gem(GemKind.hunter, n + BigInt.one, RobotType.digger),
      ]);
      expect(p.combine(p.gems.first), isFalse);
      p.gems.add(hunter());
      expect(p.combine(p.gems.first), isTrue);
      expect(p.gems, hasLength(3));
      final copy = Progress.decode(p.encode());
      expect(copy.gems.last.rank, n + BigInt.one);
      expect(copy.gems.last.prey, RobotType.digger);
    },
  );
  test('Đủ sáu tác dụng ngọc và giữ phần lẻ giữa các loạt', () {
    final p = garden(32);
    for (final kind in GemKind.values) {
      final g = Gem(
        kind,
        BigInt.two,
        kind == GemKind.hunter ? RobotType.flying : null,
      );
      p.gems.add(g);
      p.equip(kind.index < 3 ? gun : cannon, g);
    }
    final a = Enhancements(p, gun), b = Enhancements(p, cannon);
    expect(
      [
        a.damage,
        a.speed,
        a.range,
        b.pierce,
        b.splash,
        b.bonus(Robot(1, RobotType.flying, 2)),
        b.bonus(Robot(2, RobotType.runner, 2)),
      ],
      [8, 6, 2, 4, 10, 16, 0],
    );
    final tower = Tower(2, gun, enhancements: a);
    expect(
      List.generate(106, (_) => tower.nextReload()).reduce((a, b) => a + b),
      600,
    );
  });
  test('Bậc cực cao vẫn bắn, không tràn khi áp dụng cùng lúc ba ngọc', () {
    final p = garden(32);
    final n = BigInt.one << 128;
    p.mounted[gun] = [
      Gem(GemKind.damage, n),
      Gem(GemKind.speed, n),
      Gem(GemKind.hunter, n, RobotType.heavy),
    ];
    final game = Game(singleSoldierWaves(), seed: 1, level: 156, progress: p);
    game.build(2, gun);
    game.start();
    game.robots.add(Robot(101, RobotType.heavy, 2)..distance = 10 * units);
    game.step();
    expect(game.kills[RobotType.heavy], 1);
    expect(game.towers.single.nextReload(), 1);
    expect(game.progress.mounted[gun]!.first.rank, n);
  });
  test(
    '5 trận thắng, mốc 40%, tăng và hạ từng bậc, thưởng ngoài hai tháp đầu',
    () {
      final p = garden(12);
      final stats = MatchStats()
        ..damage.addAll({gun: 400, cannon: 350, coil: 250});
      void record() => p.wonBattle(stats, earn: true);
      for (int i = 0; i < 4; i++) {
        record();
      }
      expect(p.resistance, isEmpty);
      record();
      expect(p.resistance, {'gun': 1});
      record();
      expect(p.resistance, {'gun': 2});
      expect(p.mastery[coil]!.points, BigInt.from(5 * 250 + 375));
      expect(p.mastery[gun]!.points, BigInt.from(6 * 400));
      record();
      record();
      expect(p.resistance, {'gun': 3});
      final copy = Progress.decode(p.encode());
      copy.finish(
        level: 56,
        earnedStars: 0,
        killsReward: 0,
        waves: 1,
        stats: MatchStats(),
      );
      expect(copy.victories, p.victories);
      for (int i = 2; i >= 0; i--) {
        copy.wonBattle(MatchStats()..damage[coil] = 1000, earn: true);
        expect(copy.resistance['gun'] ?? 0, i);
      }
      expect(copy.victories, hasLength(5));
      expect(copy.resistance['coil'], 3);
    },
  );
  test('78 đặc tính, giữ lượt, không lặp, sau cấp 6 mỗi cấp thêm 1%', () {
    expect(
      talents.values.expand((v) => v).map((t) => t.name).toSet(),
      hasLength(78),
    );
    for (final t in TowerType.values) {
      final p = garden(12);
      final m = p.mastery[t] = Mastery()..earn(1999999, false);
      expect(m.level, 0);
      m.earn(1, false);
      expect(m.level, 1);
      expect(m.threshold, BigInt.from(2600000));
      while (m.level < 8) {
        m.earn(m.threshold.toInt(), false);
      }
      final copy = Progress.decode(p.encode());
      final saved = copy.mastery[t]!;
      expect(saved.pending, 6);
      expect(saved.offers(t), m.offers(t));
      for (int left = 6; left > 0; left--) {
        final choices = saved.offers(t);
        expect(choices, hasLength(left.clamp(1, 3)));
        expect(choices.where(saved.selected.contains), isEmpty);
        expect(saved.choose(t, choices.last), isTrue);
        expect(saved.choose(t, choices.last), isFalse);
      }
      expect(saved.offers(t), isEmpty);
      final upgrades = Enhancements(Progress.decode(copy.encode()), t);
      expect(upgrades.skills, hasLength(6));
      expect(upgrades.damage, upgrades.skills.contains(Trait.damage) ? 7 : 2);
    }
  });
  test('Đủ 13 cặp sợ/chịu, trung tính với chúa, ghép lấy hệ số tốt hơn', () {
    const pairs = [
      (Element.dat, Element.gio),
      (Element.cay, Element.nuoc),
      (Element.lua, Element.cay),
      (Element.sam, Element.dat),
      (Element.gio, Element.dat),
      (Element.nuoc, Element.anhSang),
      (Element.sam, Element.nuoc),
      (Element.anhSang, Element.lua),
      (Element.nuoc, Element.lua),
      (Element.lua, Element.nuoc),
      (Element.doc, Element.dat),
      (Element.gio, Element.doc),
      (Element.doc, Element.cay),
    ];
    for (final r in RobotType.values) {
      final (weak, strong) = pairs[r.index];
      for (final e in Element.values) {
        expect(
          r.modifier(e),
          e == weak
              ? 25
              : e == strong
              ? -25
              : 0,
        );
      }
    }
    final tower = Tower(2, cannon, fusion: Fusion.grove);
    expect(tower.affinity(BossPart(1, 4, 3000, 0)), 0);
    expect(tower.affinity(Robot(1, RobotType.runner, 2)), 25);
    expect(tower.affinity(Robot(1, RobotType.heavy, 2)), 0);
  });
  test('Sát thương thực và số nổi sau khắc chế và kháng', () {
    for (final (type, mod, damage) in [
      (RobotType.runner, 25, 7000),
      (RobotType.heavy, -25, 1575),
      (RobotType.soldier, 0, 5600),
    ]) {
      final p = Progress()..resistance['gun'] = 3;
      final game = Game(
        singleSoldierWaves(),
        seed: 1,
        level: 1,
        progress: p,
        effects: true,
      );
      game.build(2, gun);
      game.start();
      game.robots.add(Robot(100, type, 2)..distance = 10 * units);
      game.step();
      expect(game.numbers.single.amount, damage);
      expect(game.numbers.single.modifier, mod);
    }
  });
  test('Mở công thức một lần, kiểm từng nguyên liệu và giới hạn ô', () {
    const recipe = Fusion.grove;
    final p = garden(11)..parts = 1500;
    expect(p.learn(recipe), isFalse);
    for (int i = 51; i <= 55; i++) {
      p.stars[i] = 2;
    }
    p.apex.remove(gun);
    expect(p.learn(recipe), isFalse);
    p.apex[gun] = Apex.rapid;
    p.parts--;
    expect(p.learn(recipe), isFalse);
    p.parts++;
    // Bài sinh từ trước nên mười một bài trùm đã thắng đều cho lõi Nữ chúa.
    p.spentCores[BossKind.queen] = 9;
    expect(p.learn(recipe), isFalse);
    p.spentCores[BossKind.queen] = 8;
    expect(p.learn(recipe), isTrue);
    expect(p.parts, 0);
    expect(p.cores(BossKind.queen), 0);
    expect(Progress.decode(p.encode()).recipes, {recipe});
    p
      ..parts = 1500
      ..spentCores.clear();
    expect(p.learn(recipe), isFalse);
    final load = Loadout(towers: [gun, cannon], skills: [], fusion: recipe);
    expect(load.size, 3);
    expect(load.legal(p, const TowerLimit.three()), isTrue);
    expect(load.legal(p, const TowerLimit.ban(gun)), isFalse);
    expect(
      Loadout(towers: [gun], skills: [], fusion: Fusion.lava).legal(p, null),
      isFalse,
    );
    expect(
      () =>
          Loadout(towers: TowerType.values.take(5), skills: [], fusion: recipe),
      throwsArgumentError,
    );
    final game = Game(
      singleSoldierWaves(),
      seed: 5,
      level: 106,
      progress: p,
      loadout: load,
    );
    game.energy = 600;
    expect(game.buildFusion(2), isTrue);
    expect(game.buildFusion(3), isFalse);
    expect(game.build(3, cannon), isTrue);
    expect(game.build(5, gun), isTrue);
    final restored = Loadout.fromJson(load.toJson());
    expect(restored.fusion, recipe);
    expect(restored.towers, {gun, cannon});
  });
  for (final f in Fusion.values) {
    test('${f.label} · hiệu ứng, sát thương và phát lại', () {
      final p = garden(24)..recipes.add(f);
      final scenario = Scenario(
        [
          [(tick: 0, column: 2, type: RobotType.heavy)],
        ],
        10,
        loadScenario().rewards,
        hpPercent: 500,
      );
      final game = Game(
        scenario,
        seed: 7,
        level: 106,
        progress: p,
        effects: true,
        loadout: Loadout(towers: [f.base, f.other], skills: [], fusion: f),
      );
      expect(game.buildFusion(2), isTrue);
      expect(game.energy, 150 - f.cost);
      game.start();
      while (game.shots.isEmpty && game.tick < 30 * hz) {
        game.step();
      }
      expect(game.shots.first.fusion, f);
      if (f == Fusion.toxicCloud) game.steps(hz);
      expect(game.matchStats.fused[f.name], greaterThan(0));
      final target = game.robots.single;
      switch (f) {
        case Fusion.toxicCloud:
          expect(target.poison, hasLength(4));
        case Fusion.thornPoison:
          expect(target.poison, hasLength(1));
        case Fusion.toxicSwamp:
          expect(target.poison, hasLength(1));
          expect(target.slowed, isTrue);
        case Fusion.lava:
          expect(target.cracked, 3);
          expect(game.fireCells.length, greaterThan(1));
        case Fusion.grove:
          game.step();
          expect(game.stoneAt(2, target.row), isTrue);
          expect(target.smoke, 50);
        case Fusion.snow:
          expect(target.smokeTicks, 3 * hz);
        case Fusion.twister:
          expect(target.burnTicks, 4 * hz);
        case Fusion.light:
          expect(game.towers.single.exposure, isNotEmpty);
        case Fusion.rain:
          expect(game.towers.single.apex, Apex.arc);
        case Fusion.stormEye:
          expect(target.markTicks, greaterThan(0));
        case Fusion.fireMine:
          expect(game.fireCells.length, greaterThan(3));
        case Fusion.venomPack:
          expect(target.poison, isNotEmpty);
      }
      game.steps(90 * hz);
      final copy = replay(scenario, record(game));
      expect(
        [copy.wall, copy.energy, copy.phase, copy.matchStats.toJson()],
        [game.wall, game.energy, game.phase, game.matchStats.toJson()],
      );
    });
  }
  test('Chiêu theo seed mỗi 10 chương, rút đủ bốn chiêu trước khi lặp', () {
    expect(QueenMove.at(55), isEmpty);
    expect(QueenMove.at(59), isEmpty);
    for (int c = 12; c <= 62; c += 10) {
      final moves = QueenMove.at(c * 5);
      expect(moves, hasLength(1 + (c - 12) ~/ 10));
      expect(moves, QueenMove.at(c * 5));
      expect(moves.take(4).toSet(), hasLength(moves.length.clamp(1, 4)));
    }
    expect({
      for (int i = 60; i <= 300; i += 5) QueenMove.at(i).first,
    }, QueenMove.values.toSet());
  });
  test('Ray trượt tính một mẫu mỗi Kẻ chạy điên hoặc quái Đánh sườn', () {
    final p = Progress()..samples[Mutation.flank] = 57;
    final game = Game(singleSoldierWaves(), seed: 1, level: 1);
    game.start();
    for (final (id, type, mutation) in [
      (100, RobotType.runner, null),
      (101, RobotType.runner, Mutation.flank),
      (102, RobotType.soldier, Mutation.flank),
    ]) {
      game.robots.add(
        Robot(id, type, 2, mutation: mutation)..distance = 8 * units,
      );
    }
    game.step();
    expect(game.strike(9), isTrue);
    expect(game.matchStats.samples[Mutation.flank], 3);
    expect(p.decoded(Mutation.flank), isFalse);
    p.finish(
      level: 1,
      earnedStars: 1,
      killsReward: 0,
      waves: 1,
      stats: game.matchStats,
    );
    expect(p.decoded(Mutation.flank), isTrue);
    expect(p.needed(Mutation.armor), 100);
  });
}
