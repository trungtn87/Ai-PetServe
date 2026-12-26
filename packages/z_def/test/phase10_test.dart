import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';
import 'save_comparison.dart';
import 'phase9_test.dart' show garden;

const spore = TowerType.spore, vine = TowerType.vine, swamp = TowerType.swamp;

Game arena({
  TowerType? type,
  Weather weather = Weather.clear,
  int seed = 1,
  bool boss = false,
  List<RobotType> pests = const [],
}) {
  final g = Game(
    Scenario(
      [
        [
          for (final pest in pests) (tick: 0, column: 2, type: pest),
          (tick: 60 * hz, column: 2, type: RobotType.soldier),
        ],
      ],
      10,
      {},
      weather: weather,
      boss: boss,
    ),
    seed: seed,
    loadout: Loadout(towers: [type ?? TowerType.gun], skills: [Skill.strike]),
  );
  if (type != null) expect(g.build(2, type), isTrue);
  return g..start();
}

void main() {
  test('Máy phun độc · một cột, cộng lớp qua màng, giáp trừ từng lớp và giữ mốc mỗi giây', () {
    final g = arena(type: spore);
    final heavy = put(g, RobotType.heavy, 2)..shield = 60000;
    final other = put(g, RobotType.soldier, 1, y: 7);
    g.step();
    expect(heavy.poison, hasLength(1));
    expect(other.poison, isEmpty);
    g.steps(hz - 1);
    expect(heavy.hp, 400);
    g.step();
    expect(heavy.hp, 396);
    expect(heavy.shield, 60000);
    expect(heavy.poison, hasLength(2));
    g.steps(4 * hz);
    expect(heavy.poison, hasLength(5));
    expect(heavy.poisonTicks, 4 * hz);
    g.sell(2);
    final hp = heavy.hp;
    g.steps(4 * hz - 1);
    expect(heavy.poison, hasLength(5));
    g.step();
    expect(heavy.hp, hp - 80);
    expect(heavy.poison, isEmpty);
    expect(heavy.shield, 60000);
  });
  test('Quái chết vì độc lan hai lớp sang đúng quái gần nhất', () {
    final g = arena(type: spore);
    final dead = put(g, RobotType.soldier, 2)..hp = 8;
    g.step();
    g.sell(2);
    final far = put(g, RobotType.soldier, 2, y: 9.25);
    final close = put(g, RobotType.soldier, 2, y: 9.8);
    g.steps(hz);
    expect(dead.hp, 0);
    expect(far.poison, isEmpty);
    expect(close.poison, hasLength(2));
  });
  test('Cáp móc · nhanh nhất, trùm, thời gian trói và chu kỳ', () {
    final g = arena(type: vine);
    final slow = put(g, RobotType.heavy, 2);
    final fast = put(g, RobotType.runner, 2, y: 7);
    g.step();
    expect(slow.bound, 0);
    expect(fast.bound, 45);
    final start = fast.distance;
    g.steps(45);
    expect(fast.distance, start);
    g.steps(74);
    expect(fast.hp, 11);
    expect(fast.distance, greaterThan(start));
    g.step();
    expect(fast.hp, 0);
    final queen = arena(type: vine, boss: true);
    queen.mother!.core.distance = 6 * units;
    put(queen, RobotType.runner, 2);
    queen.step();
    expect(queen.mother!.core.bound, 23);
  });
  test('Bể axit · hàng 2–4, chậm 30%, kéo Quái đào đất, bỏ qua quái bay', () {
    final g = arena(type: swamp);
    final d = put(g, RobotType.digger, 1);
    final air = put(g, RobotType.moth, 2);
    final outside = put(g, RobotType.soldier, 4);
    expect(d.submerged, isTrue);
    final t = g.at(2)!;
    expect([t.width, t.top, t.bottom], [3, 11, 13]);
    g.steps(hz);
    expect(d.distance, 10 * units + 735);
    expect(d.hp, 126);
    expect(d.submerged, isFalse);
    expect(d.slowed, isTrue);
    expect(air.hp, 50);
    expect(air.slowed, isFalse);
    expect(outside.hp, 60);
    g.step();
    expect(d.hp, 112);
  });
  test('Rời axit vẫn giữ thời gian Khói mù còn lại', () {
    final g = arena(type: swamp);
    final r = put(g, RobotType.heavy, 2)
      ..smoke = 20
      ..smokeTicks = 90;
    g.step();
    expect(r.mud, 30);
    g.sell(2);
    g.step();
    expect(r.mud, 0);
    expect(r.smokeTicks, 88);
    expect(r.smoke, 20);
    expect(r.slowed, isTrue);
  });
  test('Sáu module và sáu hướng đỉnh có hiệu lực riêng', () {
    for (final rank in [1, 2, 3]) {
      Tower tower(Module m) => Tower(3, m.owner, module: m, rank: rank);
      expect(tower(Module.toxin).factor, 1 + rank * .1);
      expect(tower(Module.spores).reach, 10 + rank);
      expect(tower(Module.barb).factor, 1 + rank * .2);
      expect(tower(Module.silt).factor, 1 + rank * .1);
      final g = arena()..towers.add(tower(Module.knot));
      final target = put(g, RobotType.heavy, 3);
      g.step();
      expect(target.bound, (45 * (1 + .1 * rank)).round());
      final mud = arena(type: swamp);
      mud.towers[0] = tower(Module.bog);
      expect(put(mud, RobotType.heavy, 3).mud, 0);
      mud.step();
      expect(mud.robots.first.mud, 30 + 3 * rank);
    }
    expect(Tower(2, spore, apex: Apex.cap).factor, 1.35);
    expect(Tower(2, vine, apex: Apex.whip).factor, 2);
    expect(Tower(2, swamp, apex: Apex.marsh).width, 5);
    for (final a in [Apex.colony, Apex.bind, Apex.mire]) {
      final g = arena(type: a.owner);
      g.towers[0] = Tower(2, a.owner, apex: a);
      final r = put(g, RobotType.soldier, 2);
      g.step();
      if (a == Apex.bind) expect(r.bound, 63);
      if (a == Apex.mire) expect(r.mud, 45);
      if (a == Apex.colony) {
        g.sell(2);
        r.hp = 1;
        final next = put(g, RobotType.soldier, 2, y: 8.4);
        g.steps(hz);
        expect(next.poison, hasLength(2));
      }
    }
  });
  test(
    'Ổ trứng · cùng seed, tối đa hai tổ, nở đúng nhịp và dừng khi bị phá',
    () {
      Game nests() => arena(pests: List.filled(3, RobotType.nest))..steps(4);
      final g = nests();
      expect(g.robots, hasLength(2));
      final r = g.robots.first;
      expect(r.row, inInclusiveRange(6, 10));
      expect(nests().robots.first.row, r.row);
      final start = r.distance;
      g.steps(6 * hz - r.age - 1);
      expect(g.robots.where((r) => r.type == RobotType.larva), isEmpty);
      g.steps(4);
      expect(g.robots.where((r) => r.type == RobotType.larva), hasLength(6));
      expect(r.distance, start);
      expect(g.wall, 1000);
      expect(g.strike(r.row), isTrue);
      expect(r.hp, 0);
      final left = g.robots.where((r) => r.type == RobotType.nest).length;
      g.steps(6 * hz);
      expect(
        g.robots.where((r) => r.type == RobotType.larva && r.age < 5),
        hasLength(3 * left),
      );
    },
  );
  test('Ấu thể lột xác ở giây 8 theo seed, giữ vị trí', () {
    RobotType molt(int seed) {
      final g = arena(seed: seed);
      final r = put(g, RobotType.larva, 2, y: 0);
      g.steps(8 * hz - 1);
      expect(r.type, RobotType.larva);
      g.step();
      expect(r.y, closeTo(7.2, .03));
      expect(r.hp, r.type.hp);
      return r.type;
    }

    final results = List.generate(100, molt);
    expect(results, List.generate(100, molt));
    expect(results.toSet(), {RobotType.heavy, RobotType.soldier});
    expect(
      results.where((r) => r == RobotType.heavy).length,
      inInclusiveRange(20, 40),
    );
  });
  test('Phấn · trừ đúng 27 trong 90 nhịp hồi của tháp trong 2 ô', () {
    final g = arena(type: TowerType.gun);
    final moth = put(g, RobotType.moth, 2, y: 11.7)..frozen = 500;
    final near = g.at(2)!..reload = 500;
    final far = Tower(6, vine)..reload = 500;
    g.towers.add(far);
    g.steps(4 * hz - 1);
    expect(near.pollen, 0);
    g.steps(3 * hz);
    expect(moth.airborne, isTrue);
    expect(near.pollen, 0);
    expect(near.reload - far.reload, 27);
  });
  test('Sâu · năm đốt chia máu, thay đầu, mỗi đốt gây 15 máu mỗi giây', () {
    final g = arena(pests: [RobotType.worm])..steps(10 * hz);
    expect(g.robots, hasLength(5));
    expect(g.robots.fold<int>(0, (n, r) => n + r.hp), 400);
    final first = g.robots.first, second = g.robots[1];
    expect(first.head, isTrue);
    expect(second.ahead, first);
    first.hp = 0;
    g.step();
    expect(second.head, isTrue);
    expect(g.robots.last.ahead, isNotNull);
    for (final r in g.robots) {
      r.distance = end;
    }
    g.steps(hz);
    expect(g.wall, 940);
  });
  test('Đẻ trứng · chỉ từ chương 14, cùng seed giữ kết quả', () {
    final level = List.generate(
      60,
      (i) => 70 + i * 5,
    ).firstWhere((n) => QueenMove.at(n).first == QueenMove.eggs);
    bool egg(int seed, {bool gardenRules = true}) {
      final g =
          Game(
              Scenario([[]], 10, {}, boss: true, gardenRules: gardenRules),
              level: level,
              seed: seed,
            )
            ..start()
            ..step();
      return g.robots.any((r) => r.type == RobotType.nest);
    }

    final rolls = List.generate(30, egg);
    expect(rolls, List.generate(30, egg));
    expect(rolls.toSet(), {true, false});
    expect(
      List.generate(30, (i) => egg(i, gardenRules: false)),
      everyElement(isFalse),
    );
  });
  test('Lịch 12–60 · thời tiết chung, giữ máu từng đợt, mốc quái và Độc', () {
    final templates = loadTemplates(maps: false),
        old = loadTemplates(classic: true),
        economy = loadChapter().last;
    final first = <RobotType, int>{};
    final weather = <int, Weather>{};
    final bans = <TowerType>{};
    final feared = <Element>{};
    for (int n = 56; n <= 300; n++) {
      final c = chapterOf(n), i = (c - 2) % 10;
      final s = templates[i].generate(n, economy, mainTower: 'gun');
      final base = old[i].generate(n, economy);
      expect(s.weather, weather.putIfAbsent(c, () => s.weather));
      expect(
        s.weather,
        templates[i].generate(n, economy, mainTower: 'gun').weather,
      );
      expect(thawScenario(freezeScenario(s)).weather, s.weather);
      if (s.limit?.banned case final b?) bans.add(b);
      if (s.challenge?.element case final e?) {
        feared.add(e);
        if (e == Element.lua) expect(s.weather, isNot(Weather.rain));
        if (e == Element.nuoc) expect(s.weather, isNot(Weather.sun));
      }
      for (final t in s.enemies.where((r) => r.gardenPest)) {
        first.putIfAbsent(t, () => c);
      }
      List<int> hp(Scenario x) => [
        for (final wave in x.waves)
          wave.fold<int>(
            0,
            (n, r) => n + (r.type.hp * x.robotHp / 100).round(),
          ),
      ];
      expect(hp(s), hp(base), reason: 'Bài $n');
    }
    expect(first, {
      RobotType.nest: 14,
      RobotType.larva: 14,
      RobotType.moth: 20,
      RobotType.worm: 26,
    });
    expect(feared, contains(Element.doc));
    expect(bans, containsAll([spore, vine, swamp]));
    expect(weather.values.toSet(), Weather.values.toSet());
    for (int c = 12; c < 100; c++) {
      expect(
        Chapter.drawWeather(
          c,
          {TowerType.ice, swamp},
          [(const TowerLimit.three(), null)],
        ),
        isNot(Weather.fog),
      );
    }
  });
  test('Mưa, nắng, gió, sương tác động đúng khi xem trước và khi đặt', () {
    Tower preview(Weather w, TowerType t) => arena(weather: w).preview(2, t);
    expect(preview(Weather.rain, TowerType.mortar).factor, .8);
    expect(preview(Weather.rain, TowerType.coil).factor, 1.2);
    expect(preview(Weather.rain, swamp).width, 4);
    expect(preview(Weather.sun, swamp).factor, .85);
    expect(preview(Weather.sun, TowerType.beam).factor, 1.2);
    expect(preview(Weather.wind, TowerType.antiAir).factor, 1.2);
    for (final t in TowerType.values) {
      expect(
        preview(Weather.fog, t).reach,
        t.depth - (t == TowerType.beam ? 0 : 1),
      );
    }
    List<int> lanes() {
      final g = arena(weather: Weather.wind);
      for (var i = 0; i < 100; i++) {
        put(g, RobotType.flying, 4, y: 0);
      }
      g.steps(5 * hz - 1);
      expect(g.robots.map((r) => r.column), everyElement(4));
      g.step();
      return g.robots.map((r) => r.column).toList();
    }

    final columns = lanes();
    expect(columns, lanes());
    expect(columns.where((v) => v != 4).length, inInclusiveRange(15, 45));
    expect(columns.toSet(), {3, 4, 5});
  });
  test(
    'Thưởng thời tiết nhân sau biến thể, mở lại giữ nguyên khi thay tháp',
    () {
      int reward(Weather weather) {
        final p = garden(12);
        p.generated[56] = Scenario(
          singleSoldierWaves().waves,
          10,
          {},
          weather: weather,
          variants: [Variant.health],
        );
        final copy = Progress.decode(p.encode());
        expect(
          copy.prepare(loadTemplates(maps: false), loadChapter().last),
          isTrue,
        );
        expect(copy.generated[56]!.weather, weather);
        return copy
            .finish(level: 56, earnedStars: 2, killsReward: 520, waves: 4)
            .parts;
      }

      for (final w in Weather.values.skip(1)) {
        expect(reward(w), reward(Weather.clear) * 110 ~/ 100);
      }
    },
  );
  test(
    '4042 thật · chỉ đổi schema, không sinh lại lịch hoặc thêm thời tiết',
    () {
      final raw = File('${packageRoot()}/test/fixtures/save_4042.json')
          .readAsStringSync();
      final p = Progress.decode(raw);
      expect(
        p.prepare(loadTemplates(maps: false), loadChapter().last),
        isFalse,
      );
      expect(
        p.generated.values.map((s) => s.weather),
        everyElement(Weather.clear),
      );
      expect(expandSave(jsonDecode(p.encode())), {
        ...jsonDecode(raw) as Map,
        'schema': 10,
      });
      expect(Progress.decode(p.encode()).encode(), p.encode());
      expect(p.owns(swamp), isTrue);
      expect(p.towerLimit, 5);
    },
  );
  test('Phát lại 4042 · lệnh xây số 7 vẫn là tháp ghép', () {
    const f = Fusion.grove;
    final scenario = singleSoldierWaves();
    final g = Game(
      scenario,
      level: 106,
      seed: 1,
      progress: garden(22)..recipes.add(f),
      loadout: Loadout(towers: [f.base, f.other], skills: [], fusion: f),
    );
    expect(g.buildFusion(2), isTrue);
    g.start();
    g.steps(10 * hz);
    final old = jsonDecode(record(g)) as Map<String, dynamic>;
    old.remove('weather');
    old['rules'] = 9;
    old['commands'][0][3] = 7;
    final again = replay(scenario, jsonEncode(old));
    expect(again.at(2)!.fusion, f);
    expect(again.gardenRules, isFalse);
    expect(again.matchStats.toJson(), g.matchStats.toJson());
  });
  test('Lưu ngọc, module, ghép và phát lại với gió, quái mới và Độc', () {
    final p = garden(26)
      ..recipes.add(Fusion.thornPoison)
      ..parts = 10000;
    for (final t in [spore, vine, swamp]) {
      final gem = Gem(GemKind.hunter, BigInt.two, RobotType.worm);
      p.gems.add(gem);
      expect(p.equip(t, gem), isTrue);
      for (final m in Module.values.where((m) => m.owner == t)) {
        final item = catalog.firstWhere((u) => u.id == m.name);
        for (var i = 1; i <= 3; i++) {
          expect(item.buy(p), isTrue);
        }
        expect(item.buy(p), isFalse);
      }
    }
    final copy = Progress.decode(p.encode());
    expect(copy.encode(), p.encode());
    final scenario = Scenario(
      [
        [
          for (final t in [
            RobotType.moth,
            RobotType.worm,
            RobotType.nest,
            RobotType.larva,
          ])
            (tick: 0, column: 2, type: t),
        ],
      ],
      10,
      {},
      weather: Weather.wind,
      challenge: const Challenge(ChallengeId.feared, element: Element.doc),
    );
    final game =
        Game(
            scenario,
            level: 126,
            seed: 19,
            progress: copy,
            loadout: Loadout(
              towers: [spore, vine, swamp],
              fusion: Fusion.thornPoison,
              skills: [],
              modules: {spore: 'toxin'},
            ),
          )
          ..build(2, spore)
          ..buildFusion(3)
          ..start()
          ..steps(100 * hz);
    expect(game.stars, 3);
    final again = replay(scenario, record(game));
    expect(
      [
        again.wall,
        again.energy,
        again.stars,
        again.matchStats.toJson(),
        record(again),
      ],
      [
        game.wall,
        game.energy,
        game.stars,
        game.matchStats.toJson(),
        record(game),
      ],
    );
  });
}
