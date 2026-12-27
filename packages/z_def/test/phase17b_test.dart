import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/game.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/rng.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';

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

Progress _won(int won, {int level = 10}) {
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

/// Hai đợt: đợt đầu một con cho qua nhanh, đợt cuối mười con.
Scenario _short({int leader = 8, bool boss = false}) => Scenario(
  [
    [(tick: 0, column: 4, type: RobotType.swarm)],
    [
      for (var i = 0; i < 10; i++)
        (tick: i * hz, column: 1 + i % 7, type: RobotType.runner),
    ],
  ],
  1,
  loadChapter().last.rewards,
  parts: const {RobotType.heavy: 2},
  leader: leader,
  boss: boss,
);

Game _game(
  Scenario s, {
  int level = 17,
  List<TowerType> towers = const [gun, TowerType.cannon, TowerType.antiAir],
}) => Game(
  s,
  seed: 2,
  level: level,
  progress: _won(level - 1),
  loadout: Loadout(towers: towers, skills: [Skill.strike, Skill.emp]),
)..energy = 9000;

/// Xây kín, nâng kịch rồi đánh tới đợt cuối.
void _toLast(Game g) {
  final types = g.loadout.towers.toList();
  for (final (i, slot) in g.positions.indexed) {
    g.build(slot, types[i % types.length]);
  }
  g.start();
  for (var k = 0; k < 2; k++) {
    for (final t in g.towers) {
      g.upgrade(t.slot);
    }
    g.steps(hz + 1);
  }
  while (g.wave < g.scenario.waves.length || !g.fighting) {
    if (g.phase == Phase.choice) g.choose(g.choices.first);
    g.step();
    if (g.over || g.tick > 100 * hz) fail('Không tới đợt cuối');
  }
}

/// Qua đợt đầu bằng một súng rồi dọn bàn, dừng lúc đợt cuối bắt đầu.
void _open(Game g) {
  final slot = g.positions[g.positions.length ~/ 2];
  g.build(slot, gun);
  g.start();
  while (g.wave < 2 || !g.fighting) {
    if (g.over || g.tick > 60 * hz) fail('Không tới đợt cuối');
    g.step();
  }
  g.sell(slot);
}

void main() {
  group('Quái đầu đàn', () {
    test('Chỉ có ở bài 1–4 từ Chương 4, lưu theo bài', () {
      final templates = loadTemplates(paths: true);
      for (var c = 2; c <= 40; c++) {
        for (var stage = 1; stage <= 5; stage++) {
          final n = (c - 1) * 5 + stage;
          final s = templates[(c - 2) % 10].generate(n, loadChapter().last);
          expect(
            s.leader,
            stage == 5 || c < 4
                ? 0
                : c < 22
                ? 8
                : c < 32
                ? 7
                : 6,
            reason: 'Bài $n',
          );
          final data = jsonDecode(jsonEncode(freezeScenario(s)));
          expect((data as Map).containsKey('leader'), s.leader > 0);
          expect(thawScenario(data as Map<String, dynamic>).leader, s.leader);
        }
      }
    });

    test('Bài đã mở ở 2.16.0 giữ nguyên, chương sau mới có', () {
      final p = Progress.decode(
        File('${packageRoot()}/test/fixtures/save_4056.json')
            .readAsStringSync(),
      );
      p.prepare(loadTemplates(paths: true), loadChapter().last);
      expect(
        [for (var n = 41; n <= 45; n++) p.generated[n]!.leader],
        [0, 0, 0, 0, 0],
      );
      for (var n = 43; n <= 45; n++) {
        p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
      }
      p.prepare(loadTemplates(paths: true), loadChapter().last);
      expect(
        [for (var n = 46; n <= 50; n++) p.generated[n]!.leader],
        [8, 8, 8, 8, 0],
      );
    });

    test('Ra đúng một con giữa đợt cuối, máu gấp 8, phá tường gấp ba', () {
      final g = _game(_short());
      _open(g);
      var seen = 0, half = 0;
      Robot? chief;
      while (!g.over && g.tick < 200 * hz) {
        g.robots.removeWhere((r) => !r.leader && r.y > 3);
        g.step();
        final now = g.robots.where((r) => r.leader).toList();
        if (now.isNotEmpty && chief == null) {
          chief = now.single;
          seen++;
          half = g.waveTick;
          expect(g.wave, 2);
          expect(chief.maxHp, 8 * RobotType.heavy.hp);
          expect(chief, g.leader);
        }
        expect(now.length, lessThanOrEqualTo(1));
        if (chief != null && chief.touched) break;
      }
      expect(seen, 1);
      expect(half, inInclusiveRange(4 * hz, 5 * hz));
      g.robots.removeWhere((r) => !r.leader);
      final before = g.wall;
      g.steps(10 * hz);
      expect(before - g.wall, closeTo(30 * RobotType.heavy.dps, 5));
    });

    test('Đi bằng hai phần ba Gã khổng lồ', () {
      final g = _game(_short());
      _open(g);
      while (g.leader == null) {
        g.robots.removeWhere((r) => r.y > 3);
        g.step();
      }
      g.robots.removeWhere((r) => !r.leader);
      final chief = g.leader!;
      final plain = Robot(999, RobotType.heavy, 7, health: 9000);
      g.robots.add(plain);
      final from = chief.distance;
      g.steps(4 * hz);
      expect(
        (chief.distance - from) / plain.distance,
        closeTo(leaderPace, .01),
      );
    });

    test('Bài trùm, Sinh tồn và bản cũ không có đầu đàn', () {
      final g = _game(_short(leader: 0));
      _toLast(g);
      while (!g.over) {
        g.step();
        expect(g.leader, isNull);
      }
      expect(g.phase, Phase.won);
      final p = _won(60);
      final run = AreaRun(Area.fromSnapshot(5, p, strength: .05));
      final bot = AreaBot(run.area);
      for (var i = 0; i < 6; i++) {
        bot.plan(run, AreaStyle.careful, SeededRng(1));
        expect(run.begin(), isTrue);
        final s = run.board;
        while (!s.over) {
          run.step();
          expect(s.surgeOpen, isFalse);
        }
        expect([s.leader, s.champion], [null, null]);
        expect(s.phase, Phase.won);
      }
    });
  });

  group('Siêu tháp', () {
    test('Chỉ mở ở đợt cuối, cho tháp nâng kịch, một lần, 250 năng lượng', () {
      final g = _game(_short());
      g.build(1, gun);
      final a = g.at(1)!;
      expect(g.surge(1), isFalse, reason: 'chưa tới đợt cuối');
      _open(g);
      expect(g.surgeOpen, isTrue);
      expect(g.surge(1), isFalse, reason: 'chưa nâng kịch');
      g.upgrade(1);
      g.steps(hz + 1);
      g.upgrade(1);
      expect(g.surge(1), isFalse, reason: 'đang nâng');
      g.steps(hz + 1);
      g.energy = 249;
      expect(g.surge(1), isFalse);
      g.energy = 260;
      final before = a.factor;
      expect(g.surge(1), isTrue);
      expect(g.energy, 10);
      expect(a.factor, closeTo(before * 2.5, 1e-9));
      expect([a.surged, g.champion], [true, a]);
      g.energy = 5000;
      g.build(2, gun);
      for (var k = 0; k < 2; k++) {
        g.upgrade(2);
        g.steps(hz + 1);
      }
      expect(g.at(2)!.battleLevel, 3);
      expect(g.surge(2), isFalse);
      // Bán đi cũng không được lên lần nữa, và không hoàn 250.
      final energy = g.energy;
      final refund = a.refund;
      g.sell(1);
      expect(g.energy, energy + refund);
      expect(g.surge(2), isFalse);
    });

    test('Chương 1–3 không có', () {
      final g = _game(_short(), level: 14);
      _toLast(g);
      expect(g.surgeOpen, isFalse);
      expect(g.surge(g.towers.first.slot), isFalse);
    });

    test('Súng băng và Tháp mắt thần mạnh lên theo cách riêng', () {
      final g = _game(
        _short(),
        level: 42,
        towers: [TowerType.ice, TowerType.seer],
      );
      _toLast(g);
      final ice = g.towers.firstWhere((t) => t.type == TowerType.ice);
      final eye = g.towers.firstWhere((t) => t.type == TowerType.seer);
      final sight = eye.sight;
      eye.surged = true;
      expect(eye.sight, sight + 30);
      final r = Robot(998, RobotType.soldier, ice.column, health: 90000)
        ..distance = 11 * units;
      int walk() {
        r.distance = 11 * units;
        g.robots
          ..clear()
          ..add(r);
        g.steps(5);
        return r.distance - 11 * units;
      }

      for (final t in g.towers) {
        t.offline = t == ice ? 0 : 10000;
      }
      final slow = walk();
      ice.surged = true;
      expect(walk(), lessThan(slow));
    });

    test(
      'Máy chỉ huy để dành và lên cho tháp đánh nhiều nhất, phát lại đúng',
      () {
        final templates = loadTemplates(paths: true);
        var ups = 0;
        for (final n in [21, 26, 31, 36, 41]) {
          final s = templates[(chapterOf(n) - 2) % 10].generate(
            n,
            loadChapter().last,
          );
          final p = _won(n - 1);
          p.passives[Passive.generator] = 5;
          p.passives[Passive.wall] = 5;
          final g = Game(
            s,
            seed: n,
            level: n,
            progress: p,
            loadout: Loadout(
              towers: [
                for (final t in [gun, TowerType.cannon, TowerType.antiAir])
                  if (s.limit?.allows({t}) ?? true) t,
              ],
              skills: [Skill.strike, Skill.repair],
            ),
          );
          final c = SiegeCommander(g)..think();
          g.start();
          while (!g.over && g.tick < 500 * hz) {
            c.think();
            final top = g.surgePick;
            final had = g.champion;
            g.step();
            if (had == null && g.champion != null) expect(g.champion, top);
          }
          if (g.champion != null) ups++;
          final copy = replay(s, record(g));
          expect(
            [copy.tick, copy.wall, copy.energy, copy.champion?.slot],
            [g.tick, g.wall, g.energy, g.champion?.slot],
            reason: 'Bài $n',
          );
        }
        expect(ups, greaterThan(0));
      },
    );
  });

  group('Màn hình', () {
    setUpAll(() => ZArt.open(bundle: _Art(), all: true));
    tearDownAll(ZArt.close);

    testWidgets('Trinh sát báo trước đầu đàn của khu', (t) async {
      final p = _won(30)
        ..prepare(loadTemplates(paths: true), loadChapter().last);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: ZDefHome(
            storage: _Save(p.encode()),
            levels: loadChapter(),
            chapters: loadTemplates(paths: true),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('continue')));
      await t.pumpAndSettle();
      expect(find.text('Giữa đợt cuối · Bướu Độc'), findsOneWidget);
      expect(find.textContaining('250 năng lượng'), findsOneWidget);
      expect({for (final z in Zone.values) z.chief}, hasLength(5));
    });

    for (final reduced in [false, true]) {
      testWidgets('Đầu đàn ra sân, chạm lên Siêu tháp ở màn 320 × 568, chữ gấp '
          'đôi, giảm rung $reduced', (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearAllTestValues);
        final p = _won(16)..reduced = reduced;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
            home: PlayScreen(
              campaign: Campaign(_Save(), p),
              level: 17,
              seed: 1,
              scenario: _short(),
              loadout: Loadout(
                towers: [gun],
                skills: [Skill.strike, Skill.repair],
              ),
            ),
          ),
        );
        await t.pump();
        final state = t.state<PlayScreenState>(find.byType(PlayScreen));
        final g = state.game..energy = 9000;
        _toLast(g);
        while (g.leader == null) {
          state.advance(33334);
        }
        await t.pump();
        expect(find.textContaining('Bướu Độc'), findsNothing);
        expect(find.textContaining('Cục Băng ra sân'), findsOneWidget);
        g.energy = 300;
        state.selected = 2;
        t.element(find.byType(PlayScreen)).markNeedsBuild();
        await t.pump();
        await t.tap(find.text('Siêu tháp'));
        await t.pump();
        expect(g.champion, g.at(2));
        expect(find.textContaining('Sát thương ×2,5'), findsOneWidget);
        for (var i = 0; i < 6 * hz && !g.over; i++) {
          state.advance(33334);
          if (i % 9 == 0) await t.pump();
        }
        expect(t.takeException(), isNull);
      });
    }
  });
}
