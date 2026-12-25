import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/campaign_view.dart';
import 'package:z_def/ui/extra_view.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';

class _Save implements ZDefStorage {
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

/// Hai đợt ngắn, đợt cuối mười quái chạy.
Scenario _short({int each = 10, RobotType type = RobotType.runner}) => Scenario(
  [
    [(tick: 0, column: 4, type: RobotType.swarm)],
    [
      for (var i = 0; i < each; i++)
        (tick: i * hz, column: 1 + i % 7, type: type),
    ],
  ],
  1,
  loadChapter().last.rewards,
  parts: const {RobotType.runner: 2},
);

Game _game(Progress p, int level, {Scenario? scenario}) => Game(
  scenario ?? _short(),
  seed: 2,
  level: level,
  progress: p,
  loadout: Loadout(
    towers: [TowerType.gun, TowerType.cannon],
    skills: [Skill.strike],
  ),
)..energy = 9000;

/// Xây kín rồi đánh tới lúc thắng.
Game _win(Game g) {
  for (final (i, slot) in g.positions.indexed) {
    g.build(slot, g.loadout.towers.elementAt(i % 2));
  }
  _finish(g);
  expect(g.phase, Phase.won);
  return g;
}

void _finish(Game g) {
  if (!g.fighting) g.start();
  final from = g.tick;
  while (!g.over) {
    if (g.phase == Phase.choice) g.choose(g.choices.first);
    if (g.tick - from > 1500 * hz) fail('Trận không dứt');
    g.step();
  }
}

/// Bỏ hết tháp để đợt sau vỡ tường.
void _strip(Game g) {
  for (final t in [...g.towers]) {
    g.sell(t.slot);
  }
}

/// Kéo quái sát tường về giữa bàn để đo lâu mà không thua.
void _hold(Game g) {
  for (final r in g.robots) {
    if (r.y > 10) r.distance = 4 * units;
  }
}

const _pay = Payout(100, 2, true, 2), _again = Payout(100, 2, false, 0);

void main() {
  group('Luật đánh tiếp', () {
    test('Có từ Chương 2, không có ở bài trùm, không quá năm đợt', () {
      expect(_win(_game(_won(4), 5)).canExtend, isFalse);
      expect(_win(_game(_won(5), 6)).canExtend, isTrue);
      expect(Extra.open(10), isFalse);
      final g = _win(_game(_won(16), 17));
      for (var i = 1; i <= Extra.most; i++) {
        expect(g.canExtend, isTrue);
        expect(g.extend(), isTrue);
        expect(g.extra, i);
        g.start();
        while (!g.over) {
          for (final r in [...g.robots]) {
            r.hp = 1;
          }
          g.step();
          if (g.tick > 3000 * hz) fail('Trận không dứt');
        }
        expect(g.phase, Phase.won);
        expect(g.cleared, i);
      }
      expect(g.canExtend, isFalse);
      expect(g.extend(), isFalse);
    });

    test('Chưa thắng hoặc đã thua thì không gọi được đợt thêm', () {
      final g = _game(_won(16), 17);
      expect(g.extend(), isFalse);
      g.start();
      expect(g.extend(), isFalse);
      expect(g.call(), isFalse);
      _finish(g);
      expect(g.phase, Phase.lost);
      expect(g.canExtend, isFalse);
    });

    test(
      'Quái trâu hơn mỗi đợt, ra dày hơn; tháp và năng lượng giữ nguyên',
      () {
        expect(Extra.health(6, 1), 1.7);
        expect(Extra.health(17, 2), closeTo(2.3 * 2.3, 1e-9));
        expect(Extra.health(61, 1), 2.4);
        final g = _win(_game(_won(16), 17));
        final normal = RobotType.runner.hp * g.scenario.robotHp / 100;
        final towers = [for (final t in g.towers) (t.slot, t.battleLevel)];
        final (energy, wall) = (g.energy, g.wall);
        g.extend();
        expect(g.phase, Phase.rest);
        expect([for (final t in g.towers) (t.slot, t.battleLevel)], towers);
        expect((g.energy, g.wall), (energy, wall));
        while (!g.fighting) {
          g.step();
        }
        final seen = <int, Robot>{};
        var last = 0;
        while (g.fighting && seen.length < 10) {
          g.step();
          for (final r in g.robots) {
            if (seen.containsKey(r.id)) continue;
            seen[r.id] = r;
            last = g.waveTick;
          }
        }
        expect(seen, hasLength(10));
        expect(last, lessThan(9 * hz * .4 + 6));
        expect(seen.values.first.maxHp, closeTo(normal * 2.3, 1.5));
      },
    );

    test('Bàn quá đông thì quái sau chờ ở cổng, vẫn ra đủ', () {
      final g = _win(_game(_won(16), 17, scenario: _short(each: 200)));
      g.extend();
      _strip(g);
      g.start();
      var most = 0;
      final seen = <int>{};
      while (g.fighting) {
        // Giữ tường để đếm hết quái.
        seen.addAll(g.robots.map((r) => r.id));
        _hold(g);
        most = most < g.robots.length ? g.robots.length : most;
        if (seen.length == 200 || g.tick > 900 * hz) break;
        g.step();
      }
      expect(most, lessThanOrEqualTo(Extra.crowd));
    });

    test('Sao và lý do chốt từ lúc thắng dù đợt thêm vỡ tường', () {
      final g = _win(_game(_won(16), 17));
      final (stars, reasons) = (g.stars, g.starReasons);
      expect(stars, greaterThan(0));
      g.extend();
      _strip(g);
      _finish(g);
      expect(g.phase, Phase.lost);
      expect(g.stars, stars);
      expect(g.starReasons, reasons);
      expect(g.cleared, 0);
    });

    test('Đánh lại theo nhật ký lệnh ra đúng kết quả cũ', () {
      final s = _short(each: 3, type: RobotType.swarm);
      final g = Game(
        s,
        seed: 2,
        level: 17,
        progress: _won(16),
        loadout: Loadout(towers: [TowerType.gun], skills: []),
      );
      for (final slot in g.positions.take(3)) {
        g.build(slot, TowerType.gun);
      }
      _finish(g);
      expect(g.phase, Phase.won);
      g.extend();
      g.start();
      g.steps(3 * hz);
      g.call();
      g.steps(hz);
      g.steer(6);
      _finish(g);
      expect(g.mech!.calls, 1);
      final again = replay(s, record(g));
      expect(again.tick, g.tick);
      expect(again.phase, g.phase);
      expect(again.wall, g.wall);
      expect(again.mech!.dealt, g.mech!.dealt);
    });
  });

  group('Máy chiến đấu', () {
    Game ready(Rig rig, {int level = 3}) {
      final p = _won(16);
      p.hangar
        ..opened.add(rig)
        ..rig = rig
        ..level = level;
      final g = _win(_game(p, 17, scenario: _short(each: 200)));
      g.extend();
      _strip(g);
      g.start();
      return g;
    }

    for (final rig in Rig.values) {
      test('${rig.label} đánh được quái, ở 20 giây rồi sạc 70 giây', () {
        final g = ready(rig);
        g.steps(5 * hz);
        expect(g.call(), isTrue);
        expect(g.mech!.active, isTrue);
        expect(g.call(), isFalse);
        final from = g.tick;
        while (g.mech!.active) {
          if (g.over) fail('Hết trận khi máy còn đứng');
          _hold(g);
          g.step();
        }
        expect(g.tick - from, WallMech.stay);
        expect(g.mech!.dealt, greaterThan(0));
        expect(g.mech!.wait, WallMech.recharge);
        expect(g.call(), isFalse);
      });
    }

    test('Máy cấp cao gánh nhiều hơn, nhưng có trần và sàn', () {
      expect(WallMech(Rig.gun, 1, 40).share, 50);
      expect(WallMech(Rig.gun, 90, 4).share, 200);
      final par = WallMech.par(20);
      expect(WallMech(Rig.gun, par, 20).share, 100);
      expect(WallMech(Rig.gun, par + 1, 20).share, 110);
    });

    test('Kéo thì máy theo tay, chưa kéo thì máy tự đi', () {
      final g = ready(Rig.gun);
      g.steps(2 * hz);
      g.call();
      expect(g.steer(0), isFalse);
      expect(g.steer(8), isFalse);
      expect(g.mech!.aim, isNull);
      final to = g.mech!.column < 4 ? 7 : 1;
      expect(g.steer(to), isTrue);
      expect(g.steer(to), isFalse);
      g.steps(2 * hz);
      expect(g.mech!.column, to);
      expect(g.mech!.power(100), 300 * g.mech!.share / 100 * 1.25);
    });

    test('Trận thường không có máy nên luật cũ không đổi', () {
      final g = _win(_game(_won(16), 17));
      expect(g.mech, isNull);
      expect(g.mechShare, 0);
      expect(g.steer(3), isFalse);
    });
  });

  group('Thưởng', () {
    test('Cất ở đợt nào nhận đủ phần đợt đó', () {
      for (final (pay, full) in [
        (_pay, [20, 50, 100, 180, 300]),
        (_again, [6, 16, 33, 60, 100]),
      ]) {
        for (var stop = 1; stop <= Extra.most; stop++) {
          final p = _won(17)..parts = 1000;
          for (var n = 1; n <= stop; n++) {
            p.stakeExtra(n - 1, pay);
            p.clearExtra(17, n, pay);
          }
          expect(p.parts, 1000 + full[stop - 1]);
          expect(p.extras, {17: stop});
        }
      }
    });

    test('Vỡ tường hoặc tắt máy giữa đợt còn đúng một phần ba', () {
      final storage = <String>[];
      final p = _won(17)..parts = 1000;
      p.stakeExtra(0, _pay);
      storage.add(p.encode());
      p.clearExtra(17, 1, _pay);
      p.stakeExtra(1, _pay);
      p.clearExtra(17, 2, _pay);
      expect(p.parts, 1050);
      p.stakeExtra(2, _pay);
      storage.add(p.encode());
      expect(Progress.decode(storage.first).parts, 1000);
      expect(Progress.decode(storage.last).parts, 1016);
      expect(Progress.decode(storage.last).extras, {17: 2});
      expect(Progress.decode(storage.last).stars[17], 2);
    });

    test('Mỗi chương một lõi, lần đầu qua đợt thêm 3', () {
      final p = _won(20);
      final kind = p.bossOf(20)!;
      final before = p.coresEarned(kind);
      expect(p.clearExtra(17, 2, _pay).core, isNull);
      expect(p.clearExtra(17, 3, _pay).core, kind);
      expect(p.coresEarned(kind), before + 1);
      expect(p.clearExtra(18, 4, _pay).core, isNull);
      expect(p.clearExtra(17, 3, _pay).core, isNull);
      expect(p.coresEarned(kind), before + 1);
      final back = Progress.decode(p.encode());
      expect(back.coresEarned(kind), before + 1);
      expect(back.extraCore(4), isTrue);
      expect(back.extraCore(3), isFalse);
    });

    test('Không ghi được đợt thêm cho bài chưa thắng hay bài không có', () {
      final p = _won(17);
      expect(() => p.clearExtra(18, 1, _pay), throwsArgumentError);
      expect(() => p.clearExtra(10, 1, _pay), throwsArgumentError);
      expect(() => p.clearExtra(17, 6, _pay), throwsArgumentError);
      expect(() => p.clearExtra(17, 0, _pay), throwsArgumentError);
    });

    test('Bản lưu cũ mở được, mục hỏng bị bỏ riêng', () {
      final old = _won(17)..parts = 321;
      expect(old.encode().contains('extras'), isFalse);
      expect(Progress.decode(old.encode()).extras, isEmpty);
      final p = _won(17)..extras.addAll({17: 3});
      final text = p.encode();
      for (final (bad, kept) in [
        ('{"17":9}', <int, int>{}),
        ('{"17":"x","16":2}', {16: 2}),
        ('{"99":2,"10":1,"a":1}', <int, int>{}),
        ('[1]', <int, int>{}),
      ]) {
        final back = Progress.decode(
          text.replaceFirst('"extras":{"17":3}', '"extras":$bad'),
        );
        expect(back.extras, kept);
        expect(back.stars, p.stars);
      }
    });
  });

  group('Màn hình', () {
    Future<(PlayScreenState, Progress, _Save)> play(
      WidgetTester t, {
      Size size = const Size(412, 915),
      double text = 1,
      bool reduced = true,
      int level = 17,
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final p = _won(level - 1)..reduced = reduced;
      final save = _Save();
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: PlayScreen(
            campaign: Campaign(save, p),
            level: level,
            seed: 2,
            scenario: _short(),
            loadout: Loadout(
              towers: [TowerType.gun, TowerType.cannon],
              skills: [Skill.strike, Skill.repair],
            ),
          ),
        ),
      );
      await t.pump();
      final state = t.state<PlayScreenState>(find.byType(PlayScreen));
      final g = state.game..energy = 9000;
      for (final (i, slot) in g.positions.indexed) {
        g.build(slot, g.loadout.towers.elementAt(i % 2));
      }
      g.start();
      return (state, p, save);
    }

    Future<void> run(WidgetTester t, PlayScreenState state) async {
      while (!state.game.over) {
        state.advance(100000);
      }
      state
        ..advance(1000000)
        ..advance(1000000);
      for (var i = 0; i < 12; i++) {
        state.advance(100000);
      }
      await t.pump();
    }

    testWidgets('Đánh tiếp, gọi máy, lái rồi cất thưởng', (t) async {
      final (state, p, save) = await play(t);
      await run(t, state);
      expect(find.text('Đã giữ được tường'), findsOneWidget);
      expect(find.byType(ExtraLadder), findsOneWidget);
      final base = p.parts;
      expect(Progress.decode(save.value).parts, base);
      await t.tap(find.text('Đánh tiếp'));
      await t.pump();
      expect(find.textContaining('Quái trâu gấp 2,3 lần'), findsOneWidget);
      while (!state.game.fighting) {
        state.advance(100000);
      }
      state.advance(1000000);
      await t.pump();
      await t.tap(find.text('Gọi máy'));
      await t.pump();
      expect(state.game.mech!.active, isTrue);
      expect(find.textContaining('Kéo ngang để lái'), findsOneWidget);
      final board = t.getRect(find.byKey(const Key('z-board')));
      await t.dragFrom(
        board.centerLeft + const Offset(20, 0),
        Offset(board.width - 40, 0),
      );
      await t.pump();
      expect(state.game.mech!.aim, 7);
      await run(t, state);
      expect(find.text('Qua đợt thêm 1'), findsOneWidget);
      final share = state.payout!.parts * 20 ~/ 100;
      expect(p.parts, base + share);
      expect(find.text('Đang giữ +$share linh kiện'), findsOneWidget);
      expect(Progress.decode(save.value).parts, base + share);
      await t.tap(find.text('Cất thưởng'));
      await t.pumpAndSettle();
      expect(find.text('Chiến thắng'), findsOneWidget);
      expect(find.text('Cất được 1 đợt thêm'), findsOneWidget);
      expect(find.textContaining('Máy súng · Gọi 1 lần'), findsOneWidget);
      expect(p.parts, base + share);
      expect(p.extras, {17: 1});
    });

    testWidgets('Vỡ tường ở đợt thêm vẫn là chiến thắng, giữ sao và thưởng', (
      t,
    ) async {
      final (state, p, save) = await play(t);
      await run(t, state);
      final (base, stars) = (p.parts, p.stars[17]);
      await t.tap(find.text('Đánh tiếp'));
      _strip(state.game);
      await run(t, state);
      expect(state.game.phase, Phase.lost);
      await t.pumpAndSettle();
      expect(find.text('Chiến thắng'), findsOneWidget);
      expect(find.text('Dừng ở đợt thêm 1'), findsOneWidget);
      expect(find.text('Thất bại'), findsNothing);
      expect((p.parts, p.stars[17]), (base, stars));
      expect(p.extras, isEmpty);
      expect(p.relief, isEmpty);
      expect(Progress.decode(save.value).parts, base);
    });

    testWidgets('Tạm dừng rồi dừng ở đây thì về màn kết quả', (t) async {
      final (state, p, _) = await play(t);
      await run(t, state);
      final base = p.parts;
      await t.tap(find.text('Đánh tiếp'));
      await t.pump();
      await t.tap(find.byTooltip('Tạm dừng'));
      await t.pump();
      await t.tap(find.textContaining('Dừng ở đây'));
      await t.pumpAndSettle();
      expect(find.text('Chiến thắng'), findsOneWidget);
      expect(find.text('Dừng ở đợt thêm 1'), findsOneWidget);
      expect(p.parts, base);
      await t.tap(find.text('Chơi lại'));
      await t.pump();
      expect(state.game.extra, 0);
      expect(find.text('Chuẩn bị'), findsOneWidget);
    });

    testWidgets('Chương 1 không hỏi đánh tiếp', (t) async {
      final (state, _, _) = await play(t, level: 4);
      await run(t, state);
      await t.pumpAndSettle();
      expect(find.text('Đánh tiếp'), findsNothing);
      expect(find.text('Chiến thắng'), findsOneWidget);
    });

    for (final (size, text) in const [
      (Size(320, 568), 2.0),
      (Size(360, 640), 1.0),
      (Size(412, 915), 1.5),
    ]) {
      for (final reduced in [false, true]) {
        testWidgets('Không tràn ở $size, chữ ×$text, giảm rung $reduced', (
          t,
        ) async {
          final (state, _, _) = await play(
            t,
            size: size,
            text: text,
            reduced: reduced,
          );
          await run(t, state);
          expect(find.text('Đánh tiếp').hitTestable(), findsOneWidget);
          await t.tap(find.text('Đánh tiếp'));
          await t.pump(const Duration(milliseconds: 100));
          while (!state.game.fighting) {
            state.advance(100000);
          }
          await t.pump();
          state.game.call();
          for (var i = 0; i < 40 && !state.game.over; i++) {
            state.advance(100000);
            await t.pump();
          }
          await run(t, state);
          await t.tap(find.text('Cất thưởng'));
          await t.pumpAndSettle();
          expect(find.byType(ExtraSummary), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('Bản đồ chiến dịch có huy hiệu đợt thêm', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: SingleChildScrollView(
            child: CampaignMap(
              zone: Zone.cold,
              current: null,
              picked: 16,
              onPick: (_) {},
              stages: [
                for (var i = 16; i <= 20; i++)
                  (
                    level: i,
                    stars: 3,
                    open: true,
                    boss: i == 20 ? BossKind.eye : null,
                    extra: i == 17 ? 3 : 0,
                  ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('+3'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Bài 2, 3 đợt thêm')),
        findsOneWidget,
      );
    });
  });
}
