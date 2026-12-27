import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/tree.dart';

import 'helpers.dart';
import 'save_comparison.dart';

const seer = TowerType.seer, jar = TowerType.jar, kennel = TowerType.kennel;
const gun = TowerType.gun;

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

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

/// Đã thắng tới bài [won], ba tháp mới cùng cấp [level].
Progress _won(int won, {int level = 1}) {
  final p = Progress();
  for (var i = 1; i <= won; i++) {
    p.stars[i] = 2;
  }
  p.chapter = p.unlockedChapter;
  for (final t in TowerType.values) {
    if (p.owns(t)) p.towers[t] = level;
  }
  return p;
}

/// Bàn trống, một quái ở rất xa để trận không tự kết thúc.
Game _field(
  List<TowerType> towers, {
  Progress? progress,
  Map<TowerType, String> modules = const {},
  Scenario? scenario,
  int level = 0,
}) => Game(
  scenario ??
      const Scenario(
        [
          [(tick: 9000 * hz, column: 1, type: RobotType.soldier)],
        ],
        10,
        {},
      ),
  seed: 5,
  level: level,
  effects: true,
  progress: progress ?? _won(40),
  loadout: Loadout(
    towers: towers,
    skills: [Skill.strike, Skill.emp],
    modules: modules,
  ),
)..energy = 5000;

Robot _put(
  Game g,
  RobotType type,
  int column,
  double row, {
  int health = 100000,
}) {
  final r = Robot(1000 + g.robots.length, type, column, health: health)
    ..distance = ((row - 1) * units).round()
    // Đứng yên cho dễ đếm.
    ..frozen = 100000;
  g.robots.add(r);
  return r;
}

double _damage(Tower t) => t.damage + t.damageFraction / 1000;

void main() {
  group('Trùm theo khu', () {
    test('Chương 1–3 giữ Nữ chúa, từ Chương 4 theo khu, chốt trong bài', () {
      final templates = loadTemplates(paths: true);
      final kinds = <int, BossKind>{};
      for (var c = 2; c <= 26; c++) {
        final s = templates[(c - 2) % 10].generate(c * 5, loadChapter().last);
        kinds[c] = s.bossKind;
        expect(s.bossHp, s.bossKind.campaignHp(c));
        final copy = thawScenario(
          jsonDecode(jsonEncode(freezeScenario(s))) as Map<String, dynamic>,
        );
        expect([copy.bossKind, copy.bossHp], [s.bossKind, s.bossHp]);
        expect(copy.challenge?.label, s.challenge?.label);
        // Bài thường không mang dấu vết của trùm.
        final plain = templates[(c - 2) % 10].generate(
          c * 5 - 1,
          loadChapter().last,
        );
        expect(freezeScenario(plain).keys, isNot(contains('bossKind')));
        expect(plain.bossHp, 100);
      }
      expect(
        [for (var c = 2; c <= 16; c++) kinds[c]!.name].join(' '),
        'queen queen eye eye giant giant hound hound hound queen '
        'queen eye giant hound queen',
      );
      expect(kinds[13], BossKind.eye);
      expect(kinds[25], BossKind.hound);
    });

    test('Máu cộng thêm vào dần rồi giảm dần, không bao giờ dưới mức cũ', () {
      for (final kind in BossKind.values) {
        for (var c = 1; c <= 3; c++) {
          expect(kind.campaignHp(c), 100);
        }
        for (var c = 4; c <= 200; c++) {
          expect(kind.campaignHp(c), inInclusiveRange(105, 180));
          if (c > 8) {
            expect(
              kind.campaignHp(c),
              lessThanOrEqualTo(kind.campaignHp(c - 1)),
            );
          }
        }
      }
      expect(BossKind.queen.campaignHp(11), 180);
    });

    test('Trận dựng đúng trùm với đúng máu, đếm đúng con đã hạ', () {
      for (final kind in BossKind.values) {
        final s = Scenario(
          const [[]],
          0,
          const {},
          boss: true,
          bossKind: kind,
          bossHp: 150,
        );
        final g = Game(s, seed: 1, level: 25, progress: _won(24))..start();
        expect(g.mother!.kind, kind);
        expect(g.mother!.core.maxHp, kind.parts(30 * 100 * 150 ~/ 100).body);
      }
      final p = _won(20);
      expect(p.beaten(BossKind.queen), 4);
      p.generated[20] = const Scenario(
        [[]],
        0,
        {},
        boss: true,
        bossKind: BossKind.eye,
      );
      expect(p.beaten(BossKind.queen), 3);
      expect(p.beaten(BossKind.eye), 1);
    });

    test('Thử thách và lý do sao gọi đúng tên trùm', () {
      const c = Challenge(ChallengeId.queen60, boss: BossKind.hound);
      expect(c.label, 'Hạ Chó ba đầu trong 60 giây');
      expect(Challenge.read(c.toJson()).label, c.label);
      expect(
        Challenge.read(const Challenge(ChallengeId.queen60).toJson()).label,
        'Hạ Nữ chúa trong 60 giây',
      );
      final g = Game(
        const Scenario(
          [[]],
          0,
          {},
          boss: true,
          bossKind: BossKind.hound,
          challenge: c,
        ),
        seed: 1,
        level: 40,
        progress: _won(39),
      )..start();
      expect(g.starReasons.last, contains('Chưa hạ Chó ba đầu'));
    });
  });

  group('Bản lưu 2.16.0', () {
    final raw = File('${packageRoot()}/test/fixtures/save_4056.json')
        .readAsStringSync();

    test(
      'Giữ Nữ chúa ở chương đã mở, có tháp ngay, chương sau ra trùm mới',
      () {
        final p = Progress.decode(raw);
        final before = jsonDecode(raw) as Map<String, dynamic>;
        expect(
          p.prepare(loadTemplates(paths: true), loadChapter().last),
          isFalse,
        );
        final after = jsonDecode(p.encode()) as Map<String, dynamic>;
        expect(after.remove('schema'), 10);
        expect(before.remove('schema'), 5);
        expect(expandSave(after), before);
        expect(p.generated[45]!.bossKind, BossKind.queen);
        expect(p.generated[45]!.bossHp, 100);
        // Đã qua bài 20, 30 và 40.
        for (final t in [seer, jar, kennel]) {
          expect(p.owns(t), isTrue, reason: t.label);
          expect(p.level(t), 1);
        }
        for (var n = 43; n <= 45; n++) {
          p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
        }
        p.prepare(loadTemplates(paths: true), loadChapter().last);
        expect(p.generated[50]!.bossKind, BossKind.hound);
        expect(p.generated[45]!.bossKind, BossKind.queen);
        expect(p.beaten(BossKind.queen), 9);
      },
    );

    test('Ván Sinh tồn đang dở mở lại đủ để chốt một lần', () {
      final p = Progress.decode(raw);
      final old = p.siege.run!;
      expect(old['choosing'], isTrue);
      expect(Progress.decode(p.encode()).siege.run, old);
      final now = DateTime(2026, 12, 27);
      final pay = p.settleLegacy(now)!;
      expect(pay.parts, Siege.reward((old['wave'] as int) - 1, full: pay.full));
      expect(Progress.decode(p.encode()).settleLegacy(now), isNull);
    });

    test('Mở bằng Campaign thì ghi lại kiểu mới một lần', () async {
      final save = _Save(raw);
      final c = await Campaign.open(save);
      expect(c.corrupt, isFalse);
      expect((jsonDecode(save.value!) as Map)['schema'], Progress.schema);
    });
  });

  test('Tháp mở đúng bài trùm, không cần nâng tháp khác', () {
    for (final (t, gate) in [(seer, 20), (jar, 30), (kennel, 40)]) {
      expect(_won(gate - 1).owns(t), isFalse);
      expect(_won(gate).owns(t), isTrue);
      expect(_won(gate - 1).towerNeeds(t), [
        'Thắng trùm Chương ${chapterOf(gate)}',
      ]);
      expect(unlockLabel(gate, _won(gate), result: true), startsWith(t.label));
      expect(Module.values.where((m) => m.owner == t), hasLength(2));
      expect(Apex.of(t), hasLength(2));
      expect(talents[t], hasLength(6));
      expect(Fusion.values.where((f) => f.base == t), hasLength(1));
    }
  });

  group('Tháp mắt thần', () {
    test('Soi con khỏe nhất cả bàn, tháp khác đánh mạnh thêm 25%', () {
      final g = _field([seer, gun]);
      g.build(1, seer);
      g.build(6, gun);
      g.start();
      final weak = _put(g, RobotType.soldier, 6, 11, health: 5000);
      final strong = _put(g, RobotType.soldier, 7, 3);
      g.step();
      expect([strong.markTicks > 0, weak.markTicks > 0], [true, false]);
      expect(strong.mark, 25);
      // Chưa bị soi thì súng gây đúng 8, bị soi thì 10.
      expect(5000 - weak.hp, 8);
      g.robots.remove(weak);
      strong.distance = 10 * units;
      final tower = g.at(6)!, eye = g.at(1)!;
      final gunBefore = _damage(tower), eyeBefore = _damage(eye);
      final hp = strong.hp;
      g.steps(6);
      expect(hp - strong.hp, 10);
      expect(_damage(tower) - gunBefore, 8);
      // Phần cộng thêm tính cho Tháp mắt thần.
      expect(_damage(eye) - eyeBefore, 2);
    });

    test('Không tự cộng cho mình, hai tháp soi hai con khác nhau', () {
      final g = _field([seer]);
      g.build(1, seer);
      g.build(7, seer);
      g.start();
      final a = _put(g, RobotType.heavy, 2, 5),
          b = _put(g, RobotType.heavy, 6, 5);
      g.steps(2);
      expect([a.markTicks > 0, b.markTicks > 0], [true, true]);
      final before = a.hp + b.hp;
      g.steps(30);
      expect(before - a.hp - b.hp, 2 * (seer.damage - RobotType.heavy.armor));
    });

    test('Mức soi theo cấp, module, nhánh và Bùng sức', () {
      final p = _won(40, level: 10)
        ..ammo[seer] = 5
        ..modules['lens'] = 3
        ..modules['gap'] = 2
        ..apex[seer] = Apex.halo;
      final g = _field([seer], progress: p, modules: {seer: 'lens'});
      g.build(1, seer);
      expect(g.at(1)!.sight, 25 + 9 + 8 + 10);
      g.start();
      final main = _put(g, RobotType.soldier, 4, 5);
      final near = _put(g, RobotType.soldier, 5, 5, health: 900);
      final far = _put(g, RobotType.soldier, 7, 5, health: 900);
      g.step();
      expect([main.mark, near.mark, far.markTicks], [52, 26, 0]);
      expect(g.overload(1), isTrue);
      expect([
        for (final r in g.robots) r.markTicks > 90,
      ], everyElement(isTrue));

      p.apex[seer] = Apex.verdict;
      final h = _field([seer], progress: p, modules: {seer: 'gap'});
      h.build(1, seer);
      h.start();
      final heavy = _put(h, RobotType.heavy, 4, 5);
      h.step();
      expect(heavy.armor, RobotType.heavy.armor - 5);
      expect(heavy.exposed, 42);
      heavy.hp = heavy.maxHp ~/ 2;
      expect(heavy.exposed, 62);
      h.robots.remove(heavy);
    });

    test('Soi được trùm', () {
      final g = _field([
        seer,
      ], scenario: const Scenario([[]], 0, {}, boss: true));
      g.build(1, seer);
      g.start();
      g.steps(2);
      expect(g.mother!.core.markTicks, greaterThan(0));
    });
  });

  group('Máy thả bình độc', () {
    Game field({Progress? p, Map<TowerType, String> modules = const {}}) {
      final g = _field([jar], progress: p, modules: modules);
      g.build(3, jar);
      g.start();
      return g;
    }

    test('Để dành tối đa 3 bình, đặt trong tầm', () {
      final g = field();
      g.steps(20 * hz);
      expect(g.jars, hasLength(3));
      final t = g.at(3)!;
      for (final j in g.jars) {
        expect(j.column, inInclusiveRange(t.left, t.right));
        expect(j.row, inInclusiveRange(t.top, t.bottom));
      }
      expect({for (final j in g.jars) (j.column, j.row)}, hasLength(3));
      g.sell(3);
      expect(g.jars, isEmpty);
    });

    test('Quái đi đất giẫm vào thì nổ lan và dính độc; quái bay và quái đang '
        'đào thì không', () {
      final g = field();
      g.step();
      final j = g.jars.single;
      final flyer = _put(g, RobotType.flying, j.column, j.y + 1);
      final digger = _put(g, RobotType.digger, j.column, j.y + 1);
      // Đang đào từ hàng 10 tới hàng 4 tính từ tường.
      expect(digger.submerged, isTrue);
      g.steps(Gadgets.fuse + 2);
      expect(g.jars, contains(j));
      final walker = _put(g, RobotType.soldier, j.column, j.y + 1);
      final near = _put(g, RobotType.soldier, j.column + 1, j.y + 1);
      final far = _put(g, RobotType.soldier, j.column + 1, j.y + 3);
      g.step();
      expect(g.jars, isNot(contains(j)));
      expect(100000 - walker.hp, jar.damage);
      expect(100000 - near.hp, jar.damage);
      expect([flyer.hp, digger.hp, far.hp], everyElement(100000));
      expect(walker.poison, hasLength(2));
      expect(far.poison, isEmpty);
    });

    test('Module, nhánh và Bùng sức', () {
      final p = _won(40, level: 10)
        ..ammo[jar] = 5
        ..modules['glue'] = 3
        ..modules['wideBlast'] = 3
        ..apex[jar] = Apex.stock;
      final g = field(p: p, modules: {jar: 'glue'});
      g.steps(40 * hz);
      expect(g.jars, hasLength(6));
      final j = g.jars.first;
      final r = _put(g, RobotType.soldier, j.column, j.y + 1);
      g.step();
      expect([r.smoke, r.smokeTicks > 80], [40, true]);
      final before = g.jars.length;
      expect(g.overload(3), isTrue);
      expect(g.jars.length, before + 3);
      final wide = field(p: p, modules: {jar: 'wideBlast'});
      expect(wide.blast(wide.at(3)!), closeTo(1.8, .001));
      p.apex[jar] = Apex.dense;
      final d = field(p: p);
      d.step();
      final spot = d.jars.first;
      final hit = _put(d, RobotType.soldier, spot.column, spot.y + 1);
      d.steps(Gadgets.fuse + 1);
      expect(hit.poison, hasLength(5));
    });

    test('Trên bản đồ nhiều đường bình luôn nằm trên đường', () {
      for (final kind in LaneKind.values) {
        final map = laneOf(kind, 60);
        final g = _field(
          [jar],
          scenario: Scenario(
            const [
              [(tick: 60, column: 1, type: RobotType.soldier)],
            ],
            10,
            const {},
            lanes: map,
          ),
        );
        for (final slot in g.positions) {
          g.build(slot, jar);
        }
        g.start();
        g.steps(6 * hz);
        final cells = {for (final l in map.lanes) ...l};
        for (final j in g.jars) {
          expect(
            cells.any((c) => c.column == j.column && c.row == j.row),
            isTrue,
            reason: '${kind.label} ${j.column} ${j.row}',
          );
        }
      }
    });
  });

  group('Chuồng chó máy', () {
    Game field({Progress? p, Map<TowerType, String> modules = const {}}) {
      final g = _field([kennel], progress: p, modules: modules);
      g.build(3, kennel);
      g.start();
      return g;
    }

    test('Chạy ra giữ 3 quái, cắn, rồi về sạc', () {
      final g = field();
      final mob = [
        for (var i = 0; i < 5; i++)
          _put(g, RobotType.soldier, 3, 6 + i * .1)..frozen = 0,
      ];
      g.step();
      expect(g.dogs, hasLength(1));
      final dog = g.dogs.single;
      while (dog.state == DogState.run) {
        g.step();
      }
      expect(dog.held, hasLength(3));
      final spots = [for (final r in dog.held) r.distance];
      final free = mob.firstWhere((r) => !dog.held.contains(r));
      final start = free.distance;
      final held = [...dog.held];
      g.steps(2 * hz);
      expect([for (final r in held) r.distance], spots);
      expect(free.distance, greaterThan(start));
      expect(held.every((r) => r.hp < 100000), isTrue);
      expect(free.hp, 100000);
      while (g.dogs.isNotEmpty) {
        g.step();
        if (g.tick > 60 * hz) fail('Chó không về');
      }
      // Sạc xong mới ra lượt nữa.
      final back = g.tick;
      while (g.dogs.isEmpty) {
        g.step();
      }
      expect(g.tick - back, inInclusiveRange(kennel.period - 3, kennel.period));
    });

    test('Không đụng quái bay, cắn trùm mà không giữ', () {
      final g = field();
      _put(g, RobotType.flying, 3, 8);
      g.steps(3 * hz);
      expect(g.dogs, isEmpty);
      final b = _field([
        kennel,
      ], scenario: const Scenario([[]], 0, {}, boss: true));
      b.build(3, kennel);
      b.start();
      final core = b.mother!.core;
      while (!b.dogs.any((d) => d.state == DogState.bite) && b.tick < 90 * hz) {
        b.step();
      }
      while (!b.dogs.any((d) => d.held.contains(core)) && b.tick < 200 * hz) {
        b.step();
      }
      final y = core.distance, hp = core.hp;
      b.steps(hz + 1);
      expect(core.distance, greaterThan(y));
      expect(core.hp, lessThan(hp));
    });

    test('Module, nhánh và Bùng sức', () {
      final p = _won(40, level: 10)
        ..ammo[kennel] = 5
        ..modules['packCell'] = 3
        ..modules['fangs'] = 2
        ..apex[kennel] = Apex.pack;
      final g = field(p: p, modules: {kennel: 'packCell'});
      expect(g.at(3)!.jaws, 5);
      expect(g.at(3)!.gripSeconds, closeTo(4.35, .001));
      final f = field(p: p, modules: {kennel: 'fangs'});
      final r = _put(f, RobotType.soldier, 3, 11);
      while (r.burnTicks == 0 && f.tick < 10 * hz) {
        f.step();
      }
      expect(r.burnTicks, greaterThan(0));
      expect(f.overload(3), isTrue);
      expect(f.dogs.single.fierce, isTrue);
    });
  });

  test('Phát lại đúng trận có đủ ba tháp và trùm theo khu', () {
    final p = _won(39, level: 6)..stars[40] = 2;
    for (final kind in BossKind.values) {
      final s = Scenario(
        [
          for (var i = 0; i < 2; i++)
            [
              for (var k = 0; k < 12; k++)
                (
                  tick: k * hz,
                  column: 1 + k % 7,
                  type: RobotType.values[k % 6],
                ),
            ],
        ],
        5,
        loadChapter().last.rewards,
        boss: true,
        bossKind: kind,
        bossHp: 130,
        hpPercent: 150,
      );
      final g = Game(
        s,
        seed: 3,
        level: 40,
        progress: p,
        loadout: Loadout(
          towers: [seer, jar, kennel, gun],
          skills: [Skill.strike, Skill.repair],
        ),
      );
      final c = SiegeCommander(g);
      // Xây đủ bốn loại trước, rồi giao cho máy chỉ huy.
      final wanted = [gun, seer, jar, kennel];
      void think() {
        if (wanted.isEmpty) {
          c.think();
          return;
        }
        final free = g.positions.where((s) => g.at(s) == null);
        if (g.build(free.first, wanted.first)) wanted.removeAt(0);
      }

      think();
      g.start();
      while (!g.over && g.tick < 400 * hz) {
        think();
        g.step();
      }
      expect(
        g.history.map((t) => t.type).toSet(),
        containsAll([seer, jar, kennel, gun]),
      );
      final copy = replay(s, record(g));
      expect(
        [copy.tick, copy.wall, copy.energy, copy.matchStats.toJson()],
        [g.tick, g.wall, g.energy, g.matchStats.toJson()],
      );
    }
  });

  test('Bản ghi của 2.16.0 vẫn hiểu số 10 là tháp ghép', () {
    final p = _won(115, level: 10);
    for (final t in TowerType.values) {
      p.ammo[t] = 5;
      p.apex[t] = Apex.of(t).first;
    }
    p.recipes.addAll(Fusion.values);
    final s = singleSoldierWaves();
    final g = Game(
      s,
      seed: 4,
      level: 116,
      progress: p,
      loadout: Loadout(towers: [gun], skills: [], fusion: Fusion.lava),
    );
    expect(g.buildFusion(2), isTrue);
    g.start();
    g.steps(60);
    final data = jsonDecode(record(g)) as Map<String, dynamic>;
    expect(data['rules'], 11);
    data['rules'] = 10;
    ((data['commands'] as List).first as List)[3] = 10;
    expect(replay(s, jsonEncode(data)).towers.single.fusion, Fusion.lava);
  });

  test('Máy đánh giúp và Sinh tồn dùng được tháp mới', () {
    final p = _won(45, level: 4);
    for (final t in [seer, jar, kennel]) {
      p.towers[t] = 10;
    }
    p.prepare(loadTemplates(paths: true), loadChapter().last);
    final deputy = Deputy(p, p.generated[46]!, 46);
    final used = {for (final plan in deputy.plans) ...plan.kit.towers};
    expect(used, containsAll([seer, jar, kennel]));
    final team = SiegeRun.team(p);
    expect(team.towers.intersection({seer, jar, kennel}), isNotEmpty);
    final run = AreaRun(
      Area.fromSnapshot(3, p, weapons: team.towers.toList(), strength: .1),
    );
    for (final (i, t) in team.towers.indexed) {
      run.tray.add(run.board.preview(run.area.seats[i], t));
      run.put(run.tray.length - 1, run.area.seats[i]);
    }
    run.tray.clear();
    run.begin();
    final g = run.board;
    expect(g.towers.map((t) => t.type), containsAll(team.towers));
    while (!g.over) {
      run.step();
    }
    expect(g.phase, Phase.won);
  });

  group('Màn hình', () {
    setUpAll(() => ZArt.open(bundle: _Art(), all: true));
    tearDownAll(ZArt.close);

    Widget app(Widget child, {double text = 1, Size? size}) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: child,
    );

    testWidgets('Đường chiến dịch và trinh sát gọi đúng Mắt chúa', (t) async {
      final p = _won(19, level: 5)
        ..prepare(loadTemplates(paths: true), loadChapter().last);
      await t.pumpWidget(
        app(
          ZDefHome(
            storage: _Save(p.encode()),
            levels: loadChapter(),
            chapters: loadTemplates(paths: true),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('continue')));
      await t.pumpAndSettle();
      expect(find.text('Đợt cuối · Mắt chúa'), findsOneWidget);
      expect(find.text('Thắng mở Tháp mắt thần · Chương 5'), findsOneWidget);
      expect(find.textContaining('Nữ chúa'), findsNothing);
      await t.dragUntilVisible(
        find.byKey(const Key('scout-more')),
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      await t.tap(find.byKey(const Key('scout-more')));
      await t.pumpAndSettle();
      expect(
        find.text(BossKind.eye.guide, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.textContaining('Nữ chúa', skipOffstage: false), findsNothing);
    });

    for (final reduced in [false, true]) {
      testWidgets('Màn 320 × 568, chữ gấp đôi, giảm rung $reduced: vẽ đủ chó, '
          'bình và vòng soi', (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearAllTestValues);
        final p = _won(44, level: 10)..reduced = reduced;
        for (final type in [seer, jar, kennel]) {
          p.ammo[type] = 5;
          p.apex[type] = Apex.of(type).last;
        }
        await t.pumpWidget(
          app(
            PlayScreen(
              campaign: Campaign(_Save(), p),
              level: 44,
              seed: 1,
              scenario: Scenario(
                [
                  for (var i = 0; i < 2; i++)
                    [
                      for (var k = 0; k < 20; k++)
                        (
                          tick: k * 12,
                          column: 1 + k % 7,
                          type: k.isEven ? RobotType.heavy : RobotType.soldier,
                        ),
                    ],
                ],
                10,
                loadChapter().last.rewards,
              ),
              loadout: Loadout(
                towers: [seer, jar, kennel],
                skills: [Skill.strike, Skill.repair],
              ),
            ),
          ),
        );
        await t.pump();
        final state = t.state<PlayScreenState>(find.byType(PlayScreen));
        final g = state.game..energy = 2000;
        for (final (i, type) in [seer, jar, kennel].indexed) {
          // Chạm ô rồi đọc dòng gợi ý của tháp trước khi xây.
          state.selected = [2, 3, 6][i];
          (t.element(find.byType(PlayScreen))).markNeedsBuild();
          await t.pump();
          g.build([2, 3, 6][i], type);
        }
        g.start();
        final seen = <String>{};
        for (var i = 0; i < 20 * hz && !g.over; i++) {
          state.advance(33334);
          if (g.dogs.any((d) => d.state == DogState.bite)) seen.add('cắn');
          if (g.dogs.any((d) => d.state == DogState.back)) seen.add('về');
          if (g.jars.isNotEmpty) seen.add('bình');
          if (g.robots.any((r) => r.markTicks > 0)) seen.add('soi');
          if (i % 10 == 0) {
            await t.pump();
            expect(t.takeException(), isNull);
          }
        }
        expect(seen, {'cắn', 'về', 'bình', 'soi'});
      });
    }

    testWidgets('Cây tiến hóa có đủ ba tháp, chữ gấp đôi không tràn', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final p = _won(40, level: 10)..parts = 5000;
      for (final (type, says) in [
        (seer, 'Con bị soi chịu thêm 34%'),
        (jar, 'để dành tối đa 3 bình'),
        (kennel, 'giữ chân 3 quái đi đất trong 3.0 giây'),
      ]) {
        await t.pumpWidget(
          app(
            Scaffold(
              body: EvolutionTree(
                key: UniqueKey(),
                progress: p,
                items: catalog,
                onChanged: () {},
                start: type.name,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.textContaining(says, skipOffstage: false),
          findsOneWidget,
          reason: type.label,
        );
        expect(t.takeException(), isNull);
      }
    });
  });
}
