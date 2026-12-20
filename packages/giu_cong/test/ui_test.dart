import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giu_cong/core/core.dart';
import 'package:giu_cong/giu_cong.dart';
import 'package:giu_cong/ui/play_screen.dart';
import 'package:giu_cong/ui/records.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Ảnh chuẩn chỉ so trên Linux (CI), vì chữ vẽ khác nhau giữa các hệ.
String _golden(String name) => Platform.isLinux ? 'goldens/linux/$name.png' : 'goldens/$name.png';

Future<void> _loadFonts() async {
  final root = '${packageRoot()}/../../assets/fonts';
  final loader = FontLoader('BeVietnamPro');
  for (final f in ['BeVietnamPro-Regular.ttf', 'BeVietnamPro-SemiBold.ttf', 'BeVietnamPro-Bold.ttf']) {
    final bytes = File('$root/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await iconLoader.load();
  }
}

Widget _app(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'BeVietnamPro', useMaterial3: true, brightness: Brightness.dark),
      home: child,
    );

/// Chạm vào ô (c, r) trên bàn.
Future<void> _tapCell(WidgetTester tester, GameMap map, int c, int r) async {
  final rect = tester.getRect(find.byKey(const Key('gc-board')));
  final cell = math.min(rect.width / map.cols, rect.height / map.rows);
  final dx = rect.left + (rect.width - cell * map.cols) / 2;
  final dy = rect.top + (rect.height - cell * map.rows) / 2;
  await tester.tapAt(Offset(dx + (c + 0.5) * cell, dy + (r + 0.5) * cell));
  await tester.pump();
}

void main() {
  final config = loadConfig();
  final maps = loadMaps();
  final map = maps.first;

  setUpAll(_loadFonts);

  Future<PlayScreenState> pumpPlay(
    WidgetTester tester, {
    Future<bool> Function(Replay, BestResult)? onFinished,
  }) async {
    tester.view.physicalSize = const Size(412, 915) * 2.625;
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(PlayScreen(
      config: config,
      map: map,
      seed: 7,
      autoRun: false,
      onFinished: onFinished ?? (_, _) async => false,
    )));
    return tester.state<PlayScreenState>(find.byType(PlayScreen));
  }

  testWidgets('Chọn map: 3 thẻ, chưa chơi, chạm mở màn chuẩn bị', (tester) async {
    final storage = MemoryGiuCongStorage();
    await tester.pumpWidget(_app(GiuCongHome(
      storage: storage,
      seedSource: () => 3,
      loader: () async => GiuCongData(config: config, maps: maps, rejected: const {}),
    )));
    await tester.pump();
    for (final m in maps) {
      expect(find.byKey(Key('gc-map-${m.id}')), findsOneWidget);
    }
    expect(find.text('Chưa chơi'), findsNWidgets(3));
    await tester.tap(find.byKey(Key('gc-map-${map.id}')));
    // Màn chơi có nhịp chạy liên tục nên không chờ yên được; bước vài khung hình.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Chuẩn bị đợt 1'), findsOneWidget);
    expect(find.textContaining('AI báo trước'), findsOneWidget);
    // Rời màn chơi khi còn ván thì hỏi trước.
    await tester.tap(find.byKey(const Key('gc-back')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bỏ ván này?'), findsOneWidget);
    await tester.tap(find.text('Bỏ ván'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(Key('gc-map-${map.id}')), findsOneWidget);
  });

  testWidgets('Đặt tháp, gỡ tháp vừa đặt được hoàn đủ tiền', (tester) async {
    final play = await pumpPlay(tester);
    final slot = map.slots.first;
    await _tapCell(tester, map, slot.cell.c, slot.cell.r);
    expect(play.game.towerAt(slot.id)?.type, TowerType.pulse);
    expect(find.text('${config.startEnergy - config.tower(TowerType.pulse).cost}'), findsOneWidget);
    expect(find.byKey(const Key('gc-remove')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gc-remove')));
    await tester.pump();
    expect(play.game.towerAt(slot.id), isNull);
    expect(find.text('${config.startEnergy}'), findsOneWidget);
  });

  testWidgets('Thiếu điện thì báo, không đặt', (tester) async {
    final play = await pumpPlay(tester);
    await tester.tap(find.byKey(const Key('gc-tower-cannon')));
    await tester.pump();
    for (final slot in map.slots.take(3)) {
      await _tapCell(tester, map, slot.cell.c, slot.cell.r);
    }
    expect(play.game.towers.length, 2);
    expect(find.byKey(const Key('gc-toast')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Hết giờ chuẩn bị thì tự vào giao tranh, đánh hết thì ra màn kết quả', (tester) async {
    Replay? saved;
    final play = await pumpPlay(tester, onFinished: (replay, result) async {
      saved = replay;
      return true;
    });
    play.advance(config.prepSeconds.first + 0.1);
    await tester.pump();
    expect(find.text('Giao tranh'), findsOneWidget);
    expect(find.textContaining('AI chọn'), findsOneWidget);
    // Không xây gì: thua trước khi hết 3 đợt.
    for (var i = 0; i < 20000 && !play.game.isOver; i++) {
      play.advance(0.1);
    }
    await tester.pump();
    expect(find.byKey(const Key('gc-result')), findsOneWidget);
    expect(find.text('Lõi đã vỡ'), findsOneWidget);
    expect(find.byKey(const Key('gc-leak-sentence')), findsOneWidget);
    expect(saved?.mapId, map.id);
    await tester.tap(find.byKey(const Key('gc-replay')));
    await tester.pump();
    expect(find.text('Chuẩn bị đợt 1'), findsOneWidget);
    expect(play.game.seed, 7);
  });

  testWidgets('Ra nền thì tự tạm dừng', (tester) async {
    final play = await pumpPlay(tester);
    play.startWave();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(play.paused, isTrue);
    expect(find.text('Đang tạm dừng'), findsOneWidget);
    final ticks = play.game.totalTicks;
    play.advance(1);
    expect(play.game.totalTicks, ticks);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.byKey(const Key('gc-resume')));
    await tester.pump();
    play.advance(1);
    expect(play.game.totalTicks, greaterThan(ticks));
  });

  testWidgets('Kết quả tốt nhất được lưu và đọc lại', (tester) async {
    final records = GiuCongRecords();
    expect(records.add(const Replay(mapId: 'a', seed: 1, builds: []), const BestResult(won: false, coreHp: 0)), isTrue);
    expect(records.add(const Replay(mapId: 'a', seed: 2, builds: []), const BestResult(won: true, coreHp: 5)), isTrue);
    expect(records.add(const Replay(mapId: 'a', seed: 3, builds: []), const BestResult(won: true, coreHp: 4)), isFalse);
    for (var i = 0; i < 30; i++) {
      records.add(Replay(mapId: 'b', seed: i, builds: const []), const BestResult(won: false, coreHp: 0));
    }
    final again = GiuCongRecords.decode(records.encode());
    expect(again.best['a']!.coreHp, 5);
    expect(again.recent.length, GiuCongRecords.keepRecent);
    expect(GiuCongRecords.decode('hỏng').best, isEmpty);
  });

  testWidgets('Ảnh chuẩn màn Chuẩn bị đợt', (tester) async {
    final play = await pumpPlay(tester);
    play.game.build('o7', TowerType.cannon);
    play.selectedSlot = 'o7';
    play.advance(4.2);
    await tester.pump();
    await expectLater(find.byType(PlayScreen), matchesGoldenFile(_golden('giu_cong_prepare')));
  });

  testWidgets('Ảnh chuẩn màn Giao tranh', (tester) async {
    final play = await pumpPlay(tester);
    play.game.build('o7', TowerType.cannon);
    play.game.build('o8', TowerType.pulse);
    play.game.build('o5', TowerType.slow);
    play.startWave();
    for (var i = 0; i < 90; i++) {
      play.advance(0.1);
    }
    await tester.pump();
    await expectLater(find.byType(PlayScreen), matchesGoldenFile(_golden('giu_cong_battle')));
  });
}
