import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/ui/mech_screen.dart';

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
  for (final small in [false, true]) {
    final suffix = small ? '_360' : '';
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
      state.advance(1600000);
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
