import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/memory/memory_repository.dart';

import 'mini_chat_regressions_test.dart' show host, panel;

void main() {
  final out = Platform.environment['Z_ACTION_PREVIEW'];
  testWidgets('render the local action card in Mini Chat with sample entries', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Future<ByteData> load(String path) async =>
          ByteData.sublistView(await File(path).readAsBytes());
      await (FontLoader('BeVietnamPro')
            ..addFont(load('assets/fonts/BeVietnamPro-Regular.ttf'))
            ..addFont(load('assets/fonts/BeVietnamPro-Bold.ttf')))
          .load();
      await (FontLoader('MaterialIcons')..addFont(
            load('build/unit_test_assets/fonts/MaterialIcons-Regular.otf'),
          ))
          .load();
    });
    final repo = InMemoryChatRepository();
    final draft = Planner.parse(
      'Đổ xăng 100k và mai 8 giờ sáng nhắc anh bảo dưỡng xe',
      0,
      DateTime.now(),
    )!;
    draft.steps.first.data.addAll({
      'source': 'mock',
      'sourceLabel': 'Cá nhân · Ví tiền mặt',
    });
    final slot = ActionSlot(repo);
    expect(await slot.swap(null, draft), isTrue);
    final key = GlobalKey();
    await tester.pumpWidget(
      host(
        RepaintBoundary(
          key: key,
          child: SizedBox(width: 332, height: 430, child: panel(repo)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out!).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
  }, skip: out == null);
}
