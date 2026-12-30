import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';

import 'helpers.dart';
import 'ui_test.dart' show MemorySave, cell, details, tap, stage;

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
      matchesGoldenFile('goldens/linux/modules_$name.png'),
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

  testWidgets(
    'Chuẩn bị tự chọn, hiện cặp đã nghiên cứu kể cả khi gắn Đạn chùm',
    (tester) async {
      phone(tester);
      final p = Progress()
        ..modules.addAll({'chain': 3, 'pierce': 2, 'cluster': 3, 'fire': 1});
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
      await stage(tester, 1);
      expect(find.textContaining('Chọn tối đa 1 module'), findsNothing);
      await shot('prepare');
      await details(tester);
      expect(find.textContaining('khi gắn Đạn cháy'), findsOneWidget);
      expect(find.textContaining('khi gắn Laser phá màng'), findsNothing);
      await tap(tester, 'Vào trận');
      await tester.pumpAndSettle();
      final g = tester.state<PlayScreenState>(find.byType(PlayScreen)).game;
      expect(g.loadout.modules, {
        TowerType.gun: 'chain',
        TowerType.cannon: 'cluster',
      });
      expect(g.battleModules, isTrue);
    },
  );

  for (final end in ['thắng', 'thua', 'thoát']) {
    testWidgets('Đổi trong trận và mở lại sau khi $end', (tester) async {
      phone(tester);
      final p = Progress()
        ..chapter = 4
        ..reduced = true
        ..modules.addAll({'chain': 3, 'pierce': 2});
      for (var i = 1; i <= 15; i++) {
        p.stars[i] = 3;
      }
      final store = MemorySave();
      final campaign = Campaign(store, p);
      final scenario = Scenario(
        [
          [
            (tick: 0, column: 2, type: RobotType.soldier),
            (tick: 10 * hz, column: 2, type: RobotType.soldier),
          ],
          [(tick: 0, column: 2, type: RobotType.soldier)],
        ],
        2,
        loadChapter().last.rewards,
      );
      await tester.pumpWidget(
        _app(
          PlayScreen(
            campaign: campaign,
            scenario: scenario,
            level: 16,
            loadout: Loadout(
              towers: [TowerType.gun, TowerType.cannon],
              skills: [Skill.strike, Skill.repair],
            ),
          ),
        ),
      );
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      final g = play.game
        ..energy = 750
        ..build(2, TowerType.gun);
      await tap(tester, 'Bắt đầu');
      final board = find.byKey(const Key('z-board'));
      final rect = tester.getRect(board);
      final at = cell(tester, 2, 14);
      await tester.tapAt(at);
      await tester.pump();
      expect(find.text('Module mở ở cấp 3'), findsOneWidget);
      await tap(tester, 'Nâng 2');
      play.advance(1100000);
      await tester.pump();
      expect(find.textContaining('Nâng 3 gắn Đạn nảy'), findsOneWidget);
      expect(tester.getRect(board), rect);
      if (end == 'thắng') await shot('level2');
      await tap(tester, 'Nâng 3');
      expect(find.text('Đã gắn Đạn nảy'), findsOneWidget);
      play.advance(1100000);
      await tester.pump();
      final other = find.byKey(const ValueKey('battle-pierce'));
      expect(tester.getSize(other).height, greaterThanOrEqualTo(44));
      expect(tester.getTopLeft(other).dy, greaterThanOrEqualTo(rect.bottom));
      expect(tester.getRect(board), rect);
      for (final label in ['Cấp trận', 'Bùng sức', 'Ưu tiên ↻', 'Dời', 'Bán']) {
        final text = find.text(label);
        final button = find.ancestor(
          of: text,
          matching: find.byType(TextButton),
        );
        expect(
          tester.getTopLeft(text).dy - tester.getTopLeft(button).dy,
          greaterThanOrEqualTo(3),
          reason: label,
        );
      }
      if (end == 'thắng') await shot('level3');
      await tester.tap(other);
      await tester.pump();
      expect(find.text('Đạn xuyên giáp · Bỏ qua 7 giáp'), findsOneWidget);
      expect(g.at(2)!.module, Module.pierce);
      if (end != 'thoát') {
        if (end == 'thua') g.sell(2);
        for (int i = 0; i < 450 && !g.over; i++) {
          play.advance(1000000);
          if (g.wave == 2 && g.fighting && end == 'thắng') {
            await tester.tapAt(at);
            await tester.pump();
            expect(find.text('Siêu tháp'), findsOneWidget);
            expect(tester.getRect(board), rect);
            await shot('surge');
            play.advance(90000000);
          }
        }
        expect(g.phase, end == 'thắng' ? Phase.won : Phase.lost);
      }
      await tester.pumpWidget(const SizedBox());
      await campaign.leave();
      final reopened = await Campaign.open(store);
      expect(reopened.progress.preferredModule(TowerType.gun), Module.pierce);
    });
  }
}
