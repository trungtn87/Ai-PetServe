import 'dart:io';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:z_def/core/catalog.dart';
import 'package:z_def/ui/area_screen.dart';
import 'package:z_def/ui/area_map.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/backup.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/ui/mech_screen.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/squad.dart';
import 'package:z_def/ui/tree.dart';
import 'package:z_def/ui/zones.dart';

import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/board_fx.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/board_painter.dart';

import 'helpers.dart';

/// Ảnh chuẩn chỉ so trên Linux (CI), vì chữ vẽ khác nhau giữa các hệ.
String _golden(String name) =>
    Platform.isLinux ? 'goldens/linux/$name.png' : 'goldens/$name.png';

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

Future<void> card(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(Key('card-$name')));
  await tester.pump();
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

class MemorySave implements ZDefStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String hp) async {
    value = hp;
  }

  @override
  Future<void> deleteSave() async => value = null;
}

Future<PlayScreenState> open(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  MemorySave? storage,
  Scenario? scenario,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      PlayScreen(
        scenario: scenario ?? loadScenario(),
        campaign: Campaign(storage ?? MemorySave(), Progress()),
        level: 1,
        loadout: Loadout.trial,
      ),
    ),
  );
  return tester.state<PlayScreenState>(find.byType(PlayScreen));
}

Offset cell(WidgetTester tester, int col, int row) {
  final rect = tester.getRect(find.byKey(const Key('z-board')));
  return rect.topLeft +
      Offset(
        (col - .5) * rect.width / columns,
        (row - .5) * rect.height / wallRow,
      );
}

Future<void> tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
}

Future<void> place(WidgetTester tester, int col) async {
  await tester.tapAt(cell(tester, col, 14));
  await tester.pump();
  await tap(tester, 'Đặt · 50');
}

/// Mở màn chuẩn bị của một bài từ căn cứ, qua bản đồ chiến dịch.
Future<void> stage(WidgetTester tester, int level) async {
  await tester.ensureVisible(find.byKey(ValueKey('stage-$level')));
  await tester.tap(find.byKey(ValueKey('stage-$level')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Trinh sát'));
  await tester.pumpAndSettle();
}

/// Chọn một nhánh trên cây để hiện thẻ của nhánh.
Future<void> branch(WidgetTester tester, String id) async {
  final dot = find.byKey(ValueKey('node-$id'));
  await tester.ensureVisible(dot);
  await tester.pumpAndSettle();
  await tester.tap(dot);
  await tester.pumpAndSettle();
}

/// Mở phần đọc kỹ của màn chuẩn bị.
Future<void> details(WidgetTester tester) async {
  final more = find.byKey(const Key('scout-more'));
  await Scrollable.ensureVisible(tester.element(more), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
}

Future<void> node(WidgetTester tester, String id) async {
  await branch(tester, Apex.values.any((a) => a.name == id) ? 'apex' : id);
  final button = find.byKey(ValueKey('tree-$id'));
  await tester.scrollUntilVisible(
    button,
    180,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> tab(WidgetTester tester, String label) async {
  final button = find.descendant(
    of: find.byType(TabBar),
    matching: find.text(label),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> boardShot(
  WidgetTester tester,
  Game game, [
  String? name,
  BoardFx? fx,
]) async {
  await tester.pumpWidget(
    _app(
      Center(
        child: RepaintBoundary(
          key: const Key('garden'),
          child: CustomPaint(
            size: const Size(350, 700),
            painter: BoardPainter(
              game,
              null,
              TowerType.gun,
              const TextStyle(fontFamily: 'BeVietnamPro'),
              fx: fx,
            ),
          ),
        ),
      ),
    ),
  );
  if (name != null && Platform.isLinux) {
    await expectLater(
      find.byKey(const Key('garden')),
      matchesGoldenFile(_golden(name)),
    );
  }
}

Future<void> loadUiAssets() async {
  await _loadFonts();
  await ZArt.open(bundle: _ArtFiles(), all: true);
}

void main() {
  setUpAll(loadUiAssets);
  testWidgets('Giảm rung tắt lớp thời tiết, giữ luật', (tester) async {
    // Dùng bàn trống không nhãn chương để chỉ so lớp thời tiết.
    Game reduced(Weather w) => Game(
      Scenario([[]], 10, {}, weather: w),
      seed: 42,
      effects: true,
      progress: Progress()..reduced = true,
    );
    final board = find.byKey(const Key('garden'));
    await boardShot(tester, reduced(Weather.clear));
    final reference = await tester.runAsync(
      () => tester.renderObject<RenderRepaintBoundary>(board).toImage(),
    );
    addTearDown(reference!.dispose);
    for (final w in Weather.values.skip(1)) {
      final game = reduced(w);
      await boardShot(tester, game);
      await expectLater(board, matchesReferenceImage(reference));
      if (w == Weather.rain) {
        expect(game.preview(2, TowerType.swamp).width, 4);
        expect(game.preview(2, TowerType.coil).factor, 1.2);
      }
    }
  });
  for (final weather in Weather.values) {
    testWidgets('Bàn chơi · ${weather.label}', (tester) async {
      final game = Game(
        Scenario(
          [
            [
              for (var i = 1; i <= 7; i++)
                (tick: i * 8, column: i, type: RobotType.soldier),
            ],
          ],
          10,
          {},
          weather: weather,
        ),
        seed: 42,
        level: 126,
        effects: true,
      );
      game.build(2, TowerType.gun);
      game.build(6, TowerType.cannon);
      game.start();
      game.steps(7 * hz);
      await boardShot(tester, game, 'weather_${weather.name}');
    });
  }
  for (final (zone, level) in [
    (Zone.factory, 2),
    (Zone.cold, 17),
    (Zone.toxic, 27),
    (Zone.forge, 37),
    (Zone.hive, 52),
  ]) {
    testWidgets('Khu · ${zone.label} với tháp cấp 1, 4, 7, 10', (tester) async {
      final types = TowerType.values.skip(zone.index).take(4).toList();
      final p = Progress();
      for (final (i, t) in types.indexed) {
        p.towers[t] = const [1, 4, 7, 10][i];
      }
      final fusion = Fusion.values[zone.index];
      final game = Game(
        Scenario([[]], 10, {}),
        seed: 42,
        level: level,
        effects: true,
        progress: p,
        loadout: Loadout(towers: types, skills: const []),
      )..energy = 5000;
      expect(Zone.of(chapterOf(level)), zone);
      for (final (i, slot) in [1, 2, 3, 5].indexed) {
        expect(game.build(slot, types[i]), isTrue, reason: types[i].label);
      }
      game.towers.add(Tower(6, fusion.base, fusion: fusion));
      game.start();
      for (final (i, t) in RobotType.values.indexed) {
        game.robots.add(
          Robot(100 + i, t, i % 7 + 1)
            ..distance = (2 * units + (i ~/ 7) * 4 * units + i % 7 * units ~/ 2)
            ..flashUntil = -2,
        );
      }
      game.steps(4);
      await boardShot(tester, game, 'zone_${zone.name}');
    });
  }
  testWidgets('Ba tháp ghép mới trong trận', (tester) async {
    final game = Game(
      Scenario([[]], 10, {}),
      seed: 42,
      level: 27,
      effects: true,
      loadout: Loadout(towers: [TowerType.gun], skills: const []),
    );
    for (final (slot, f) in [
      (2, Fusion.stormEye),
      (3, Fusion.fireMine),
      (5, Fusion.venomPack),
    ]) {
      game.towers.add(Tower(slot, f.base, fusion: f));
    }
    game.start();
    for (var i = 0; i < 9; i++) {
      game.robots.add(
        Robot(100 + i, RobotType.values[i % 3], i % 7 + 1, health: 9000)
          ..distance = (4 + i % 3 * 3) * units
          ..frozen = 9000,
      );
    }
    game.steps(100);
    await boardShot(tester, game, 'fusion_new');
  });
  testWidgets('Động tác: đập tường, hồi máu, ngoi lên, hóa lớn, gọi bầy', (
    tester,
  ) async {
    final game = Game(
      Scenario([[]], 10, {}, boss: true),
      seed: 42,
      effects: true,
    )..start();
    final fx = BoardFx()..observe(game);
    for (final (i, t) in [
      RobotType.soldier,
      RobotType.heavy,
      RobotType.breaker,
      RobotType.runner,
      RobotType.shielder,
      RobotType.larva,
      RobotType.digger,
    ].indexed) {
      game.robots.add(Robot(114 + i * 24, t, i + 1)..distance = 13 * units - 1);
    }
    final healer = Robot(300, RobotType.engineer, 2)
      ..distance = 8 * units
      ..supportClock = 5;
    final grown = Robot(301, RobotType.soldier, 4)..distance = 8 * units;
    final mole = Robot(302, RobotType.digger, 6)
      ..distance = 8 * units
      ..surfaced = true;
    game.robots.addAll([healer, grown, mole]);
    fx.hatched[301] = game.tick - 6;
    fx.emerged[302] = game.tick - 7;
    fx.calledAt = game.tick - 8;
    await boardShot(tester, game, 'actions', fx);
  });
  for (final m in MapLayout.values.skip(1)) {
    testWidgets('Bản đồ · ${m.label}', (tester) async {
      final game = Game(
        Scenario(
          [
            [
              for (var i = 1; i <= 7; i++)
                (tick: i * 8, column: i, type: RobotType.soldier),
              (tick: 30, column: 4, type: RobotType.flying),
            ],
          ],
          10,
          {},
          layout: m,
          hpPercent: 500,
        ),
        seed: 42,
        level: 66,
        effects: true,
      );
      game.build(2, TowerType.gun);
      if (m == MapLayout.moat) {
        expect(game.build(slotAt(6, 8), TowerType.ice), isTrue);
      } else {
        game.build(6, TowerType.cannon);
      }
      game.start();
      game.steps(12 * hz + 15);
      if (m == MapLayout.twoGates) {
        for (int i = 0; i < 3; i++) {
          final r = Robot(900 + i, RobotType.breaker, 1)
            ..distance = 13 * units - 10;
          game.robots.add(r);
        }
        game.steps(2);
        expect(game.gateWalls, [200, 500]);
      }
      expect(game.robots.any((r) => r.shiftTick >= 0), m != MapLayout.moat);
      await boardShot(tester, game, 'map_${m.name}');
    });
  }
  testWidgets('Trinh sát có bản đồ mới và hình thu nhỏ', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final templates = loadTemplates(), economy = loadChapter().last;
    final chapter = [for (int c = 6; c <= 30; c++) c].firstWhere(
      (c) =>
          templates[(c - 2) % 10].generate((c - 1) * 5 + 1, economy).layout ==
          MapLayout.twoGates,
    );
    final p = Progress()..chapter = chapter;
    for (int i = 1; i <= (chapter - 1) * 5; i++) {
      p.stars[i] = 3;
    }
    for (final t in TowerType.values) {
      p.towers[t] = 5;
    }
    p.prepare(templates, economy);
    final s = p.generated[(chapter - 1) * 5 + 1]!;
    expect(s.layout, MapLayout.twoGates);
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: MemorySave()..value = p.encode(),
          levels: loadChapter(),
          chapters: templates,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    expect(find.text(MapLayout.twoGates.label), findsWidgets);
    await stage(tester, (chapter - 1) * 5 + 1);
    await tester.pumpAndSettle();
    expect(
      find.text('${MapLayout.twoGates.label} · Bản đồ mới'),
      findsOneWidget,
    );
    expect(find.byType(MapThumb), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('scout_map')),
      );
    }
    await details(tester);
    expect(find.text(MapLayout.twoGates.intro), findsOneWidget);
  });
  for (final type in RobotType.values.where((r) => r.gardenPest)) {
    testWidgets('Trinh sát bản đồ nhiều đường và lối thoát khi kẹt', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final templates = loadTemplates(paths: true),
          economy = loadChapter().last;
      final p = Progress()..chapter = 14;
      for (int i = 1; i <= 65; i++) {
        p.stars[i] = 3;
      }
      for (final t in TowerType.values) {
        p.towers[t] = 5;
      }
      p.prepare(templates, economy);
      for (var i = 0; i < 6; i++) {
        p.finish(level: 66, earnedStars: 0, killsReward: 0, waves: 1);
      }
      final s = p.battle(66)!;
      final save = MemorySave()..value = p.encode();
      await tester.pumpWidget(
        _app(
          ZDefHome(storage: save, levels: loadChapter(), chapters: templates),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Chiến dịch');
      expect(
        find.text('Mỗi bài 1–4 một bản đồ nhiều đường riêng · +10% linh kiện'),
        findsOneWidget,
      );
      await stage(tester, 66);
      if (Platform.isLinux) {
        await expectLater(
          find.byType(ZDefHome),
          matchesGoldenFile(_golden('scout_lanes')),
        );
      }
      expect(find.text('Đã thua 6 lượt'), findsOneWidget);
      await details(tester);
      expect(find.text(s.lanes!.intro), findsOneWidget);
      // Kéo nút vào giữa màn để không nằm dưới thanh vào trận.
      final redraw = find.widgetWithText(OutlinedButton, 'Đổi bản đồ');
      await Scrollable.ensureVisible(tester.element(redraw), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(redraw);
      await tester.pumpAndSettle();
      final swapped = Progress.decode(save.value).battle(66)!;
      expect(swapped.lanes!.kind, isNot(s.lanes!.kind));
      await details(tester);
      expect(find.text(swapped.lanes!.intro), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Đổi bản đồ'), findsNothing);
      expect(find.textContaining('Thua thêm 4 lượt'), findsOneWidget);
    });

    testWidgets('Bản đồ nhiều đường trong trận', (tester) async {
      for (final (kind, level) in const [
        (LaneKind.snake, 56),
        (LaneKind.three, 61),
        (LaneKind.merge, 66),
        (LaneKind.cross, 71),
      ]) {
        final map = laneOf(kind, level);
        final game = Game(
          Scenario(
            [
              [
                for (var i = 0; i < 28; i++)
                  (
                    tick: i * 14,
                    column: i % 7 + 1,
                    type: const [
                      RobotType.soldier,
                      RobotType.runner,
                      RobotType.heavy,
                      RobotType.flying,
                    ][i % 4],
                  ),
              ],
            ],
            0,
            {},
            lanes: map,
            hpPercent: 900,
          ),
          seed: 42,
          level: level,
          effects: true,
        );
        game.energy = 2000;
        for (final (i, slot) in game.positions.indexed) {
          expect(
            game.build(
              slot,
              const [TowerType.gun, TowerType.cannon, TowerType.ice][i % 3],
            ),
            isTrue,
          );
        }
        game.start();
        game.steps(13 * hz);
        await boardShot(tester, game, 'lanes_${kind.name}');
      }
    });

    testWidgets('Quái · ${type.label}', (tester) async {
      final game = Game(
        Scenario(
          [
            [(tick: 0, column: 4, type: type)],
          ],
          10,
          {},
          hpPercent: 500,
        ),
        seed: 12,
        level: 126,
        effects: true,
      );
      game.start();
      game.steps(
        (type == RobotType.worm
                    ? 18
                    : type == RobotType.moth
                    ? 12
                    : 5) *
                hz +
            7,
      );
      await boardShot(tester, game, 'pest_${type.name}');
    });
  }
  testWidgets('9b · Cảnh báo không chặn vào trận', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..chapter = 4;
    for (int i = 1; i <= 15; i++) {
      p.stars[i] = 3;
    }
    for (final t in TowerType.values) {
      p.towers[t] = 5;
    }
    p.prepare(loadTemplates(maps: false), loadChapter().last);
    p.generated[16] = p.generated[16]!.withChallenge(
      const Challenge(ChallengeId.threeTowers),
    );
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: MemorySave()..value = p.encode(),
          levels: loadChapter(),
          chapters: loadTemplates(maps: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    const title = 'Thử thách · Chỉ mang 3 tháp';
    expect(find.text(title), findsWidgets);
    expect(find.textContaining('Từ Chương 4'), findsOneWidget);
    await stage(tester, 16);
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('tối đa 2 sao'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('challenge_loadout')),
      );
    }
    await tap(tester, 'Vào trận');
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Thử thách ✗ Chỉ mang 3 tháp'),
      findsOneWidget,
    );
  });

  testWidgets('9b · Dòng thử thách đổi ngay và lý do từng sao', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..chapter = 4;
    for (int i = 1; i <= 15; i++) {
      p.stars[i] = 3;
    }
    final s = singleSoldierWaves().withChallenge(
      const Challenge(ChallengeId.noSkills),
    );
    await tester.pumpWidget(
      _app(
        PlayScreen(
          scenario: s,
          campaign: Campaign(MemorySave(), p),
          level: 16,
          loadout: Loadout.trial,
        ),
      ),
    );
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    Future<void> shot(String name) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(PlayScreen),
          matchesGoldenFile(_golden(name)),
        );
      }
    }

    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    state.advance(1000000);
    await tester.pump();
    expect(
      find.bySemanticsLabel('Thử thách ✓ Không dùng kỹ năng'),
      findsOneWidget,
    );
    await shot('challenge_pass');
    await tap(tester, 'Không kích');
    await tester.tapAt(cell(tester, 4, 10));
    await tester.pump();
    expect(
      find.bySemanticsLabel('Thử thách ✗ Không dùng kỹ năng'),
      findsOneWidget,
    );
    await shot('challenge_fail');
    for (int i = 0; i < 4; i++) {
      while (state.game.fighting && state.game.waveTick < 100 * hz) {
        state.advance(100000);
      }
      await tester.pump();
      if (state.game.phase == Phase.choice) {
        await tap(
          tester,
          state.game.choices.firstWhere((t) => t != Tactic.scout).label,
        );
      }
      if (i < 3) await tap(tester, 'Đợt tiếp');
    }
    await tester.pumpAndSettle();
    await tap(tester, 'Cất thưởng');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Sao 3 · Trượt · Đã dùng Không kích lúc 0:01'),
      findsOneWidget,
    );
    expect(p.stars[16], 2);
    await shot('challenge_result');
  });

  testWidgets('Lắp lõi vào tháp và hào quang trong trận', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..reduced = true
      ..parts = 2600;
    for (var i = 1; i <= 60; i++) {
      p.stars[i] = 2;
    }
    p.chapter = p.unlockedChapter;
    for (final t in TowerType.values) {
      if (p.owns(t)) p.towers[t] = 10;
    }
    p.siege.best = 60;
    p
      ..fitCore(TowerType.gun, BossKind.eye)
      ..fitCore(TowerType.cannon, BossKind.hound)
      ..fitCore(TowerType.ice, BossKind.queen)
      ..fitCore(TowerType.beam, BossKind.giant);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: EvolutionTree(
            progress: p,
            items: catalog,
            onChanged: () {},
            start: 'gun',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await branch(tester, 'core');
    await tester.drag(find.byType(ListView).first, const Offset(0, -330));
    await tester.pumpAndSettle();
    if (Platform.isLinux) {
      await expectLater(
        find.byType(EvolutionTree),
        matchesGoldenFile(_golden('core_card')),
      );
    }
    final g = Game(
      loadChapter().last,
      seed: 3,
      level: 5,
      effects: true,
      progress: p,
      loadout: Loadout(
        towers: [
          TowerType.gun,
          TowerType.cannon,
          TowerType.ice,
          TowerType.beam,
        ],
        skills: [],
      ),
    )..energy = 9000;
    for (final (i, slot) in g.positions.indexed) {
      g.build(slot, g.loadout.towers.elementAt(i % 4));
    }
    g.start();
    while (g.coreFlashes.map((f) => f.kind).toSet().length < 2 ||
        g.robots.length < 4) {
      if (g.phase == Phase.choice) g.choose(g.choices.first);
      g.step();
      if (g.tick > 200 * hz) fail('Lõi không phát tác');
    }
    await boardShot(tester, g, 'core_battle');
  });

  testWidgets('Đánh tiếp sau khi thắng, gọi máy và cất thưởng', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..reduced = true;
    for (var i = 1; i <= 21; i++) {
      p.stars[i] = 3;
    }
    p.modules.addAll({'chain': 3, 'cluster': 3, 'twin': 3});
    p.chapter = 5;
    for (final t in TowerType.values) {
      if (p.owns(t)) p.towers[t] = 10;
    }
    p.prepare(loadTemplates(paths: true), loadChapter().last);
    await tester.pumpWidget(
      _app(
        PlayScreen(
          scenario: p.battle(22)!,
          campaign: Campaign(MemorySave(), p),
          level: 22,
          seed: 3,
          loadout: Loadout(
            towers: [TowerType.gun, TowerType.cannon, TowerType.antiAir],
            skills: [Skill.strike, Skill.repair],
          ),
        ),
      ),
    );
    await tester.pump();
    Future<void> shot(String name) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(PlayScreen),
          matchesGoldenFile(_golden(name)),
        );
      }
    }

    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    final g = state.game..energy = 9000;
    for (final (i, slot) in g.positions.indexed) {
      g.build(slot, g.loadout.towers.elementAt(i % 3));
    }
    g.start();
    Future<void> fight([bool Function()? until]) async {
      while (!g.over && !(until?.call() ?? false)) {
        if (g.phase == Phase.choice) {
          g.choose(g.choices.firstWhere((t) => t != Tactic.scout));
        }
        for (final t in [...g.towers]) {
          if (t.battleLevel < 3 && t.offline == 0) g.upgrade(t.slot);
        }
        state.advance(100000);
      }
      await tester.pump();
    }

    // Cùng bài 22. Ghép đôi, xây lại và lên Siêu tháp để trụ qua
    // hai đợt mới và đợt cuối đã tăng máu.
    expect(g.scenario.addedWaves, 2);
    await fight(() => g.towers.every((t) => t.readyToFuse));
    for (final type in g.loadout.towers) {
      final pair = g.towers.where((t) => t.type == type).toList();
      final add = pair.last.slot;
      expect(g.fuse(pair.first.slot, add), isTrue);
      expect(g.build(add, type), isTrue);
    }
    await fight(() => g.surgeOpen);
    expect(g.surge(g.surgePick!.slot), isTrue);
    await fight();
    expect(
      g.phase,
      Phase.won,
      reason: '${g.wave} ${g.wall} ${g.towers.length}',
    );
    expect(find.text('Đã giữ được tường'), findsOneWidget);
    await shot('extra_offer');
    await tap(tester, 'Đánh tiếp');
    await fight(() => g.fighting && g.robots.length > 12);
    await tap(tester, 'Gọi máy');
    await fight(() => g.mech!.left < 14 * hz);
    await shot('extra_mech');
    await fight();
    await tap(tester, 'Cất thưởng');
    await tester.pumpAndSettle();
    await shot('extra_result');
  });

  testWidgets('Ngọc, thông thạo, mở ghép, chỉ mang tháp thường và trinh sát', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..chapter = 22
      ..parts = 2100;
    for (int i = 1; i <= 105; i++) {
      p.stars[i] = 2;
    }
    for (final t in TowerType.values) {
      p.towers[t] = 10;
      p.ammo[t] = 5;
      if (p.owns(t)) p.apex[t] = Apex.of(t).first;
    }
    p.mastery[TowerType.gun] = Mastery()..earn(5400000, false);
    p.gems.addAll([
      for (final kind in GemKind.values.take(5)) Gem(kind, BigInt.two),
    ]);
    p.resistance['gun'] = 2;
    p.prepare(loadTemplates(maps: false), loadChapter().last);
    final storage = MemorySave()..value = p.encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: storage,
          levels: loadChapter(),
          chapters: loadTemplates(maps: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shot(String name) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(ZDefHome),
          matchesGoldenFile(_golden(name)),
        );
      }
    }

    await tap(tester, 'Cây tiến hóa');
    await tester.pumpAndSettle();
    await branch(tester, 'gems');
    await tap(tester, 'Gắn ngọc · 5 trong kho');
    await tester.pumpAndSettle();
    await tap(tester, p.gems.first.label);
    await tester.pumpAndSettle();
    await shot('gems');
    expect(Progress.decode(storage.value).mounted[TowerType.gun], hasLength(1));
    await branch(tester, 'mastery');
    await shot('mastery');
    final choice = find
        .descendant(
          of: find.byKey(const ValueKey('mastery-gun')),
          matching: find.byType(OutlinedButton),
        )
        .first;
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(Progress.decode(storage.value).mastery[TowerType.gun]!.pending, 1);
    await tab(tester, 'Ghép nguyên tố');
    await shot('fusion');
    await tester.ensureVisible(find.textContaining('Mở bằng').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mở bằng').first);
    await tester.pumpAndSettle();
    expect(Progress.decode(storage.value).recipes, {Fusion.lava});
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    await tester.pumpAndSettle();
    await stage(tester, 106);
    await tester.pumpAndSettle();
    expect(find.text('Quái đang kháng Súng liên thanh −20%'), findsOneWidget);
    expect(find.text(p.generated[106]!.weather.label), findsWidgets);
    await shot('scout_elements');
    final tile = find.byKey(const ValueKey('pick-gun'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-lava')), findsNothing);
    await tap(tester, 'Vào trận');
    await tester.pumpAndSettle();
    final game = tester.state<PlayScreenState>(find.byType(PlayScreen)).game;
    expect(game.loadout.fusion, isNull);
    expect(game.progress.recipes, contains(Fusion.lava));
    expect(find.byKey(const ValueKey('card-lava')), findsNothing);
  });

  for (final type in TowerType.values) {
    testWidgets('Đường bắn · ${type.label}', (tester) async {
      final game = Game(
        singleSoldierWaves(),
        seed: 1,
        effects: true,
        loadout: Loadout(towers: [type], skills: []),
      );
      expect(game.build(2, type), isTrue);
      game.start();
      game.robots.add(
        Robot(100, RobotType.heavy, 2)
          ..distance =
              (type == TowerType.mortar
                  ? 3
                  : type == TowerType.swamp
                  ? 11
                  : 9) *
              units,
      );
      // Bình và chó máy không bắn: chờ tới lúc nổ và lúc cắn.
      game.steps(switch (type) {
        TowerType.jar => 24,
        TowerType.kennel => 60,
        _ => 6,
      });
      expect([...game.shots, ...game.jars, ...game.dogs], isNotEmpty);
      await tester.pumpWidget(
        _app(
          Center(
            child: RepaintBoundary(
              key: const Key('art'),
              child: CustomPaint(
                painter: BoardPainter(
                  game,
                  null,
                  type,
                  const TextStyle(fontFamily: 'BeVietnamPro'),
                ),
                size: const Size(350, 700),
              ),
            ),
          ),
        ),
      );
      if (Platform.isLinux) {
        await expectLater(
          find.byKey(const Key('art')),
          matchesGoldenFile(_golden('attack_${type.name}')),
        );
      }
    });
  }
  testWidgets('Giảm rung vẫn giữ đường bắn đúng 15 nhịp', (tester) async {
    await tester.pumpWidget(
      _app(
        PlayScreen(
          scenario: singleSoldierWaves(),
          campaign: Campaign(MemorySave(), Progress()..reduced = true),
          level: 1,
          loadout: Loadout.trial,
        ),
      ),
    );
    final g = tester.state<PlayScreenState>(find.byType(PlayScreen)).game;
    g.build(2, TowerType.cannon);
    g.start();
    g.robots.add(Robot(100, RobotType.heavy, 2)..distance = 6 * units);
    g.steps(15);
    expect(g.shots, hasLength(1));
    expect(g.numbers, isEmpty);
    g.step();
    expect(g.shots, isEmpty);
  });
  test('Gộp sát thương tia trong 5 nhịp', () {
    final g = Game(
      singleSoldierWaves(),
      seed: 1,
      effects: true,
      loadout: Loadout(towers: [TowerType.beam], skills: []),
    );
    g.build(2, TowerType.beam);
    g.start();
    g.steps(9);
    expect(g.numbers, hasLength(2));
    expect(g.numbers.last.tick - g.numbers.first.tick, 5);
  });
  testWidgets('Cây mới, giữa game, thẻ nút, chọn hướng và giảm hiệu ứng', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = MemorySave();
    Future<void> openTree(Progress p) async {
      storage.value = p.encode();
      await tester.pumpWidget(
        _app(
          ZDefHome(
            key: UniqueKey(),
            storage: storage,
            levels: loadChapter(),
            chapters: loadTemplates(maps: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Cây tiến hóa');
      await tester.pump();
    }

    Future<void> shot(String name) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(ZDefHome),
          matchesGoldenFile(_golden(name)),
        );
      }
    }

    await openTree(Progress());
    await shot('tree_start');
    expect(find.byType(Switch), findsNothing);
    await tab(tester, 'Súng băng');
    await shot('tree_locked');
    expect(find.textContaining('Thắng bài 1'), findsWidgets);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hiệu ứng trận đấu'));
    await tester.pumpAndSettle();
    await tap(tester, 'Hiện số sát thương');
    await tap(tester, 'Giảm rung và nhấp nháy');
    expect(Progress.decode(storage.value).showDamage, isFalse);
    Navigator.of(tester.element(find.byType(Switch).first)).pop();
    await tester.pumpAndSettle();
    expect(Progress.decode(storage.value).reduced, isTrue);
    final mid = Progress()
      ..parts = 860
      ..reduced = true
      ..towers[TowerType.gun] = 6
      ..ammo[TowerType.gun] = 3
      ..modules['pierce'] = 2;
    await openTree(mid);
    await shot('tree_mid');
    await node(tester, 'module-chain');
    await shot('tree_card');
    expect(Progress.decode(storage.value).modules['chain'], 1);
    mid.towers[TowerType.gun] = 10;
    mid.ammo[TowerType.gun] = 5;
    await openTree(mid);
    await node(tester, 'rapid');
    await shot('tree_apex');
    expect(Progress.decode(storage.value).apex[TowerType.gun], Apex.rapid);
    expect(find.text('Đổi hướng · 300'), findsOneWidget);
    expect(find.text('Thiếu 40 linh kiện'), findsOneWidget);
    for (final t in TowerType.values.skip(1)) {
      if (t == TowerType.spore) {
        final late = Progress.decode(mid.encode());
        for (int n = 1; n <= 115; n++) {
          late.stars[n] = 3;
        }
        late.chapter = 24;
        late.towers[TowerType.mortar] = 4;
        late.towers[TowerType.ice] = 6;
        await openTree(late);
      }
      await tab(tester, t.label);
      if (t.index >= 7) {
        expect(find.text('${t.label} · ${t.element.label}'), findsOneWidget);
      }
      await shot('tree_${t.name}');
    }
    await openTree(mid);
    for (final (id, name) in [
      ('garden', 'Căn cứ'),
      ('skills', 'Kỹ năng'),
      ('research', 'Nghiên cứu quái'),
    ]) {
      await tab(tester, name);
      await shot('tree_$id');
    }
  });
  testWidgets('Cây tìm thân mua được gần gốc và mở đúng nhánh từ công trình', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..parts = 600
      ..towers[TowerType.gun] = 10
      ..reduced = true;
    for (final (building, id) in [
      ('Cây tiến hóa', 'ammo-gun'),
      ('Đài chỉ huy', 'active-strike'),
      ('Trạm năng lượng', 'passive-generator'),
      ('Xưởng máy', 'passive-wall'),
    ]) {
      await tester.pumpWidget(
        _app(
          ZDefHome(
            key: UniqueKey(),
            storage: MemorySave()..value = p.encode(),
            levels: loadChapter(),
            chapters: loadTemplates(maps: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(building));
      await tap(tester, building);
      await tester.pumpAndSettle();
      final button = find.byKey(ValueKey('tree-$id'));
      expect(button.hitTestable(), findsOneWidget, reason: building);
      final tabs = tester.widget<TabBar>(find.byType(TabBar)).controller!;
      final before = tabs.index;
      await tester.drag(find.byType(TabBarView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(tabs.index, before + 1);
    }
  });

  testWidgets('Chọn bài, trinh sát và mang theo bỏ tháp cấm', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..chapter = 11;
    for (int i = 1; i <= 52; i++) {
      p.stars[i] = 3;
    }
    for (final t in TowerType.values) {
      p.towers[t] = 10;
      p.ammo[t] = 5;
    }
    p.apex[TowerType.antiAir] = Apex.homing;
    p.prepare(loadTemplates(maps: false), loadChapter().last);
    final s = p.generated[53]!;
    final banned = s.limit!.banned!;
    final storage = MemorySave()..value = p.encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: storage,
          levels: loadChapter(),
          chapters: loadTemplates(maps: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    expect(find.text(s.limit!.label), findsOneWidget);
    await stage(tester, 53);
    await tester.pumpAndSettle();
    expect(find.byTooltip(RegExp('Luồng dò')), findsOneWidget);
    for (final t in p.opened) {
      final card = find.byKey(ValueKey('pick-${t.name}'));
      expect(
        find.descendant(of: card, matching: find.text(t.element.label)),
        findsOneWidget,
      );
    }
    final tile = tester.widget<TowerTile>(
      find.byKey(ValueKey('pick-${banned.name}')),
    );
    expect(tile.selected, isFalse);
    expect(tile.banned, isTrue);
    expect(tile.onTap, isNull);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('limited_scout')),
      );
    }
    await tap(tester, 'Vào trận');
    await tester.pumpAndSettle();
    final game = tester.state<PlayScreenState>(find.byType(PlayScreen)).game;
    expect(game.loadout.towers, isNot(contains(banned)));
    expect(s.limit!.allows(game.loadout.towers), isTrue);
  });

  testWidgets(
    'Giai đoạn 6 · ×2, tháp mới, quái chuyên dụng, phối hợp và nút nâng',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Progress()
        ..towers.addAll({
          TowerType.coil: 7,
          TowerType.mortar: 10,
          TowerType.cannon: 4,
        })
        ..modules.addAll({'surge': 2, 'smoke': 1});
      for (int n = 1; n <= 25; n++) {
        p.stars[n] = 3;
      }
      final screen = PlayScreen(
        scenario: const Scenario(
          [
            [(tick: 60 * hz, column: 1, type: RobotType.heavy)],
          ],
          10,
          {},
        ),
        campaign: Campaign(MemorySave(), p),
        level: 26,
        loadout: Loadout(
          towers: [
            TowerType.coil,
            TowerType.mortar,
            TowerType.ice,
            TowerType.cannon,
            TowerType.gun,
          ],
          skills: [Skill.strike, Skill.repair],
          modules: {TowerType.coil: 'surge', TowerType.mortar: 'smoke'},
        ),
      );
      await tester.pumpWidget(_app(screen));
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      final g = play.game..energy = 800;
      g.build(1, TowerType.mortar);
      g.build(2, TowerType.ice);
      g.build(3, TowerType.cannon);
      g.build(6, TowerType.coil);
      await tap(tester, 'Bắt đầu');
      play.speed = 2;
      for (final (i, type) in [
        RobotType.engineer,
        RobotType.shielder,
        RobotType.digger,
        RobotType.heavy,
        RobotType.flying,
      ].indexed) {
        g.robots.add(
          Robot(i + 10, type, [1, 4, 6, 2, 7][i], hpPercent: 400)
            ..distance = [3, 5, 7, 10, 9][i] * units,
        );
      }
      play.advance(50000);
      await tester.tapAt(cell(tester, 6, 14));
      await tester.pump();
      expect(g.bonus[Combo.blast], 19500);
      expect(find.byTooltip('Bùng sức 50 năng lượng'), findsOneWidget);
      await expectLater(
        find.byType(PlayScreen),
        matchesGoldenFile(_golden('phase6')),
      );
      await tap(tester, 'Nâng 2');
      expect(g.at(6)!.battleLevel, 2);
      expect(g.at(6)!.offline, hz);
      expect(find.byTooltip('Bán +85 năng lượng'), findsOneWidget);
    },
    skip: !Platform.isLinux,
  );

  testWidgets('Trùm · thanh máu thân và hai túi trứng', (tester) async {
    final play = await open(
      tester,
      scenario: const Scenario(
        [
          [(tick: 60 * hz, column: 1, type: RobotType.soldier)],
        ],
        10,
        {},
        boss: true,
      ),
    );
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    play
      ..advance(100000)
      ..advance(750000);
    await tester.pump();
    expect(play.game.tick, 0, reason: 'trận chờ trùm ra mắt xong');
    if (Platform.isLinux) {
      await expectLater(
        find.byType(PlayScreen),
        matchesGoldenFile(_golden('boss_intro')),
      );
    }
    await tester.tap(find.byKey(const Key('boss-intro')));
    play.advance(14000000);
    await tester.pump();
    expect(find.byKey(const Key('boss-intro')), findsNothing);
    expect(play.game.mother!.pods, hasLength(2));
    expect(find.textContaining('Nữ chúa'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(PlayScreen),
        matchesGoldenFile(_golden('mother')),
      );
    }
  });

  testWidgets('Công nghệ đã nghiên cứu có thể mua trong Cây tiến hóa', (
    tester,
  ) async {
    final p = Progress()
      ..reduced = true
      ..parts = 150
      ..samples[Mutation.armor] = 100;
    final storage = MemorySave()..value = p.encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: storage,
          levels: loadChapter(),
          chapters: loadTemplates(maps: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Cây tiến hóa');
    await tab(tester, 'Nghiên cứu quái');
    await node(tester, 'tech-armor');
    await tester.pumpAndSettle();
    expect(Progress.decode(storage.value).rank(Mutation.armor), 1);
    expect(Progress.decode(storage.value).parts, 0);
  });
  testWidgets('Thắng bài 5 mở chương mới, lưu sau trận và khi mua nâng cấp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final levels = loadChapter();
    levels[4] = Scenario(
      [
        [(tick: 0, column: 2, type: RobotType.soldier)],
      ],
      10,
      levels.last.rewards,
      parts: levels.last.parts,
      name: 'Bài thử',
    );
    final p = Progress()
      ..reduced = true
      ..stars.addAll({1: 2, 2: 2, 3: 2, 4: 2});
    final storage = MemorySave()..value = p.encode();
    final drive = FakeBackup();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: levels,
          backup: drive,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    await stage(tester, 5);
    await tap(tester, 'Vào trận');
    await tester.pumpAndSettle();
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
    play.advance(30000000);
    await tester.pumpAndSettle();
    expect(drive.changes, 1);
    final saved = Progress.decode(storage.value);
    expect(saved.chapter, 2);
    expect(saved.generated, hasLength(5));
    expect(saved.evolution.history.single.level, 5);
    await tap(tester, 'Tiếp tục');
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã mở Xung điện · Chương 2'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(PlayScreen),
        matchesGoldenFile(_golden('chapter_unlocked')),
      );
    }
    await tester.ensureVisible(find.text('Căn cứ'));
    await tap(tester, 'Căn cứ');
    await tester.pumpAndSettle();
    await tap(tester, 'Cây tiến hóa');
    await node(tester, 'tower-gun');
    await tester.pumpAndSettle();
    expect(drive.changes, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(drive.exits, 1);
  });
  testWidgets('Mở chương, trinh sát có luật và lấy lại từ Drive', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Đồng hồ trên Căn cứ và mốc mở kho phải cùng một thời điểm khi chụp.
    final now = DateTime(2026, 12, 24, 9);
    final p = Progress();
    for (int n = 1; n <= 5; n++) {
      p.finish(
        level: n,
        day: now,
        earnedStars: 2,
        killsReward: 0,
        waves: 4,
        stats: MatchStats()..damage[TowerType.gun] = 10,
      );
    }
    final storage = MemorySave()..value = p.encode();
    final drive = FakeBackup();
    final app = _app(
      ZDefHome(
        chapters: loadTemplates(maps: false),
        storage: storage,
        levels: loadChapter(),
        backup: drive,
        clock: () => now,
      ),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Chương 2'), findsOneWidget);
    expect(Progress.decode(storage.value).generated, hasLength(5));
    Future<void> golden(String label) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(ZDefHome),
          matchesGoldenFile(_golden(label)),
        );
      }
    }

    await golden('drive_restore');
    await tap(tester, 'Chiến dịch');
    await tester.pumpAndSettle();
    await golden('chapter_open');
    await stage(tester, 6);
    await tester.pumpAndSettle();
    await details(tester);
    expect(find.textContaining('Quái nhanh hơn 10%'), findsOneWidget);
    await golden('chapter_scout');
    for (int i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
    }
    await tap(tester, 'Lấy tiến trình từ Drive');
    await tester.pumpAndSettle();
    expect(find.textContaining('123 linh kiện'), findsOneWidget);
    expect(find.text('Trên máy'), findsOneWidget);
    expect(find.text('Trên Drive'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(_golden('drive_compare')),
      );
    }
    await tap(tester, 'Hủy');
    await tester.pumpAndSettle();
    expect(drive.restores, 0);
    expect(Progress.decode(storage.value).chapter, 2);
    await tap(tester, 'Lấy tiến trình từ Drive');
    await tester.pumpAndSettle();
    await tap(tester, 'Lấy lại');
    await tester.pumpAndSettle();
    expect(drive.restores, 1);
    expect(Progress.decode(storage.value).parts, 123);
    await tester.pumpWidget(const SizedBox());
    storage.value = null;
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Lấy tiến trình từ Drive?'), findsOneWidget);
    expect(storage.value, isNull);
  });

  testWidgets('Căn cứ nhỏ và bộ lọc cây giữ nguyên tiến trình', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = MemorySave()..value = Progress().encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = storage.value;
    expect(find.byKey(const Key('compact-hub')), findsOneWidget);
    for (final label in [
      'Cây tiến hóa',
      'Trạm năng lượng',
      'Đài chỉ huy',
      'Xưởng máy',
      'Sổ quan sát',
      'Chiến dịch',
    ]) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
    }
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('base_320')),
      );
    }
    await tap(tester, 'Cây tiến hóa');
    await tester.pumpAndSettle();
    int count() => tester.widget<TabBar>(find.byType(TabBar)).tabs.length;
    final all = count();
    await tap(tester, 'Đã mở');
    await tester.pumpAndSettle();
    expect(count(), lessThan(all));
    expect(find.byKey(const Key('node-tower-gun')), findsOneWidget);
    await tap(tester, 'Có thể nâng');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có nhánh nào có thể nâng.'), findsOneWidget);
    await tap(tester, 'Tất cả');
    await tester.pumpAndSettle();
    expect(count(), all);
    expect(storage.value, before);
  });

  testWidgets('Căn cứ, nâng cấp, mở lại, trinh sát và mang theo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final initial = Progress()
      ..reduced = true
      ..parts = 250;
    initial.modules['pierce'] = 1;
    final storage = MemorySave()..value = initial.encode();
    final game = _app(
      ZDefHome(
        chapters: loadTemplates(maps: false),
        storage: storage,
        levels: loadChapter(),
      ),
    );
    await tester.pumpWidget(game);
    await tester.pumpAndSettle();
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('base')),
      );
    }
    await tap(tester, 'Sổ quan sát');
    expect(find.textContaining('Chưa phát hiện đột biến'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chiến dịch'), findsOneWidget);
    await tap(tester, 'Cây tiến hóa');
    await node(tester, 'tower-gun');
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(game);
    await tester.pumpAndSettle();
    expect(find.text('220'), findsOneWidget);
    await tap(tester, 'Chiến dịch');
    await stage(tester, 2);
    expect(find.text('Thắng bài 1 để mở'), findsOneWidget);
    expect(find.text('Chuẩn bị · Bài 2'), findsNothing);
    await stage(tester, 1);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Súng liên thanh · Cấp 2 · Đòn 1'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('50 năng lượng')), findsWidgets);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('loadout')),
      );
    }
    final cannon = find.byKey(const ValueKey('pick-cannon'));
    await tester.ensureVisible(cannon);
    await tester.tap(cannon);
    await tester.pumpAndSettle();
    await tap(tester, 'Vào trận');
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.textContaining('Súng băng'), findsNothing);
    expect(find.textContaining('Đại bác'), findsNothing);
    expect(
      tester
          .state<PlayScreenState>(find.byType(PlayScreen))
          .game
          .loadout
          .modules[TowerType.gun],
      'pierce',
    );
  });
  testWidgets(
    'Từ căn cứ thắng bài 1 thật, mở Súng băng, mua module và vào lại',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = MemorySave()
        ..value =
            (Progress()
                  ..reduced = true
                  ..parts = 161)
                .encode();
      final app = _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: loadChapter(),
        ),
      );
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tap(tester, 'Chiến dịch');
      await stage(tester, 1);
      await tap(tester, 'Vào trận');
      await tester.pumpAndSettle();
      await place(tester, 2);
      await tester.tapAt(cell(tester, 6, 14));
      await tester.pump();
      await card(tester, 'cannon');
      await tap(tester, 'Đặt · 100');
      await tap(tester, 'Bắt đầu');
      final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
      for (var i = 0; i < 3; i++) {
        while (state.game.fighting && state.game.waveTick < 100 * hz) {
          state.advance(100000);
        }
        await tester.pump();
        if (i == 1) {
          expect(state.game.phase, Phase.choice);
          if (Platform.isLinux) {
            await expectLater(
              find.byType(PlayScreen),
              matchesGoldenFile(_golden('orders')),
            );
          }
          expect(find.text('Z · Mệnh lệnh chiến thuật'), findsOneWidget);
          final t = [
            Tactic.discharge,
            Tactic.scout,
            Tactic.refresh,
            Tactic.power,
            Tactic.energy,
          ].firstWhere(state.game.choices.contains);
          await tap(tester, t.label);
          if (t == Tactic.scout) await tap(tester, 'Tiếp tục');
        }
        if (i < 2) await tap(tester, 'Đợt tiếp');
      }
      await tester.pumpAndSettle();
      expect(find.text('Quái vừa tiến hóa'), findsOneWidget);
      final change = Progress.decode(storage.value).evolution.history.single;
      expect(find.text(change.mutation.label), findsOneWidget);
      expect(find.text(change.reason), findsOneWidget);
      if (Platform.isLinux) {
        await expectLater(
          find.byType(PlayScreen),
          matchesGoldenFile(_golden('discovery')),
        );
      }
      await tap(tester, 'Xem quái');
      expect(find.textContaining('máu gốc'), findsWidgets);
      await tap(tester, 'Tiếp tục');
      await tester.pumpAndSettle();
      expect(find.text('Đã mở Bài 2'), findsOneWidget);
      expect(find.text('+252 linh kiện'), findsOneWidget);
      expect(find.text('3 sao mới +90'), findsOneWidget);
      expect(find.textContaining('Thắng lần đầu ×2'), findsNothing);
      if (Platform.isLinux) {
        await expectLater(
          find.byType(PlayScreen),
          matchesGoldenFile(_golden('result')),
        );
      }
      await tap(tester, 'Căn cứ');
      await tester.pumpAndSettle();
      await tap(tester, 'Cây tiến hóa');
      for (int i = 0; i < 3; i++) {
        await node(tester, 'tower-gun');
      }
      await node(tester, 'module-pierce');
      await tab(tester, 'Đại bác');
      await node(tester, 'tower-cannon');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.text('102'), findsOneWidget);
      await tap(tester, 'Chiến dịch');
      await stage(tester, 2);
      await details(tester);
      expect(find.text(change.mutation.label), findsOneWidget);
      expect(find.text(change.mutation.hint), findsOneWidget);
      expect(find.text('Súng băng'), findsOneWidget);
      expect(find.text('Đạn xuyên giáp · 1'), findsNothing);
      expect(find.text('Quạt lốc'), findsNothing);
      await tap(tester, 'Vào trận');
      await tester.pumpAndSettle();
      await tap(tester, 'Bắt đầu');
      await tap(tester, '×1');
      final second = tester.state<PlayScreenState>(find.byType(PlayScreen));
      second.advance(6000000);
      await tester.pump();
      expect(second.speed, 2);
      expect(
        second.game.robots.any((r) => r.mutation == change.mutation),
        isTrue,
      );
      if (Platform.isLinux) {
        await expectLater(
          find.byType(PlayScreen),
          matchesGoldenFile(_golden('evolved_battle')),
        );
      }
    },
  );

  testWidgets(
    'Đến Cây tiến hóa từ phát hiện, quay lại và thắng lại không tiến hóa',
    (tester) async {
      final storage = MemorySave();
      final short = Scenario(
        [
          [(tick: 0, column: 2, type: RobotType.soldier)],
        ],
        0,
        {},
      );
      await tester.pumpWidget(
        _app(
          ZDefHome(
            chapters: loadTemplates(maps: false),
            storage: storage,
            levels: [short, loadChapter()[1]],
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final first in [true, false]) {
        await tap(tester, 'Chiến dịch');
        await stage(tester, 1);
        await tester.pump();
        await tap(tester, 'Vào trận');
        await tester.pumpAndSettle();
        await place(tester, 2);
        await tap(tester, 'Bắt đầu');
        final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
        state.advance(20000000);
        await tester.pumpAndSettle();
        expect(Progress.decode(storage.value).evolution.history, hasLength(1));
        if (first) {
          expect(find.text('Da dày +3'), findsOneWidget);
          await tester.ensureVisible(find.text('Đến Cây tiến hóa'));
          await tap(tester, 'Đến Cây tiến hóa');
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump();
          expect(find.text('Cây tiến hóa'), findsOneWidget);
          await tester.tap(find.byTooltip('Quay lại'));
          await tester.pumpAndSettle();
        } else {
          expect(find.text('Quái vừa tiến hóa'), findsNothing);
          expect(find.text('Chiến thắng'), findsOneWidget);
        }
      }
    },
  );
  testWidgets('Sổ quan sát giữ ngày và cách trị sau khi mở lại', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress();
    for (final n in [1, 2, 3]) {
      final stats = MatchStats();
      stats.damage[TowerType.gun] = 68;
      stats.damage[TowerType.cannon] = 32;
      if (n == 2) stats.damage[TowerType.cannon] = 200;
      if (n == 3) stats.placements.addAll({1: 2, 2: 2, 6: 1});
      p.finish(
        level: n,
        earnedStars: 2,
        killsReward: 0,
        waves: 3,
        stats: stats,
        day: DateTime(2026, 12, 20 + n),
      );
    }
    p.samples[Mutation.armor] = 37;
    final storage = MemorySave()..value = p.encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Sổ quan sát');
    await tester.pumpAndSettle();
    expect(find.textContaining('Sau bài 1  ·  21/12/2026'), findsOneWidget);
    expect(find.textContaining('Đã hạ 37/100'), findsOneWidget);
    for (final d in p.evolution.history) {
      expect(find.text(d.mutation.label), findsOneWidget);
      expect(find.text(d.reason), findsOneWidget);
      expect(find.text(d.mutation.hint), findsOneWidget);
    }
    if (Platform.isLinux) {
      await expectLater(
        find.byType(ZDefHome),
        matchesGoldenFile(_golden('archive')),
      );
    }
  });

  testWidgets('Chơi lại Chương 1 chỉ xóa tiến trình khi xác nhận', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress();
    p.finish(
      level: 1,
      earnedStars: 2,
      killsReward: 0,
      waves: 3,
      stats: MatchStats()..damage[TowerType.gun] = 100,
      day: DateTime(2026, 12, 21),
    );
    p.towers[TowerType.gun] = 2;
    p.ammo[TowerType.gun] = 2;
    p.modules['pierce'] = 1;
    p.skills[Skill.strike] = 2;
    p.passives[Passive.wall] = 1;
    final original = p.encode();
    final storage = MemorySave()..value = original;
    await tester.pumpWidget(
      _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final campaign = tester.widget<Base>(find.byType(Base)).campaign;
    await tap(tester, 'Sổ quan sát');
    const reset = 'Chơi lại Chương 1 từ đầu';
    await tester.ensureVisible(find.text(reset));
    await tap(tester, reset);
    await tester.pumpAndSettle();
    expect(storage.value, original);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(_golden('reset_confirmation')),
      );
    }
    await tap(tester, 'Hủy');
    await tester.pumpAndSettle();
    expect(find.text('Da dày +3'), findsOneWidget);
    expect(campaign.progress.encode(), original);
    expect(storage.value, original);

    await tester.ensureVisible(find.text(reset));
    await tap(tester, reset);
    await tester.pumpAndSettle();
    await tap(tester, 'Xóa và chơi lại');
    await tester.pumpAndSettle();
    expect(storage.value, isNull);
    expect(campaign.progress.encode(), Progress().encode());
    expect(find.text('0'), findsOneWidget);
    await tap(tester, 'Chiến dịch');
    await stage(tester, 2);
    expect(find.text('Thắng bài 1 để mở'), findsOneWidget);
    expect(find.text('Chuẩn bị · Bài 2'), findsNothing);
    await stage(tester, 1);
    expect(find.text('Chuẩn bị · Bài 1'), findsOneWidget);
  });

  testWidgets('Bản hỏng không làm sập và chưa bị ghi đè', (tester) async {
    final storage = MemorySave()..value = '{';
    await tester.pumpWidget(
      _app(
        ZDefHome(
          chapters: loadTemplates(maps: false),
          storage: storage,
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Bản lưu hỏng'), findsOneWidget);
    expect(storage.value, '{');
  });

  testWidgets('Chuẩn bị không hết giờ, đổi ưu tiên, giữ Bùng sức và dời tháp', (
    tester,
  ) async {
    final play = await open(tester, size: const Size(320, 568));
    await tester.pump(const Duration(minutes: 2));
    expect(play.game.tick, 0);
    expect(find.byKey(const Key('card-gun')), findsOneWidget);
    expect(
      find.byTooltip('Súng liên thanh · Cơ khí · 50 năng lượng'),
      findsOneWidget,
    );
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    await tester.tapAt(cell(tester, 2, 14));
    await tester.pump();
    await tap(tester, 'Ưu tiên ↻');
    expect(play.game.at(2)!.priority.label, 'Mạnh nhất');
    await tester.longPressAt(cell(tester, 2, 14));
    await tester.pump();
    expect(play.game.at(2)!.boost, greaterThan(0));
    await tap(tester, 'Dời');
    await tester.tapAt(cell(tester, 5, 14));
    await tester.pump();
    expect(play.game.at(5)!.offline, 60);
    await tap(tester, 'Không kích');
    await tester.tapAt(cell(tester, 3, 2));
    await tester.pump();
    expect(play.game.strikeRow, 2);
    await tap(tester, '×1');
    play.advance(1000000);
    expect(play.game.tick, greaterThanOrEqualTo(60));
    expect(find.text('×2'), findsOneWidget);
  });

  testWidgets(
    'Ra nền và màn chuông cùng Activity đều dừng đến khi bấm chơi tiếp',
    (tester) async {
      final play = await open(tester);
      await tap(tester, 'Bắt đầu');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Đang tạm dừng'), findsOneWidget);
      await tap(tester, 'Chơi tiếp');
      final navigator = Navigator.of(play.context);
      navigator.push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => const Text('Chuông'),
        ),
      );
      await tester.pumpAndSettle();
      expect(play.paused, isTrue);
      final ticks = play.game.tick;
      navigator.pop();
      await tester.pumpAndSettle();
      play.advance(1000000);
      expect(play.game.tick, ticks);
      await tap(tester, 'Chơi tiếp');
      play.advance(1000000);
      expect(play.game.tick, ticks + hz);
    },
  );

  testWidgets('Thua, chơi lại từ đầu và không mở bài mới', (tester) async {
    final storage = MemorySave();
    final play = await open(tester, storage: storage);
    await tap(tester, 'Bắt đầu');
    play.advance(100000000);
    await tester.pump();
    expect(find.text('Thất bại'), findsOneWidget);
    expect(Progress.decode(storage.value).stars, isEmpty);
    await tap(tester, 'Chơi lại');
    expect(play.game.phase, Phase.prepare);
    expect(find.textContaining('Kỷ lục'), findsNothing);
  });

  testWidgets('Chỉ định quái bằng chạm, bán và hoàn đúng năng lượng', (
    tester,
  ) async {
    final play = await open(tester);
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    play.advance(2000000);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.tapAt(cell(tester, 2, 14));
      await tester.pump();
    }
    expect(find.text('Chạm vào quái cần tập trung đánh'), findsOneWidget);
    await tester.tapAt(cell(tester, 2, 2));
    await tester.pump();
    expect(play.game.at(2)!.focus, play.game.robots.first.id);
    final energy = play.game.energy;
    expect(find.text('+25'), findsOneWidget);
    await tap(tester, 'Bán');
    expect(play.game.energy, energy + 25);
    expect(play.game.towers, isEmpty);
  });

  testWidgets('Không kích hạ quái cuối thì hiện kết quả và lưu ngay', (
    tester,
  ) async {
    final storage = MemorySave();
    final play = await open(
      tester,
      storage: storage,
      scenario: singleSoldierWaves(),
    );
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    for (var i = 0; i < 3; i++) {
      play.advance(10000000);
      await tester.pump();
      await tap(tester, 'Đợt tiếp');
    }
    play.advance(1000000);
    await tester.pump();
    await tap(tester, 'Không kích');
    await tester.tapAt(cell(tester, 2, 1));
    await tester.pump();
    // Lưu ngay, còn vụ nổ cuối diễn nốt gần một giây rồi mới hiện kết quả.
    expect(Progress.decode(storage.value).stars[1], 3);
    expect(find.text('Chiến thắng'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Chiến thắng'), findsOneWidget);
  });

  testWidgets('Bùng sức Đại bác kết thúc ván, hiện thống kê và lưu sao', (
    tester,
  ) async {
    final storage = MemorySave();
    // Một Gã khổng lồ đi vào vùng chậm và còn vừa đủ máu cho ba đá.
    final scenario = Scenario(
      [
        [(tick: 0, column: 2, type: RobotType.heavy)],
      ],
      10,
      loadScenario().rewards,
      hpPercent: 125,
    );
    final play = await open(tester, storage: storage, scenario: scenario);
    final run = play.game;
    expect(run.build(2, TowerType.cannon), isTrue);
    run.start();
    run.steps(8 * hz);
    expect(run.build(3, TowerType.ice), isTrue);
    while (run.fighting && run.robots.single.hp > 150) {
      run.step();
    }
    expect(run.robots.single.slowed, isTrue);
    await tester.pump();
    await tester.longPressAt(cell(tester, 2, 14));
    await tester.pump();
    expect(Progress.decode(storage.value).stars[1], 3);
    await tester.pumpAndSettle();
    expect(find.text('Chiến thắng'), findsOneWidget);
    expect(find.textContaining('sát thương ·'), findsOneWidget);
    final ice = run.history.singleWhere((t) => t.type == TowerType.ice);
    expect(ice.slowTicks, greaterThan(0));
    expect(
      find.text('${(ice.slowTicks / hz).toStringAsFixed(1)} s làm chậm'),
      findsOneWidget,
    );
    expect(find.textContaining('Súng băng + Đại bác thêm'), findsOneWidget);
    expect(find.textContaining('Tường thép ${run.wall}/1000'), findsOneWidget);
  });

  testWidgets('Ảnh chuẩn chuẩn bị, vùng bắn và giao chiến', (tester) async {
    final play = await open(tester);
    await place(tester, 2);
    await tester.tapAt(cell(tester, 6, 14));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await expectLater(
      find.byType(PlayScreen),
      matchesGoldenFile(_golden('prepare')),
    );
    await tap(tester, 'Đặt · 50');
    await tap(tester, 'Bắt đầu');
    play.advance(16500000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await expectLater(
      find.byType(PlayScreen),
      matchesGoldenFile(_golden('battle')),
    );
  }, skip: !Platform.isLinux);

  for (final size in const [Size(360, 640), Size(390, 844)]) {
    testWidgets('Ảnh chuẩn khu mới ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Progress();
      for (var i = 1; i <= 20; i++) {
        p.stars[i] = 2;
      }
      for (final t in TowerType.values) {
        p.towers[t] = 7;
      }
      final area = Area(17, p);
      final run = AreaRun(area, effects: true);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: AreaScreen(
                progress: p,
                initial: (run, const AreaMarks(17, 11200, 4100, 11, 1)),
              ),
            ),
          ),
        ),
      );
      final screen = find.byType(AreaScreen);
      Future<void> shot(String name) => expectLater(
        screen,
        matchesGoldenFile(_golden('area_${size.width.toInt()}_$name')),
      );
      final board = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BoardPainter,
      );
      Offset seat(int i) {
        final r = tester.getRect(board), s = area.seats[i];
        return r.topLeft +
            Offset(
              (slotColumn(s) - .5) * r.width / columns,
              (slotRow(s) - .5) * r.height / wallRow,
            );
      }

      final first = find.byKey(const Key('area-card-0'));
      await shot('setup');
      final drag = await tester.startGesture(tester.getCenter(first));
      await drag.moveTo(seat(4));
      await tester.pump();
      await shot('drag');
      await drag.up();
      await tester.pump();
      expect(run.board.at(area.seats[4]), isNotNull);
      for (final i in [0, 2, 3]) {
        await tester.tap(first);
        await tester.pump();
        await tester.tapAt(seat(i));
        await tester.pump();
      }
      expect(run.tray, isEmpty);
      run.chips = 4;
      for (final i in [0, 4]) {
        for (var j = 0; j < 2; j++) {
          expect(run.upgrade(area.seats[i]), isTrue);
        }
      }
      final merge = await tester.startGesture(seat(0));
      await merge.moveTo(seat(4));
      await tester.pump();
      await shot('fusion');
      await merge.up();
      await tester.pump();
      expect(run.chips, 2);
      await tester.tap(find.text('Gộp 1'));
      await tester.pump();
      await tester.tap(find.text('Đánh đợt 1 và 2, điểm ×1,5'));
      await tester.pump();
      for (var i = 0; i < 43; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await shot('battle');
      await tester.tap(find.text('Dừng'));
      await tester.pump();
      await tester.tap(find.text('Chốt ván?'));
      await tester.pump();
      expect(find.text('Điểm từ đâu'), findsOneWidget);
      await tester.tap(find.text('Đánh lại cùng súng'));
      await tester.pump();
      expect(find.text('Đánh đợt 1'), findsOneWidget);
    }, skip: !Platform.isLinux);
  }
  for (final size in const [Size(360, 640), Size(390, 844)]) {
    testWidgets('Bản đồ Sinh tồn và xếp hạng ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Progress();
      for (int i = 1; i <= 15; i++) {
        p.stars[i] = 2;
      }
      for (final t in TowerType.values) {
        p.towers[t] = 7;
      }
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final memory = MemorySave(), campaign = Campaign(memory, p);
      DateTime now() => DateTime(2026, 12, 27);
      final book = p.areas;
      Future<void> open() async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        await tester.pumpWidget(
          _app(
            AreaMap(
              key: UniqueKey(),
              campaign: campaign,
              clock: now,
              seed: 71,
              rater: (seed, snapshot, region, boss) async => AreaMarks(
                seed,
                14841,
                4823,
                13,
                1,
                region: region,
                boss: boss,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> shot(String name) async {
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(_golden('area_${size.width.toInt()}_$name')),
        );
      }

      await open();
      await shot('start');
      await tester.tap(find.byKey(const ValueKey('area-1')));
      await shot('preview');
      await tester.tap(find.text('Vào khu'));
      await tester.pumpAndSettle();
      final r = tester.widget<AreaScreen>(find.byType(AreaScreen)).initial.$1;
      r.put(0, r.area.seats.first);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(Progress.decode(memory.value).areas.current, 1);
      await tester.binding.handlePopRoute();
      await shot('resume');
      await tester.tap(find.text('Vào khu'));
      await tester.pumpAndSettle();
      expect(find.text('Chốt ván ở khu 1 với 0 điểm?'), findsOneWidget);
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chơi tiếp · Khu 1'));
      await tester.pumpAndSettle();
      final run = tester.widget<AreaScreen>(find.byType(AreaScreen)).initial.$1;
      expect(run.board.towers, hasLength(1));
      run.score
        ..above = 7358.1
        ..below = 5362.7
        ..wall = 2936;
      run.wave = 16;
      final session = tester
          .widget<AreaScreen>(find.byType(AreaScreen))
          .session!;
      session.checkPass(run);
      await tester.tap(find.text('Dừng'));
      await tester.pump();
      await tester.tap(find.text('Chốt ván?'));
      await shot('result');
      await tester.drag(find.text('Điểm từ đâu'), const Offset(0, -430));
      await shot('opened');
      expect(find.text('Mở thêm 2 khu'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      book.entries[1]!.top.addAll([
        for (final n in [14653, 13258, 9650, 9132])
          (score: n, day: DateTime(2026, 12, 24).millisecondsSinceEpoch),
      ]);
      await tester.tap(find.byKey(const ValueKey('area-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xếp hạng'));
      await shot('ranks');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      book.entries[4]!.passed = true;
      await open();
      await shot('middle');
      book.entries[6]!.passed = true;
      await open();
      book.entries[8]!.passed = true;
      await open();
      await shot('boss');
      expect(find.textContaining('Mắt chúa'), findsWidgets);
      await tester.tap(find.text('Vào khu'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AreaScreen>(find.byType(AreaScreen)).initial.$1.tray,
        hasLength(6),
      );
      await shot('boss_setup');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      book.unlock(List.generate(55, (i) => i + 1), p, (i) => 10000 + i);
      await open();
      final rows = find.byWidgetPredicate(
        (w) => w is Row && w.key.toString().contains('area-row-'),
      );
      expect(rows.evaluate().length, lessThan(8));
      expect(find.byKey(const ValueKey('area-row-24')), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -850));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('area-row-24')), findsNothing);
      expect(rows.evaluate().length, lessThan(8));
    }, skip: !Platform.isLinux);
  }
  testWidgets('Ảnh chuẩn: gara, trận và kết quả Lái máy', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..parts = 1240
      ..hangar.floor = 4
      ..hangar.level = 7;
    await tester.pumpWidget(
      _app(
        MechScreen(
          campaign: Campaign(MemorySave(), p),
          seed: 1,
          clock: () => DateTime(2026, 12, 25, 9),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shot(String name) =>
        expectLater(find.byType(MechScreen), matchesGoldenFile(_golden(name)));
    await shot('mech_garage');
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    final state = tester.state<MechScreenState>(find.byType(MechScreen));
    final run = state.run!, bot = PilotBot(state.run!, 2, 1);
    while (run.seconds < 88) {
      bot.think();
      state.advance(16667);
    }
    await tester.pump();
    await shot('mech_battle');
    while (!run.over) {
      bot.think();
      state.advance(16667);
    }
    for (var i = 0; i < 90; i++) {
      state.advance(16667);
    }
    await tester.pumpAndSettle();
    await shot('mech_result');
  });

  testWidgets(
    'Ảnh chuẩn: cổng báo món ghép, chuỗi ở gara, món ghép trong trận',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Progress()
        ..parts = 1240
        ..hangar.floor = 6
        ..hangar.level = 12
        ..hangar.streak = 3
        ..hangar.chain = const MechChain(
          floor: 5,
          leg: 2,
          rig: Rig.gun,
          gifts: [
            MechGift.rocket,
            MechGift.bolt,
            MechGift.power,
            MechGift.pierce,
            MechGift.barrel,
            MechGift.drone,
          ],
          armor: 85,
          full: true,
        );
      await tester.pumpWidget(
        _app(
          MechScreen(
            campaign: Campaign(MemorySave(), p),
            seed: 1,
            clock: () => DateTime(2026, 12, 25, 9),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> shot(String name) => expectLater(
        find.byType(MechScreen),
        matchesGoldenFile(_golden(name)),
      );
      await shot('mech_chain');
      await tester.ensureVisible(find.byKey(const Key('combo-list')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('combo-list')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(_golden('mech_combos')),
      );
      await tester.tapAt(const Offset(200, 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('chain-go')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chain-go')));
      await tester.pump();
      final state = tester.state<MechScreenState>(find.byType(MechScreen));
      final run = state.run!, bot = PilotBot(run, 2, 1);
      void go(bool Function() done) {
        while (!done()) {
          if (run.over) fail("Ván đã hết trước khi chụp món ghép");
          bot.think();
          state.advance(16667);
        }
      }

      // Cổng đang tới có món ghép được với món đang mang.
      go(
        () => run.gates.any(
          (g) =>
              g.taken == null &&
              g.y > 7 &&
              (run.completes(g.left) ?? run.completes(g.right)) != null,
        ),
      );
      await tester.pump();
      await shot('mech_combo_gate');
      go(
        () =>
            run.has(MechCombo.hail) &&
            run.sparks.any(
              (s) => s.kind == SparkKind.ice && run.tick - s.tick == 7,
            ),
      );
      await tester.pump();
      await shot('mech_combo_hail');
    },
  );

  testWidgets('Ảnh chuẩn: gara máy chưa mở, ba máy mới và mưa đá', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..parts = 1240
      ..hangar.floor = 6
      ..hangar.level = 10;
    await tester.pumpWidget(
      _app(
        MechScreen(
          campaign: Campaign(MemorySave(), p),
          seed: 1,
          clock: () => DateTime(2026, 12, 25, 9),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shot(String name) =>
        expectLater(find.byType(MechScreen), matchesGoldenFile(_golden(name)));
    for (final rig in Rig.values.skip(1)) {
      await tester.tap(find.byKey(Key('rig-${rig.name}')));
      await tester.pumpAndSettle();
      if (rig == Rig.ray) await shot('rig_garage');
      final open = find.byKey(const Key('rig-open'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vào trận'));
      await tester.pump();
      final state = tester.state<MechScreenState>(find.byType(MechScreen));
      final run = state.run!, bot = PilotBot(run, 2, 1);
      while (run.seconds < 67.2) {
        bot.think();
        state.advance(16667);
      }
      await tester.pump();
      await shot('rig_${rig.name}');
      await tester.tap(find.byTooltip('Tạm dừng'));
      await tester.pump();
      await tester.tap(find.text('Bỏ ván'));
      await tester.pumpAndSettle();
    }
  });
}

class FakeBackup extends ZDefBackup {
  int restores = 0, changes = 0, exits = 0;
  @override
  String get status => 'Chưa lưu được lên Drive';
  @override
  Future<void> resume() async {}
  @override
  Future<void> changed() async {
    changes++;
  }

  @override
  Future<void> flush() async {
    exits++;
  }

  @override
  Future<void> reset() async {}
  @override
  Future<DriveCopy?> preview() async =>
      DriveCopy((Progress()..parts = 123).encode(), DateTime(2026, 12, 22));
  @override
  Future<void> restore(
    DriveCopy selected,
    Future<void> Function() replace,
  ) async {
    restores++;
    await replace();
  }
}
