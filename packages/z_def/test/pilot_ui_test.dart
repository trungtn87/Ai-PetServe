import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/ui/mech_screen.dart';
import 'package:z_def/ui/mech_painter.dart';

import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';

import 'helpers.dart';
import 'ui_test.dart' show MemorySave;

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
void phone(WidgetTester tester, {bool small = false}) {
  tester.view.physicalSize = small
      ? const Size(360, 640)
      : const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> shot(String name) async {
  if (Platform.isLinux) {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/linux/pilot_$name.png'),
    );
  }
}

Future<MechScreenState> openGarage(
  WidgetTester tester, {
  bool small = false,
}) async {
  phone(tester, small: small);
  final p = Progress()
    ..parts = 8200
    ..hangar.hunt = 3
    ..hangar.floor = 17
    ..hangar.level = 29;
  p.hangar.opened.addAll([Rig.ray, Rig.mortar]);
  await tester.pumpWidget(
    _app(
      MediaQuery(
        data: MediaQueryData(
          size: tester.view.physicalSize,
          textScaler: TextScaler.linear(small ? 1.3 : 1),
        ),
        child: MechScreen(
          campaign: Campaign(MemorySave(), p),
          seed: 8,
          clock: () => DateTime(2026, 12, 27),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state(find.byType(MechScreen));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    await ZArt.open(bundle: _ArtFiles(), all: true);
  });
  tearDownAll(ZArt.close);
  test('Lái máy · nhịp luật và khung đông nhất trong bốn trận', () {
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
    final timer = Stopwatch();
    int samples = 0, commands = 0;
    for (final rig in Rig.values) {
      int peak = 0;
      final r = PilotRun(floor: 7, level: 11, seed: 3, rig: rig);
      final b = PilotBot(r, 1, 5);
      while (!r.over) {
        b.think();
        timer.start();
        r.step();
        timer.stop();
        samples++;
        final n =
            r.prey.length +
            r.shots.length +
            r.sparks.length +
            r.spits.length +
            r.bombs.length;
        if (n <= peak) continue;
        peak = n;
        final canvas = TestRecordingCanvas();
        MechPainter(
          r,
          labels,
          still: false,
        ).paint(canvas, const Size(412, 915));
        if (canvas.invocations.length > commands) {
          commands = canvas.invocations.length;
        }
      }
    }
    final us = timer.elapsedMicroseconds / samples;
    // ignore: avoid_print
    print(
      'Lái máy · $samples nhịp · ${us.toStringAsFixed(2)} μs · $commands lệnh vẽ',
    );
    expect(commands, lessThan(900));
    expect(us, lessThan(500));
  });
  for (final small in [false, true]) {
    final suffix = small ? '_360' : '';
    testWidgets('Săn trùm và kết quả$suffix', (tester) async {
      final state = await openGarage(tester, small: small);
      await tester.tap(find.text('Săn trùm'));
      await tester.pumpAndSettle();
      await shot('hunt$suffix');
      await tester.tap(find.text('Săn bậc 4'));
      await tester.pump();
      final r = state.run!;
      expect(r.rank, 4);
      r
        ..felled = 3
        ..kills = 93
        ..tick = 16 * pilotHz - 1;
      state.advance(16667);
      state.advance(16667);
      state.advance(3000000);
      r.boss!.hp *= .28;
      r.armor = 0;
      for (int i = 0; i < 90; i++) {
        state.advance(16667);
      }
      await tester.pumpAndSettle();
      expect(find.text('Hạ 3/4 trùm · Bậc 4'), findsOneWidget);
      expect(state.hangar.hunted, 3);
      await shot('result$suffix');
      await tester.tap(find.text('Gara'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Săn bậc 4'));
      await tester.pump();
      await tester.tap(find.byTooltip('Tạm dừng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ ván'));
      await tester.pumpAndSettle();
      expect(state.hangar.runs, 1);
    });
    testWidgets('Trùm giận$suffix', (tester) async {
      final state = await openGarage(tester, small: small);
      await tester.tap(find.text('Vào trận'));
      await tester.pump();
      final r = state.run!..tick = bossSecond * pilotHz - 1;
      r.step();
      r.boss!
        ..y = 2.6
        ..hp = r.boss!.maxHp * .4;
      r.tick += 4 * pilotHz - 1;
      r.step();
      for (int i = 0; i < 40; i++) {
        r.step();
      }
      state.advance(0);
      state.advance(2200000);
      await tester.pump();
      await shot('rage$suffix');
    });
    for (final name in ['crate', 'drum', 'block']) {
      testWidgets('Đường $name$suffix', (tester) async {
        final state = await openGarage(tester, small: small);
        await tester.tap(find.text('Vào trận'));
        await tester.pump();
        final run = state.run!..tick = 5 * pilotHz;
        void put(
          Prey k,
          double x,
          double y, {
          MechGift? gift,
          bool elite = false,
        }) {
          run.prey.add(
            PreyUnit(
              100 + run.prey.length,
              k,
              x,
              y,
              k.hp,
              gift: gift,
              elite: elite,
            ),
          );
        }

        final g = GiftGate(MechGift.drone, MechGift.power)..y = 4;
        g.load[1] = 90;
        if (name == 'crate') {
          run.gates.add(g);
          put(Prey.crate, 2.1, 6.9, gift: MechGift.drone);
          put(Prey.drum, 4.4, 5.9);
          put(Prey.block, 5.6, 4.4, elite: true);
        } else if (name == 'drum') {
          g.y = 9;
          g.load[0] = GiftGate.requiredTicks;
          run.gates.add(g);
          put(Prey.thief, 2, 4.7, gift: MechGift.power);
          for (int i = 0; i < 5; i++) {
            put(Prey.drum, 4.4 + i * .4, 3.8 + i * .65);
          }
        } else {
          put(Prey.block, 1.2, 8.8);
          put(Prey.block, 5.8, 8.8);
          put(Prey.crate, 4.9, 4, gift: MechGift.frost);
        }
        for (int i = 0; i < 6; i++) {
          put(Prey.soldier, .65 + i * 1.1, 2.4 + i % 2 * .55);
        }
        for (int i = 0; i < 5; i++) {
          run.shots.add(PilotShot(3.35, 11 - i * .86, 0, -15, 12));
        }
        state.advance(0);
        await tester.pump();
        await shot('$name$suffix');
      });
    }
  }
}
