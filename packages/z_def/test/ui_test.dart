import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:z_def/core/balance_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/ui/play_screen.dart';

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

Widget _app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(
    fontFamily: 'BeVietnamPro',
    useMaterial3: true,
    brightness: Brightness.dark,
  ),
  home: child,
);

class MemoryBest implements ZDefStorage {
  int? value;
  @override
  Future<int?> read() async => value;
  @override
  Future<void> saveBest(int hp) async {
    value = hp;
  }
}

Future<PlayScreenState> open(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  MemoryBest? storage,
  Scenario? scenario,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      PlayScreen(
        scenario: scenario ?? loadScenario(),
        storage: storage ?? MemoryBest(),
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

void main() {
  setUpAll(_loadFonts);

  testWidgets('Chuẩn bị không hết giờ, đổi ưu tiên, giữ quá tải và dời tháp', (
    tester,
  ) async {
    final play = await open(tester, size: const Size(320, 568));
    await tester.pump(const Duration(minutes: 2));
    expect(play.game.tick, 0);
    await place(tester, 2);
    await tap(tester, 'Bắt đầu');
    await tester.tapAt(cell(tester, 2, 14));
    await tester.pump();
    await tap(tester, 'Gần nhất ↻');
    expect(play.game.at(2)!.priority.label, 'Mạnh nhất');
    await tester.longPressAt(cell(tester, 2, 14));
    await tester.pump();
    expect(play.game.at(2)!.boost, greaterThan(0));
    await tap(tester, 'Dời · 25');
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

  testWidgets('Thua, chơi lại từ đầu và giữ kỷ lục trước', (tester) async {
    final storage = MemoryBest()..value = 400;
    final play = await open(tester, storage: storage);
    await tap(tester, 'Bắt đầu');
    play.advance(100000000);
    await tester.pump();
    expect(find.text('Thất bại'), findsOneWidget);
    expect(storage.value, 400);
    await tap(tester, 'Chơi lại');
    expect(play.game.phase, Phase.prepare);
    expect(find.text('Kỷ lục · 400 máu'), findsOneWidget);
  });

  testWidgets('Chỉ định robot bằng chạm, bán và hoàn đúng điện', (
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
    expect(find.text('Chạm robot cần tập trung bắn'), findsOneWidget);
    await tester.tapAt(cell(tester, 2, 2));
    await tester.pump();
    expect(play.game.at(2)!.focus, play.game.robots.first.id);
    final energy = play.game.energy;
    await tap(tester, 'Bán +25');
    expect(play.game.energy, energy + 25);
    expect(play.game.towers, isEmpty);
  });

  testWidgets('Không kích hạ robot cuối thì hiện kết quả và lưu ngay', (
    tester,
  ) async {
    final storage = MemoryBest();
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
    expect(find.text('Chiến thắng'), findsOneWidget);
    expect(storage.value, wallHp);
  });

  testWidgets('Quá tải Pháo kết thúc ván, hiện thống kê và lưu kỷ lục', (
    tester,
  ) async {
    final storage = MemoryBest();
    final play = await open(tester, storage: storage);
    final run = BalanceBot(play.game.scenario).play().game;
    for (final c in run.commands.take(run.commands.length - 1)) {
      play.game.steps(c.tick - play.game.tick);
      expect(play.game.issue(c.order, c.column, c.argument, c.target), isTrue);
    }
    // Lệnh cuối kết thúc trận ngay giữa hai nhịp. Thực hiện qua cử chỉ thật.
    final last = run.commands.last;
    expect(last.order, Order.overload);
    play.game.steps(last.tick - play.game.tick);
    await tester.longPressAt(cell(tester, last.column, 14));
    await tester.pump();
    expect(storage.value, run.wall);
    expect(find.text('Chiến thắng'), findsOneWidget);
    expect(find.textContaining('sát thương'), findsNWidgets(6));
    expect(find.textContaining('Tường ${run.wall}/1000'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(PlayScreen),
        matchesGoldenFile(_golden('result')),
      );
    }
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
}
