import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/pilot.dart' show Rig;
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';

import 'helpers.dart';
import 'ui_test.dart' show MemorySave, cell, tap, stage;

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
      matchesGoldenFile('goldens/linux/fusion_$name.png'),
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

  testWidgets('Chuẩn bị chỉ mang tháp thường dù đã học', (tester) async {
    phone(tester);
    final p = Progress()..chapter = 12;
    for (int i = 1; i <= 55; i++) {
      p.stars[i] = 3;
    }
    for (final t in p.opened) {
      p.towers[t] = 10;
      p.ammo[t] = 5;
      p.apex[t] = Apex.of(t).first;
    }
    p.recipes.add(Fusion.grove);
    final store = MemorySave()..value = p.encode();
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: store,
          chapters: loadTemplates(),
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Chiến dịch');
    await stage(tester, 56);
    await tester.ensureVisible(find.byKey(const ValueKey('pick-gun')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-grove')), findsNothing);
    await shot('prepare');
  });

  Future<PlayScreenState> open(WidgetTester tester, {bool rare = false}) async {
    phone(tester);
    final p = Progress()
      ..modules.addAll({'chain': 3, 'pierce': 2, 'fire': 2, 'cluster': 3});
    for (int i = 1; i <= 55; i++) {
      p.stars[i] = 3;
    }
    p.chapter = 12;
    for (final t in p.opened) {
      p.towers[t] = 10;
      p.ammo[t] = 5;
      p.apex[t] = Apex.of(t).first;
    }
    if (rare) p.recipes.add(Fusion.grove);
    const team = [
      TowerType.gun,
      TowerType.cannon,
      TowerType.coil,
      TowerType.antiAir,
      TowerType.ice,
    ];
    await tester.pumpWidget(
      _app(
        PlayScreen(
          campaign: Campaign(MemorySave(), p),
          scenario: singleSoldierWaves().campaign(56),
          level: 56,
          loadout: Loadout(towers: team, skills: [Skill.strike, Skill.repair]),
        ),
      ),
    );
    final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
    final g = play.game..energy = 5000;
    for (final (index, t) in team.indexed) {
      final slot = slots[index];
      g.build(slot, t);
      if (index == 4) continue;
      for (var i = 0; i < 2; i++) {
        g.upgrade(slot);
        g.at(slot)!.offline = 0;
      }
    }
    await tap(tester, 'Bắt đầu');
    for (int i = 0; i < 12; i++) {
      g.robots.add(
        Robot(200 + i, RobotType.values[i % 5], 1 + i % 7, health: 10000)
          ..distance = (2 + i % 8) * units,
      );
    }
    await tester.pump(const Duration(milliseconds: 220));
    return play;
  }

  for (final rare in [false, true]) {
    testWidgets('Kéo ngay 13 điểm, thả lệch nửa ô · hiếm $rare', (
      tester,
    ) async {
      final play = await open(tester, rare: rare);
      final g = play.game;
      final board = find.byKey(const Key('z-board'));
      final before = tester.getRect(board);
      final from = cell(tester, 1, 14), to = cell(tester, 2, 14);
      await tester.tapAt(from);
      await tester.pump();
      expect(find.text('Kéo lên tháp cấp 3 khác để ghép'), findsOneWidget);
      final finger = await tester.startGesture(from);
      await finger.moveBy(const Offset(13, 0));
      final tick = g.tick;
      await tester.pump(const Duration(milliseconds: 200));
      expect(g.tick, tick);
      await finger.moveTo(to);
      await tester.pump();
      expect(tester.getRect(board), before);
      if (!rare) {
        expect(find.textContaining('Học Bãi chông'), findsOneWidget);
        await shot('drag');
      }
      await finger.moveTo(to - const Offset(0, 24));
      await finger.up();
      await tester.pump();
      expect(g.at(1), isNull);
      expect(g.at(2)!.fusion, rare ? Fusion.grove : null);
      expect(tester.getRect(board), before);
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.tick, greaterThan(tick));
      play.advance(1000000);
      await tester.pump();
      await shot(rare ? 'rare' : 'selected');
    });
  }

  testWidgets('Chạm, giữ, thôi kéo, hủy, nghỉ và xuống nền', (tester) async {
    final play = await open(tester);
    final g = play.game;
    final at = cell(tester, 1, 14);
    await tester.longPressAt(at);
    expect(g.overloads, 1);
    await tester.dragFrom(cell(tester, 6, 14), const Offset(0, -75));
    await tester.pump();
    expect(find.text('Nâng lên cấp 3 để ghép'), findsOneWidget);
    g.phase = Phase.rest;
    g.rest = 100;
    for (final action in ['outside', 'cancel', 'background']) {
      final finger = await tester.startGesture(at);
      await finger.moveTo(cell(tester, 2, 14));
      final left = g.rest;
      await tester.pump(const Duration(milliseconds: 200));
      expect(g.rest, left);
      if (action == 'cancel') {
        await finger.cancel();
      } else {
        if (action == 'background') {
          play.didChangeAppLifecycleState(AppLifecycleState.inactive);
        } else {
          await finger.moveTo(Offset.zero);
        }
        await finger.up();
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(g.at(1), isNotNull);
      if (action == 'background') {
        expect(play.paused, isTrue);
      } else {
        expect(g.rest, lessThan(left));
      }
    }
  });
  testWidgets('Máy đang ra trận, phân biệt nơi bắt đầu kéo', (tester) async {
    final play = await open(tester);
    final g = play.game;
    g.mech = WallMech(Rig.gun, 1, 12)..left = hz * 10;
    await tester.dragFrom(cell(tester, 6, 14), const Offset(-160, 0));
    expect(g.mech!.aim, isNotNull);
    final aim = g.mech!.aim;
    final finger = await tester.startGesture(cell(tester, 1, 14));
    await finger.moveTo(cell(tester, 3, 14));
    await finger.up();
    expect(g.at(1), isNull);
    expect(g.mech!.aim, aim);
    await tester.dragFrom(cell(tester, 3, 14), const Offset(145, 0));
    expect(g.mech!.aim, isNot(aim));
  });
}
