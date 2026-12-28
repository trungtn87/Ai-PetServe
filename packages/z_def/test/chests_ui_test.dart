import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/chests_view.dart';

import 'helpers.dart';
import 'ui_test.dart' show MemorySave, loadUiAssets;

class _Store extends MemorySave {
  int writes = 0;
  @override
  Future<void> write(String data) {
    writes++;
    return super.write(data);
  }
}

Future<Campaign> openMap(
  WidgetTester t,
  Size size, {
  int current = 17,
  int chapters = 28,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final p = Progress()
    ..chapter = current
    ..parts = 8200
    ..reduced = size.width == 320;
  final levels = loadChapter(), templates = loadTemplates(paths: true);
  for (int i = 1; i < chapters; i++) {
    final stars = i == 17
        ? [3, 3, 2, 3, 3]
        : i % 3 == 0
        ? [3, 3, 3, 3, 3]
        : [3, 2, 3, 3, 2];
    for (int j = 0; j < 5; j++) {
      p.stars[(i - 1) * 5 + j + 1] = stars[j];
    }
    if (i >= 4) {
      p.generated[i * 5] = templates[(i - 2) % templates.length].generate(
        i * 5,
        levels.last,
      );
      if (i % 3 == 0 || i < chapters - 10) p.chests[i] = i % 3 == 0 ? 2 : 1;
    }
  }
  p.chests.remove(current);
  p.prepare(templates, levels.last);
  final campaign = Campaign(_Store(), p);
  await t.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'BeVietnamPro',
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(size.width == 360 ? 1.3 : 1)),
        child: child!,
      ),
      home: Base(
        campaign: campaign,
        levels: levels,
        items: catalog,
        chapters: templates,
        clock: () => DateTime(2026, 12, 27),
      ),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('Chiến dịch'));
  await t.pumpAndSettle();
  return campaign;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadUiAssets);
  tearDownAll(ZArt.close);
  for (final size in const [Size(412, 915), Size(360, 640), Size(320, 568)]) {
    final width = size.width.toInt();
    Future<void> shot(String name) async {
      if (Platform.isLinux) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/linux/chests_${width}_$name.png'),
        );
      }
    }

    testWidgets('Rương sao $width · mở và chọn bài gần nhất', (t) async {
      final campaign = await openMap(t, size);
      final p = campaign.progress, store = campaign.storage as _Store;
      if (width < 400) {
        await Scrollable.ensureVisible(
          t.element(find.byType(ChapterChest)),
          alignment: .63,
        );
        await t.pumpAndSettle();
      }
      await shot('chapter');
      final amount = p.chestParts(17);
      expect(amount, greaterThan(0));
      await t.ensureVisible(find.byKey(const Key('chest-open')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('chest-open')));
      await t.tap(find.byKey(const Key('chest-open')));
      await t.pump();
      if (p.reduced) expect(find.text('${8200 + amount}'), findsOneWidget);
      await t.pumpAndSettle();
      expect(store.writes, 1);
      expect(Progress.decode(store.value).parts, 8200 + amount);
      expect(p.chests[17], 1);
      await t.ensureVisible(find.byKey(const Key('chapter-index')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('chapter-index')));
      await t.pumpAndSettle();
      await shot('index');
      await t.tap(find.text('Bài gần đủ sao nhất'));
      await t.pumpAndSettle();
      expect(find.text('Chuẩn bị · Bài 3'), findsOneWidget);
    });
    testWidgets('Ba chạm từ Chương 60 về Chương 5 · $width', (t) async {
      final campaign = await openMap(t, size, current: 60, chapters: 60);
      await t.tap(find.byKey(const Key('chapter-index')));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Tới Chương 1'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('chapter-5')));
      await t.pumpAndSettle();
      expect(campaign.progress.chapter, 5);
    });
  }
  testWidgets('200 chương dựng theo vùng nhìn và mở hết trong một lần ghi', (
    t,
  ) async {
    final campaign = await openMap(
      t,
      const Size(412, 915),
      current: 200,
      chapters: 200,
    );
    final p = campaign.progress;
    await t.tap(find.byKey(const Key('chapter-index')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chapter-200')), findsOneWidget);
    expect(find.byKey(const Key('chapter-5')), findsNothing);
    expect(
      find
          .descendant(
            of: find.byType(ChapterIndex),
            matching: find.byType(InkWell),
          )
          .evaluate()
          .length,
      lessThan(60),
    );
    final amount = p.readyChapters.fold(
      0,
      (total, c) => total + p.chestParts(c),
    );
    await t.tap(find.text('Mở ${p.readyChapters.length} rương'));
    await t.pumpAndSettle();
    final store = campaign.storage as _Store;
    expect(store.writes, 1);
    final back = Progress.decode(store.value);
    expect(back.readyChapters, isEmpty);
    expect(back.parts, 8200 + amount);
  });
  testWidgets('Chương 1–3 chưa có tấm rương', (t) async {
    await openMap(t, const Size(412, 915), current: 3, chapters: 3);
    expect(find.byType(ChapterChest), findsNothing);
  });
}
