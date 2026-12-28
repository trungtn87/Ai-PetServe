import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/ui/art.dart';

import 'helpers.dart';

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

Widget testApp(Widget child) => MaterialApp(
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
      matchesGoldenFile('goldens/linux/$name.png'),
    );
  }
}

void loadVisualFixture() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    await ZArt.open(bundle: _ArtFiles(), all: true);
  });
  tearDownAll(ZArt.close);
}
