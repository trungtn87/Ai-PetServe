import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/rng.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/area_screen.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/board_fx.dart';
import 'package:z_def/ui/mech_screen.dart';
import 'package:z_def/ui/play_screen.dart';

import 'helpers.dart';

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

final _day = DateTime(2026, 12, 25, 9);

/// Tiến trình mẫu: mới chơi, Chương 3, Chương 10 và Chương 45.
Progress _at(int stage) {
  final p = Progress();
  final chapters = const [0, 3, 10, 45][stage];
  for (var i = 1; i <= chapters * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    if (towerUnlock[t]! > chapters * 5) continue;
    p.towers[t] = const [1, 4, 7, 10][stage];
    p.ammo[t] = const [1, 2, 3, 5][stage];
  }
  if (stage == 0) return p;
  for (final x in [Passive.wall, Passive.generator, Passive.battery]) {
    p.passives[x] = const [0, 1, 3, 5][stage];
  }
  for (final s in Skill.values) {
    p.skills[s] = const [1, 2, 3, 5][stage];
  }
  for (final m in Module.values) {
    if (p.owns(m.owner)) p.modules[m.name] = stage;
  }
  if (stage < 3) return p;
  p.passives[Passive.turret] = 2;
  for (final t in p.opened) {
    p.apex[t] = Apex.of(t).first;
    p.refined[t] = 20;
  }
  p.recipes.addAll(Fusion.values.where(p.hasParents));
  return p;
}

// Cùng thứ tự trùm từng dùng trong các ca kiểm tra cơ chế cũ.
AreaRun _run(Progress p, int wave) {
  final region = wave == 5 ? 5 : wave ~/ 5 - 1;
  final r = AreaRun(Area.fromSnapshot(77, p, region: region, boss: true))
    ..wave = 6;
  r.tray.clear();
  return r;
}

AreaGame _boss(int wave) => (_run(_at(2), wave)..begin()).board;
Widget _intro(Progress p, int wave, {Key? key, AreaRun? initial}) {
  final run = initial ?? _run(p, wave);
  run.begin();
  return AreaScreen(
    key: key,
    progress: p,
    campaign: Campaign(_Save(), p),
    initial: (run, const AreaMarks(77, 100000, 100, 8, 1)),
  );
}

void _hit(AreaGame g, BossPart part, int amount) {
  g.hurt(part, amount);
}

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
  home: child,
);

void main() {
  group('Trùm theo khu', () {
    test('Chiến dịch luôn là Nữ chúa, hai chế độ kia đổi theo khu', () {
      expect(
        [for (var z = 0; z < 6; z++) BossKind.at(z)],
        [
          BossKind.queen,
          BossKind.eye,
          BossKind.giant,
          BossKind.hound,
          BossKind.queen,
          BossKind.queen,
        ],
      );
      for (final (wave, kind) in [
        (5, BossKind.queen),
        (10, BossKind.eye),
        (15, BossKind.giant),
        (20, BossKind.hound),
        (25, BossKind.queen),
        (35, BossKind.eye),
      ]) {
        expect(_boss(wave).mother!.kind, kind);
      }
      for (var floor = 1; floor <= 5; floor++) {
        expect(
          PilotRun(floor: floor, level: 1, seed: 1).bossKind,
          BossKind.at(floor - 1),
        );
      }
      final g = Game(
        const Scenario([[]], 0, {}, boss: true),
        seed: 1,
        level: 60,
        progress: _at(3),
      )..start();
      expect(g.mother!.kind, BossKind.queen);
    });

    test('Mắt chúa nhắm chịu một phần tư, mở chịu gấp rưỡi', () {
      final g = _boss(10), m = g.mother!;
      expect(m.pods, isEmpty);
      final full = m.core.hp;
      _hit(g, m.core, 40);
      expect(full - m.core.hp, 60);
      while (!m.shut) {
        g.step();
      }
      expect(m.clock, BossBattle.eyeOpen);
      final shut = m.core.hp;
      _hit(g, m.core, 40);
      expect(shut - m.core.hp, 10);
      while (m.shut) {
        g.step();
      }
      expect(m.clock, BossBattle.eyeCycle);
    });

    test('Mắt chúa mất nửa máu thì rụng sáu mắt con, đúng một lần', () {
      final g = _boss(10), m = g.mother!;
      int flying() => g.robots
          .where((r) => r.type == RobotType.flying && r.summoned)
          .length;
      expect(m.split, isFalse);
      _hit(g, m.core, m.core.maxHp * 2 ~/ 5);
      expect(m.split, isTrue);
      g.step();
      expect(flying(), 6);
      _hit(g, m.core, 10);
      g.step();
      expect(flying(), 6);
    });

    test('Bình độc vỡ nổ trúng quái quanh đó, không trúng con ở xa', () {
      final g = _boss(15), m = g.mother!;
      Robot put(int column, int distance) {
        final r = Robot(9000 + column, RobotType.heavy, column, born: g.tick)
          ..distance = distance;
        g.robots.add(r);
        return r;
      }

      m.core.distance = 5 * units;
      for (final pod in m.pods) {
        pod.distance = 5 * units;
      }
      final near = put(2, 5 * units), far = put(7, 11 * units);
      final before = (near.hp, far.hp);
      _hit(g, m.pods.first, m.pods.first.hp);
      expect(m.sides, 1);
      expect(near.hp, before.$1 - near.maxHp * 3 ~/ 5);
      expect(far.hp, before.$2);
    });

    test('Vũng độc khóa tháp gần nhất đúng 4 giây', () {
      final run = _run(_at(2), 15);
      for (final slot in [3, 7]) {
        run.tray.add(run.board.preview(slot, TowerType.gun));
        expect(run.put(0, slot), isTrue);
      }
      run.begin();
      final g = run.board;
      final m = g.mother!;
      while (m.clock < BossBattle.castEvery) {
        g.step();
      }
      expect(g.at(3)!.offline, greaterThan(0));
      expect(g.at(7)!.offline, 0);
      g.steps(4 * hz);
      expect(g.at(3)!.offline, 0);
    });

    test('Hai đầu bên che đầu giữa, hạ đầu nào mất luồng lửa đầu đó', () {
      final g = _boss(20), m = g.mother!;
      final full = m.core.hp;
      _hit(g, m.core, 100);
      expect(full - m.core.hp, 50);
      void breathe() {
        do {
          g.step();
        } while (m.clock % BossBattle.castEvery != 0);
      }

      breathe();
      expect(m.targets, unorderedEquals([4, 3, 5]));
      _hit(g, m.pods.first, m.pods.first.hp);
      expect(m.core.hp, greaterThan(0), reason: 'đầu bên có máu riêng');
      breathe();
      expect(m.targets, unorderedEquals([4, 5]));
      _hit(g, m.pods.last, m.pods.last.hp);
      final open = m.core.hp;
      _hit(g, m.core, 100);
      expect(open - m.core.hp, 100);
    });

    test('Hạ thân thì trận thắng và các bộ phận mất theo', () {
      for (final wave in [10, 15, 20]) {
        final g = _boss(wave), m = g.mother!;
        for (var i = 0; i < 40 && m.core.hp > 0; i++) {
          _hit(g, m.core, m.core.maxHp);
        }
        expect(m.core.hp, 0);
        expect(m.sides, 0);
      }
    });

    test('Máy xếp từ đầu hạ được cả ba trùm mới', () {
      final p = _at(2), snapshot = p.encode(includeLevels: false);
      // Dùng đúng sáu cách xếp được phép khi tính Bạc. Không phải lúc nào
      // ván tính kỹ cũng là ván cao điểm nhất của một khu.
      bool defeat(AreaBot bot, AreaStyle style, int seed) {
        final run = AreaRun(bot.area), rng = SeededRng(seed);
        for (var wave = 1; wave <= 6; wave++) {
          bot.plan(run, style, rng);
          expect(run.begin(), isTrue);
          final g = run.board;
          while (!g.over) {
            run.step();
          }
          if (g.phase != Phase.won) return false;
          if (wave == 6) {
            expect(g.mother!.kind, BossKind.at(bot.area.region));
            expect(g.mother!.core.hp, 0);
          }
        }
        return true;
      }

      for (final region in [1, 2, 3]) {
        for (var seed = 1; seed <= 10; seed++) {
          final marks = rateArea(
            seed * 101,
            snapshot,
            region: region,
            boss: true,
          );
          final bot = AreaBot(
            Area.fromSnapshot(marks.seed, p, region: region, boss: true),
          );
          expect(marks.cleared, greaterThanOrEqualTo(8));
          expect(
            defeat(bot, AreaStyle.careful, 1) ||
                [
                  900,
                  901,
                  902,
                  903,
                  904,
                ].any((s) => defeat(bot, AreaStyle.slip, s)),
            isTrue,
            reason: 'Vùng $region, hạt ${seed * 101}',
          );
        }
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  group('Lái máy', () {
    test('Chiêu nào cũng báo trước, luôn có chỗ đứng an toàn', () {
      for (final floor in [2, 3, 4]) {
        final run = PilotRun(floor: floor, level: 24, seed: 9);
        final bot = PilotBot(run, 2, 4);
        final seen = <Hazard>{};
        while (run.seconds < bossSecond + 30 && !run.over) {
          bot.think();
          run.step();
          run.boss?.hp = run.boss!.maxHp;
          seen.addAll(run.hazards);
          final live = run.hazards.where((h) => h.live(run.tick)).toList();
          if (live.isEmpty) continue;
          final safe = [
            for (var c = .8; c <= 6.2; c += .1)
              if (live.every(
                (h) => (h.at(run.tick) - c).abs() >= h.width / 2 + .4,
              ))
                c,
          ];
          expect(safe, isNotEmpty);
        }
        expect(seen.length, greaterThan(3), reason: 'tầng $floor');
        for (final h in seen) {
          expect(h.kind, run.bossKind);
          expect(h.from - h.shown, greaterThanOrEqualTo(.9 * pilotHz));
        }
      }
    });

    test('Trùm mới khó ngang Nữ chúa với máy vừa sức', () {
      for (final (floor, level) in [(1, 1), (2, 3), (3, 5), (4, 6)]) {
        var won = 0;
        for (var seed = 1; seed <= 20; seed++) {
          final run = PilotRun(floor: floor, level: level, seed: seed * 977);
          final bot = PilotBot(run, 1, seed);
          while (!run.over && run.seconds < 240) {
            bot.think();
            run.step();
          }
          if (run.won) won++;
        }
        expect(won, greaterThanOrEqualTo(18), reason: 'tầng $floor');
      }
    });
  });

  test('Lưu số lần hạ trùm và nút rung, bản lưu cũ giữ nguyên', () {
    final old = _at(1).encode();
    final p = Progress.decode(old);
    expect(p.encode(), old);
    expect(p.buzz, isTrue);
    expect(p.beaten(BossKind.queen), 3, reason: 'ba chương đã thắng');
    expect(p.beaten(BossKind.eye), 0);
    p
      ..felled(BossKind.queen)
      ..felled(BossKind.eye)
      ..buzz = false;
    final again = Progress.decode(p.encode());
    expect(again.beaten(BossKind.queen), 4);
    expect(again.beaten(BossKind.eye), 1);
    expect(again.buzz, isFalse);
    // Trùm của bản mới hơn thì bỏ qua, không hỏng cả bản lưu.
    final odd = jsonDecode(p.encode()) as Map<String, dynamic>;
    odd['bosses'] = {'dragon': 2, 'eye': 5};
    expect(Progress.decode(jsonEncode(odd)).beaten(BossKind.eye), 5);
  });

  test('Thua khi còn dư năng lượng thì nhắc xây thêm, không bảo dời tháp', () {
    final g = Game(loadScenario(), seed: 1);
    expect(g.build(3, TowerType.gun), isTrue);
    g.start();
    while (g.phase == Phase.battle) {
      g.step();
    }
    expect(g.phase, Phase.lost);
    expect(g.lossHint, startsWith('Còn dư '));
    expect(g.lossHint, contains('ô trống'));
  });

  test('Đếm quái hạ liền, nghỉ quá một giây thì đếm lại', () {
    final g = Game(
      const Scenario(
        [
          [(tick: 90 * hz, column: 1, type: RobotType.soldier)],
        ],
        10,
        {},
      ),
      seed: 1,
    )..start();
    final fx = BoardFx();
    void kill(int n) {
      for (var i = 0; i < n; i++) {
        g.robots.add(
          Robot(500 + i + g.tick * 50, RobotType.soldier, 2, born: 0),
        );
      }
      fx.observe(g);
      g.robots.clear();
      g.step();
      fx.observe(g);
    }

    kill(5);
    kill(4);
    expect(fx.combo, 9);
    g.steps(2 * hz);
    kill(1);
    expect(fx.combo, 1);
  });

  group('Màn hình', () {
    setUpAll(() => ZArt.open(bundle: _Art(), all: true));

    Future<void> view(WidgetTester tester, Size size, double scale) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }

    testWidgets('Sinh tồn: trùm ra mắt, rung, chạm để bỏ qua, hạ thì ghi sổ', (
      tester,
    ) async {
      final taps = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            taps.add(call.arguments as String);
          }
          return null;
        },
      );
      await view(tester, const Size(412, 915), 1);
      final campaign = Campaign(_Save(), _at(3));
      final run = _run(campaign.progress, 10);
      await tester.pumpWidget(
        _app(_intro(campaign.progress, 10, initial: run)),
      );
      await tester.pump();
      final battle = run.board;
      expect(find.text('MẮT CHÚA'), findsOneWidget);
      expect(taps, ['HapticFeedbackType.heavyImpact']);
      expect(battle.tick, 0);
      await tester.tap(find.byKey(const Key('boss-intro')));
      await tester.pump();
      expect(find.text('MẮT CHÚA'), findsNothing);
      battle.hurt(battle.mother!.core, battle.mother!.core.maxHp * 4);
      for (var i = 0; i < 200 && battle.fighting; i++) {
        battle.robots
            .where((r) => r is! BossPart)
            .toList()
            .forEach((r) => battle.hurt(r, r.maxHp * 10));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(battle.phase, Phase.won);
      expect(campaign.progress.beaten(BossKind.eye), 1);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Đã hạ Mắt chúa'), findsOneWidget);
      expect(taps, hasLength(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Vừa thắng bài chiến dịch thì trận vẫn vẽ đủ tới màn kết quả', (
      tester,
    ) async {
      await view(tester, const Size(412, 915), 1);
      // Bài có tên chương mới báo hướng của đợt sau.
      final s = Scenario(
        singleSoldierWaves().waves,
        10,
        loadScenario().rewards,
        chapterName: 'Bầy ký sinh',
      );
      await tester.pumpWidget(
        _app(
          PlayScreen(
            campaign: Campaign(_Save(), _at(1)),
            scenario: s,
            level: 8,
            loadout: Loadout.trial,
          ),
        ),
      );
      await tester.pump();
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      for (final slot in [1, 2, 3]) {
        play.game.build(slot, TowerType.gun);
      }
      play.game.start();
      while (!play.game.over) {
        play.advance(33333);
        if (play.game.phase == Phase.choice) {
          play.game.choose(play.game.choices.first);
        }
      }
      expect(play.game.phase, Phase.won);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Đợt 4/4'), findsOneWidget);
      expect(find.text('Đợt tiếp'), findsNothing);
      play.advance(900000);
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Từ Chương 2 thắng xong được hỏi đánh tiếp trước.
      await tester.tap(find.text('Cất thưởng'));
      await tester.pump();
      expect(find.text('Chiến thắng'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Tắt rung hoặc bật Giảm rung thì máy không rung', (
      tester,
    ) async {
      final taps = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') taps.add('$call');
          return null;
        },
      );
      for (final quiet in [true, false]) {
        final p = _at(2)
          ..buzz = !quiet
          ..reduced = !quiet;
        await tester.pumpWidget(_app(_intro(p, 15, key: UniqueKey())));
        await tester.pump(const Duration(milliseconds: 35));
      }
      await tester.pumpWidget(const SizedBox());
      expect(taps, isEmpty);
    });

    testWidgets('Lái máy: trùm ra mắt thì ván đứng, hạ trùm ghi sổ', (
      tester,
    ) async {
      await view(tester, const Size(412, 915), 1);
      final p = _at(2)
        ..hangar.floor = 3
        ..hangar.level = 40;
      await tester.pumpWidget(
        _app(
          MechScreen(
            campaign: Campaign(_Save(), p),
            seed: 5,
            clock: () => _day,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vào trận'));
      await tester.pump();
      final state = tester.state<MechScreenState>(find.byType(MechScreen));
      final run = state.run!, bot = PilotBot(run, 2, 3);
      while (run.bossAt == null) {
        bot.think();
        state.advance(16667);
      }
      state.advance(16667);
      await tester.pump();
      expect(find.text('KHỔNG LỒ ĐỘC'), findsOneWidget);
      expect(find.text(BossKind.giant.dodge), findsOneWidget);
      final at = run.tick;
      state.advance(100000);
      expect(run.tick, at);
      await tester.pump();
      await tester.tap(find.byKey(const Key('boss-intro')));
      while (!run.over) {
        bot.think();
        state.advance(16667);
      }
      expect(run.won, isTrue);
      expect(p.beaten(BossKind.giant), 1);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.3),
      (Size(412, 915), 2.0),
      (Size(800, 1280), 1.0),
    ]) {
      testWidgets('Vừa màn ${size.width}×${size.height}, chữ ×$scale', (
        tester,
      ) async {
        await view(tester, size, scale);
        for (final wave in [10, 15, 20]) {
          final p = _at(2);
          await tester.pumpWidget(_app(_intro(p, wave, key: UniqueKey())));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 750));
          expect(find.byKey(const Key('boss-intro')), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 1500));
          await tester.pump(const Duration(milliseconds: 100));
        }
        final p = _at(2)..felled(BossKind.hound);
        await tester.pumpWidget(
          _app(
            ZDefHome(
              key: UniqueKey(),
              storage: _Save(p.encode()),
              levels: loadChapter(),
              chapters: loadTemplates(paths: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sổ quan sát'));
        await tester.tap(find.text('Sổ quan sát'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Khổng lồ độc'));
        expect(find.text('Chưa hạ lần nào'), findsNWidgets(2));
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}
