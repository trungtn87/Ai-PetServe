import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';
import 'herds_art_test.dart' show board;
import 'ui_test.dart' show MemorySave, cell, tap;

Future<void> _loadFonts() async {
  final root = '${packageRoot()}/../../assets/fonts';
  final loader = FontLoader('BeVietnamPro');
  for (final f in [
    'BeVietnamPro-Regular.ttf',
    'BeVietnamPro-SemiBold.ttf',
    'BeVietnamPro-Bold.ttf',
  ]) {
    final bytes = File('$root/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await iconLoader.load();
  }
}

/// Đọc tranh thẳng từ thư mục gói để ảnh chuẩn có đủ quái và tháp.
class _ArtFiles extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

Widget _app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(
    fontFamily: 'BeVietnamPro',
    useMaterial3: true,
    brightness: Brightness.dark,
  ),
  home: child,
);
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> shot(String name) async {
  if (Platform.isLinux) {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/linux/machine_$name.png'),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    await ZArt.open(bundle: _ArtFiles(), all: true);
  });
  tearDownAll(ZArt.close);

  Future<PlayScreenState> open(
    WidgetTester tester,
    ZoneMachine kind, {
    bool extra = false,
    bool empty = false,
  }) async {
    phone(tester);
    if (extra) tester.view.physicalSize = const Size(360, 800);
    final n = 56 + kind.index * 5;
    final p = Progress()..chapter = chapterOf(n);
    for (int i = 1; i < n; i++) {
      p.stars[i] = 3;
    }
    const team = [
      TowerType.gun,
      TowerType.cannon,
      TowerType.coil,
      TowerType.antiAir,
      TowerType.ice,
    ];
    for (final t in team) {
      p.towers[t] = 7;
    }
    final map = laneOf(
      [
        LaneKind.cross,
        LaneKind.four,
        LaneKind.merge,
        LaneKind.snake,
        LaneKind.split,
      ][kind.index],
      n,
    );
    final s = Scenario(
      List.filled(5, [(tick: 90 * hz, column: 2, type: RobotType.soldier)]),
      10,
      {},
      lanes: map,
    ).campaign(n);
    await tester.pumpWidget(
      _app(
        PlayScreen(
          campaign: Campaign(MemorySave(), p),
          scenario: s,
          level: n,
          loadout: Loadout(towers: team, skills: [Skill.strike, Skill.repair]),
        ),
      ),
    );
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    final g = state.game..energy = 5000;
    expect(sheetsFor(g), contains('zone_machines'));
    expect(ZArt.current.value!.loaded('zone_machines'), isTrue);
    for (final (i, slot) in g.seats.indexed) {
      expect(g.build(slot, team[i % team.length]), isTrue);
    }
    g.wave = 5;
    await tap(tester, 'Bắt đầu');
    if (extra) {
      state.payout = const Payout(300, 3, true, 3);
      g.phase = Phase.won;
      expect(g.extend(), isTrue);
      g.start();
    }
    g.waveTick = 21 * hz;
    g.machine!
      ..charges = empty ? 0 : 3
      ..chargeTicks = 8 * hz;
    for (int i = 0; i < 17; i++) {
      final path = map.lanes[i % map.lanes.length];
      final r = Robot(
        100 + i,
        [RobotType.heavy, RobotType.soldier, RobotType.runner][i % 3],
        1,
        health: 12000,
      )..path = path;
      r.follow(((2.2 + i * .58) * units).round());
      g.robots.add(r);
    }
    await tester.pump(const Duration(milliseconds: 100));
    return state;
  }

  final button = find.byKey(const ValueKey('zone-machine'));
  for (final kind in ZoneMachine.values) {
    testWidgets('Máy chạy · ${kind.label}', (tester) async {
      final play = await open(tester, kind);
      final g = play.game, m = g.machine!;
      expect(m.ready, isTrue);
      await tester.tap(button);
      await tester.pump();
      expect(m.runs, 1);
      for (int i = 0; i < (kind == ZoneMachine.cocoon ? 2 : 4); i++) {
        await tester.pump(const Duration(milliseconds: 90));
      }
      expect(m.running, isTrue);
      await shot(kind.name);
      final slot = g.positions.firstWhere((s) => slotRow(s) < 13);
      await tester.tapAt(cell(tester, slotColumn(slot), slotRow(slot)));
      await tester.pump();
      expect(play.selected, slot);
    });
  }
  testWidgets('Nạp, giữ xem luật và tạm dừng', (tester) async {
    final p = await open(tester, ZoneMachine.acid, empty: true);
    await shot('empty');
    final m = p.game.machine!;
    await tester.longPress(button);
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text(m.kind.hint), findsOneWidget);
    expect(m.runs, 0);
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump();
    final before = m.chargeTicks;
    p.advance(1000000);
    expect([p.paused, m.chargeTicks], [true, before]);
  });
  testWidgets('Đánh tiếp đủ bốn nút ở 360', (tester) async {
    await open(tester, ZoneMachine.vent, extra: true);
    final buttons = [
      for (final title in ['Không kích', 'Vá tường', 'Gọi máy'])
        find.widgetWithText(TextButton, title),
    ];
    for (final f in [button, ...buttons]) {
      expect(tester.getSize(f).height, greaterThanOrEqualTo(44));
    }
    expect(
      tester.getCenter(button).dx,
      greaterThan(tester.getCenter(buttons[1]).dx),
    );
    expect(
      tester.getCenter(button).dx,
      lessThan(tester.getCenter(buttons[2]).dx),
    );
    await shot('extra');
  });

  for (final kind in ZoneMachine.values) {
    test('160 quái · ${kind.label}', () {
      final g = Game(
        const Scenario(
          [
            [(tick: 90000, column: 1, type: RobotType.soldier)],
          ],
          10,
          {},
        ),
        seed: 1,
        level: 56 + kind.index * 5,
        zoneMachines: true,
      )..start();
      for (int i = 0; i < 160; i++) {
        g.robots.add(
          Robot(100 + i, RobotType.heavy, 1 + i % 7, health: 100000)
            ..distance = 7 * units
            ..bound = 2000,
        );
      }
      final watch = Stopwatch();
      int ticks = 0, calls = 0;
      for (int i = 0; i < 6; i++) {
        g.machine!.charges = 3;
        if (kind == ZoneMachine.cocoon) {
          for (final r in g.robots) {
            r.distance = 7 * units;
          }
        }
        expect(g.activateMachine(), isTrue);
        final steps = g.machine!.duration;
        watch.start();
        g.steps(steps ~/ 2);
        watch.stop();
        final canvas = TestRecordingCanvas();
        board(g).paint(canvas, const Size(364, 700));
        if (canvas.invocations.length > calls) {
          calls = canvas.invocations.length;
        }
        watch.start();
        g.steps(steps - steps ~/ 2);
        watch.stop();
        ticks += steps;
        if (steps < hz) g.steps(hz - steps);
        for (final r in g.robots) {
          r.hp = r.maxHp;
        }
      }
      expect(g.robots, hasLength(160));
      final us = watch.elapsedMicroseconds / ticks;
      // ignore: avoid_print
      print('${kind.label} · $us μs · $calls lệnh');
      expect(us, lessThan(1000));
      expect(calls, lessThanOrEqualTo(900));
    });
  }
}
