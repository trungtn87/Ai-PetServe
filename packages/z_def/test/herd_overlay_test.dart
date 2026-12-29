import 'dart:io';

import 'package:flutter/services.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/squad.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

import 'package:z_def/ui/play_screen.dart';

import 'helpers.dart';

class _Save implements ZDefStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async => value = data;
  @override
  Future<void> deleteSave() async => value = null;
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    await ZArt.open(bundle: _ArtFiles(), all: true);
  });
  tearDownAll(ZArt.close);
  testWidgets('Trinh sát và kiểm tra đội chỉ hiện Lính và Nấm xác', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..chapter = 7;
    for (int n = 1; n <= 30; n++) {
      p.stars[n] = 2;
    }
    await tester.pumpWidget(
      _app(
        ZDefHome(
          storage: _Save()..value = p.encode(),
          chapters: loadTemplates(paths: true),
          levels: loadChapter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final progress = tester.widget<Base>(find.byType(Base)).campaign.progress;
    progress.generated[31] = Scenario(
      List.filled(4, [(tick: 0, column: 2, type: RobotType.flying)]),
      10,
      {},
      herdShare: 100,
    );
    await tester.tap(find.text('Chiến dịch'));
    await tester.pumpAndSettle();
    final stage = find.byKey(const ValueKey('stage-31'));
    await tester.ensureVisible(stage);
    await tester.tap(stage);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trinh sát'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scout-more')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<RobotTile>(find.byType(RobotTile)).type,
      RobotType.soldier,
    );
    expect(tester.widget<SquadCheck>(find.byType(SquadCheck)).enemies, {
      RobotType.soldier,
    });
    expect(tester.widget<HerdTile>(find.byType(HerdTile)).herd, Herd.shroom);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Thẻ Nhện tơ phủ sân, không dời tháp và cho chạm xuyên', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..chapter = 16;
    for (int i = 1; i <= 75; i++) {
      p.stars[i] = 2;
    }
    await tester.pumpWidget(
      _app(
        PlayScreen(
          campaign: Campaign(_Save(), p),
          level: 76,
          scenario: const Scenario(
            [
              [
                (tick: 5, column: 3, type: RobotType.heavy),
                (tick: 300, column: 2, type: RobotType.soldier),
              ],
            ],
            10,
            {},
            herdShare: 100,
          ),
          loadout: Loadout.trial,
        ),
      ),
    );
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    state.game.start();
    state.advance(40000);
    await tester.pump();
    final board = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    final before = tester.getRect(board);
    final card = find.textContaining(Herd.spider.tip.toLowerCase());
    expect(card, findsNothing);
    state.advance(300000);
    await tester.pump();
    expect(tester.getRect(board), before);
    expect(card, findsOneWidget);
    final bounds = tester.getRect(card);
    expect(bounds.top, greaterThan(before.top + before.height * .1));
    expect(bounds.bottom, lessThan(before.top + before.height * .8));
    expect(
      find
          .byKey(const Key('z-board'))
          .hitTestable(
            at: Alignment(
              0,
              2 * (bounds.center.dy - before.top) / before.height - 1,
            ),
          ),
      findsOneWidget,
    );
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/linux/herd_overlay.png'),
      );
    }
    await tester.pump(const Duration(seconds: 4));
    expect(card, findsNothing);
    expect(tester.getRect(board), before);
    await tester.pumpWidget(const SizedBox());
  });
}
