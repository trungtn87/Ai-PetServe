import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';
import 'herds_art_test.dart' show board;
import 'ui_test.dart' show MemorySave, tap, stage;
import 'visual_fixture.dart';

Progress setup(int n) {
  final p = Progress()..chapter = chapterOf(n);
  for (int i = 1; i < n; i++) {
    p.stars[i] = 3;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 7;
  }
  p.prepare(loadTemplates(paths: true), loadChapter().last);
  return p;
}

Scenario sample(int n) => Scenario(
  List.filled(5, [(tick: 90 * hz, column: 1, type: RobotType.soldier)]),
  10,
  {},
  lanes: laneOf(switch (missionAt(n)!) {
    MissionKind.truck => LaneKind.curves,
    MissionKind.thief => LaneKind.mergeThree,
    _ => LaneKind.split,
  }, n),
).campaign(n);

void breakWall(PlayScreenState state) {
  for (int i = 0; i < 12; i++) {
    state.game.robots.add(Robot(900 + i, RobotType.breaker, 1)..distance = end);
  }
  state.advance(100000);
}

void main() {
  loadVisualFixture();
  for (final n in [57, 59, 62, 64]) {
    final kind = missionAt(n)!;
    testWidgets('Trinh sát · ${kind.label}', (tester) async {
      phone(tester);
      final p = setup(n);
      await tester.pumpWidget(
        testApp(
          Base(
            campaign: Campaign(MemorySave(), p),
            items: catalog,
            levels: loadChapter(),
            chapters: loadTemplates(paths: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Chiến dịch');
      expect(find.text(kind.label), findsWidgets);
      if (n == 57) await shot('mission_map');
      await stage(tester, n);
      expect(find.text(kind.hint), findsOneWidget);
      await shot('mission_${kind.name}_scout');
    });

    testWidgets('Đang đánh · ${kind.label}', (tester) async {
      phone(tester);
      final p = setup(n);
      final s = sample(n);
      const team = [
        TowerType.gun,
        TowerType.cannon,
        TowerType.beam,
        TowerType.ice,
      ];
      await tester.pumpWidget(
        testApp(
          PlayScreen(
            campaign: Campaign(MemorySave(), p),
            scenario: s,
            level: n,
            loadout: Loadout(
              towers: team,
              skills: [Skill.strike, Skill.repair],
            ),
          ),
        ),
      );
      final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
      final g = state.game..wave = 3;
      g.durations.addAll([300, 600, 700]);
      expect(sheetsFor(g), contains('missions'));
      await tap(tester, 'Bắt đầu');
      final m = g.mission!;
      g.steps(14 * hz);
      if (kind == MissionKind.hive) m.destroyed = 1;
      if (kind == MissionKind.thief) {
        final r = m.target!;
        r.follow(r.goal - units ~/ 4 - 1);
        g.step();
        r.follow(r.goal ~/ 2);
        m.lost = 1;
      }
      if (m.maxHealth > 0) m.health = m.maxHealth * 71 ~/ 100;
      g.energy = 1600;
      for (final (i, slot) in g.seats.indexed) {
        g.build(slot, team[i % 4]);
      }
      final lanes = s.lanes!.lanes;
      for (int i = 0; i < 14; i++) {
        final path = lanes[i % lanes.length];
        g.robots.add(
          Robot(
              100 + i,
              i % 3 == 0 ? RobotType.heavy : RobotType.soldier,
              1,
              health: 2000,
            )
            ..path = path
            ..follow(path.length * units * (i + 1) ~/ 21),
        );
      }
      state.advance(200000);
      await tester.pump();
      await shot('mission_${kind.name}');
      if (kind == MissionKind.hive) {
        breakWall(state);
        await tester.pumpAndSettle();
        expect(g.wall, 0);
        expect(g.phase, Phase.lost);
        expect(find.textContaining('Tường thép đã vỡ'), findsOneWidget);
        await shot('mission_hive_lost');
      } else {
        if (kind == MissionKind.thief) {
          m.lost = 2;
          m.target!.follow(1);
        } else {
          m.health = 1;
          g.robots.insert(
            0,
            Robot(888, RobotType.heavy, m.x.round())
              ..distance = (m.y * units).round(),
          );
        }
        state.advance(100000);
        state.advance(1000000);
        await tester.pumpAndSettle();
        expect(g.phase, Phase.lost);
        expect(g.stars, 0);
        expect(p.relief[n]!.losses, 1);
        expect(find.text('Tường thép đã vỡ'), findsNothing);
        expect(find.text(m.failure), findsWidgets);
        await shot('mission_${kind.name}_lost');
      }
    });

    test('160 quái · ${kind.label}', () {
      Game crowd() {
        final g =
            Game(
                sample(n),
                seed: 1,
                level: n,
                zoneMachines: true,
                missions: true,
                freeFusion: true,
              )
              ..wave = 1
              ..start();
        if (kind == MissionKind.thief) g.steps(8 * hz);
        for (int i = 0; i < 160; i++) {
          g.robots.add(
            Robot(100 + i, RobotType.heavy, 1 + i % 7, health: 100000)
              ..distance = 5 * units
              ..bound = 2000,
          );
        }
        return g;
      }

      // Chạy nóng trên bàn riêng để không tính lúc máy ảo biên dịch.
      // Bàn đo bắt đầu từ đầu chặng, xe vẫn chạy suốt 500 nhịp.
      crowd().steps(1500);
      final g = crowd(), m = g.mission!;
      final before = g.tick;
      final watch = Stopwatch()..start();
      g.steps(500);
      watch.stop();
      expect(g.tick - before, 500);
      expect(g.robots.length, greaterThanOrEqualTo(160));
      final canvas = TestRecordingCanvas();
      board(g).paint(canvas, const Size(364, 700));
      final us = watch.elapsedMicroseconds / 500,
          calls = canvas.invocations.length;
      // ignore: avoid_print
      print('${m.kind.label} · $us μs · $calls lệnh');
      expect(us, lessThan(1000));
      expect(calls, lessThanOrEqualTo(900));
    });
  }
  testWidgets(
    'Kết quả chỉ nhắc Về bài giữ tường khi còn việc và thua đủ 5 lượt',
    (tester) async {
      phone(tester);
      Future<void> lose(Relief relief) async {
        final p = setup(57)..relief[57] = relief;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          testApp(
            PlayScreen(
              campaign: Campaign(MemorySave(), p),
              scenario: p.battle(57)!,
              level: 57,
              loadout: Loadout(towers: [TowerType.cannon], skills: []),
            ),
          ),
        );
        await tap(tester, 'Bắt đầu');
        final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
        breakWall(state);
        await tester.pumpAndSettle();
        expect(state.game.phase, Phase.lost);
      }

      final hint = find.textContaining('Về bài giữ tường');
      await lose(Relief(losses: 3));
      expect(hint, findsNothing);
      await lose(Relief(losses: 4));
      expect(find.textContaining('Đã thua 5 lượt'), findsOneWidget);
      expect(hint, findsOneWidget);
      await lose(Relief(losses: 5, rolls: 1));
      expect(find.textContaining('Thua thêm 4 lượt'), findsOneWidget);
      expect(hint, findsOneWidget);
      await lose(Relief(losses: 5, eased: ['mission']));
      expect(hint, findsNothing);
    },
  );

  testWidgets('Đủ 5 lượt được trở về bài giữ tường dù đã đổi bản đồ', (
    tester,
  ) async {
    phone(tester);
    final p = setup(57)..relief[57] = Relief(losses: 5, rolls: 1);
    await tester.pumpWidget(
      testApp(
        Base(
          campaign: Campaign(MemorySave(), p),
          items: catalog,
          levels: loadChapter(),
          chapters: loadTemplates(paths: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    await stage(tester, 57);
    await tap(tester, 'Về bài giữ tường');
    expect(p.battle(57)!.missionFor(57), isNull);
    expect(p.relief[57]!.left, 0);
  });
}
