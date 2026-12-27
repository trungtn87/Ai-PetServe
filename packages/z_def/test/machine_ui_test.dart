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

import 'helpers.dart';
import 'herds_art_test.dart' show board;
import 'zone_machine_test.dart' show arena, add;
import 'ui_test.dart' show MemorySave, tap;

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

  for (int z = 0; z <= 5; z++) {
    testWidgets('Máy và hàng kỹ năng $z', (tester) async {
      phone(tester);
      if (z == 5) tester.view.physicalSize = const Size(360, 640);
      final p = Progress()..chapter = 12 + z;
      final level = p.chapter * 5 - 4;
      for (int i = 1; i < level; i++) {
        p.stars[i] = 3;
      }
      final campaign = Campaign(MemorySave(), p);
      await tester.pumpWidget(
        _app(
          PlayScreen(
            campaign: campaign,
            scenario: const Scenario(
              [
                [(tick: 90000, column: 2, type: RobotType.soldier)],
              ],
              10,
              {},
            ),
            level: level,
            loadout: Loadout(
              towers: [
                TowerType.gun,
                TowerType.cannon,
                TowerType.coil,
                TowerType.ice,
              ],
              skills: [Skill.strike, Skill.repair],
            ),
          ),
        ),
      );
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      final g = play.game..energy = 1500;
      for (final c in slots) {
        g.build(c, c.isEven ? TowerType.cannon : TowerType.gun);
      }
      if (z == 5) {
        play.payout = const Payout(300, 3, true, 3);
        g
          ..wave = 1
          ..phase = Phase.won
          ..extend();
      }
      await tap(tester, 'Bắt đầu');
      final m = g.machine!;
      for (int i = 0; i < 21; i++) {
        add(
          g,
          col: z == 3 && i < 9 ? 4 : i % 7 + 1,
          row: 3 + i * 5 % 9,
          type: i % 4 == 0 ? RobotType.heavy : RobotType.soldier,
        );
      }
      play.paused = true;
      final charge = m.charge;
      play.advance(1000000);
      expect(m.charge, charge);
      play.paused = false;
      play.advance(100000);
      await tester.pump();
      if (z == 0) await shot('empty');
      m.charge = 3 * ZoneMachine.interval;
      play.advance(100000);
      await tester.pump();
      final button = find.byKey(const Key('zone-machine'));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
      if (z == 5) {
        expect(find.text('Gọi máy'), findsOneWidget);
        await shot('extra');
      } else {
        await tester.tap(button);
        await tester.pump();
        expect(m.uses, 1);
        play.advance(300000);
        await tester.pump();
        await shot(m.kind.name);
      }
      expect(tester.takeException(), isNull);
    });
  }
  test('160 quái khi axit đang chạy', () {
    final clock = Stopwatch();
    late Game g;
    const rounds = 10, ticks = 120;
    for (int n = 0; n < rounds; n++) {
      g = arena(2);
      for (int i = 0; i < 160; i++) {
        add(g, col: i % 7 + 1, row: 8 + i % 2);
      }
      g.issue(Order.machine);
      clock.start();
      g.steps(ticks);
      clock.stop();
      expect(g.robots, hasLength(160));
    }
    final canvas = TestRecordingCanvas();
    board(g).paint(canvas, const Size(364, 700));
    final us = clock.elapsedMicroseconds / (rounds * ticks);
    // ignore: avoid_print
    print('Máy khu 160 · $us μs · ${canvas.invocations.length} lệnh');
    expect(us, lessThan(1000));
    expect(canvas.invocations.length, lessThanOrEqualTo(900));
  });
}
