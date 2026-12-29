import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/boss_look.dart';
import 'package:z_def/ui/mech_painter.dart';
import 'package:z_def/ui/tree.dart';

import 'visual_fixture.dart';

/// Ghi tên khung mà nơi gọi muốn vẽ.
class _Names implements ZArt {
  final drawn = <String>[];
  @override
  bool draw(
    Canvas canvas,
    String name,
    Offset center,
    double width, {
    Paint? paint,
  }) {
    drawn.add(name);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  loadVisualFixture();

  group('Bộ lọc của Cây tiến hóa', () {
    Future<Progress> tree(WidgetTester t, {int parts = 200}) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final p = Progress()
        ..parts = parts
        ..towers[TowerType.gun] = 6
        ..ammo[TowerType.gun] = 3;
      for (var i = 1; i <= 20; i++) {
        p.stars[i] = 3;
      }
      p.chapter = p.unlockedChapter;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: Scaffold(
            body: EvolutionTree(progress: p, items: catalog, onChanged: () {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      return p;
    }

    Future<void> filter(WidgetTester t, String name) async {
      await t.tap(find.byKey(ValueKey('tree-filter-$name')));
      await t.pumpAndSettle();
    }

    TabController tabs(WidgetTester t) =>
        t.widget<TabBar>(find.byType(TabBar)).controller!;

    testWidgets('Nâng tới hết linh kiện vẫn ở nguyên nhánh đang xem', (
      t,
    ) async {
      final p = await tree(t);
      await filter(t, 'ready');
      final before = tabs(t), count = before.length;
      expect(before.index, 0);
      final others = {
        for (final tower in TowerType.values)
          if (tower != TowerType.gun) tower: p.level(tower),
      };
      // Bấm Nâng liên tục đúng một chỗ, như lúc bấm nhanh tay.
      final spot = t.getCenter(find.textContaining('Nâng').last);
      for (var i = 0; i < 6; i++) {
        await t.tapAt(spot);
        await t.pumpAndSettle();
      }
      expect(p.parts, lessThan(200));
      expect(tabs(t), same(before));
      expect(tabs(t).length, count);
      expect(tabs(t).index, 0);
      for (final e in others.entries) {
        expect(p.level(e.key), e.value, reason: e.key.label);
      }
      // Bấm lọc lại thì danh sách mới được tính lại.
      p.parts = 0;
      await filter(t, 'ready');
      expect(find.byType(TabBar), findsNothing);
      await filter(t, 'all');
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('Đổi bộ lọc giữ nhánh đang xem nếu còn trong danh sách', (
      t,
    ) async {
      await tree(t, parts: 0);
      final last = tabs(t).length - 1;
      tabs(t).index = last;
      await t.pumpAndSettle();
      await filter(t, 'owned');
      expect(tabs(t).index, tabs(t).length - 1);
      await filter(t, 'all');
      expect(tabs(t).index, last);
    });
  });

  test('Mắt chúa đã tách thì không còn khung nào có mắt nhỏ', () {
    final canvas = Canvas(ui.PictureRecorder());
    Set<String> frames({required bool shut, required bool split}) {
      final art = _Names();
      for (var beat = 0; beat < 24; beat++) {
        BossKind.eye.paint(
          canvas,
          art,
          Offset.zero,
          100,
          beat: beat,
          shut: shut,
          split: split,
        );
      }
      return {for (final n in art.drawn) n.split('_').first};
    }

    expect(frames(shut: false, split: false), {'eyestalk'});
    expect(frames(shut: true, split: false), {'eyeshut'});
    expect(frames(shut: false, split: true), {'eye'});
    expect(frames(shut: true, split: true), {'eyesolo'});
  });

  test('Mọi khung trùm có trong mục lục', () {
    final art = ZArt.current.value!, seen = _Names();
    final canvas = Canvas(ui.PictureRecorder());
    for (final kind in BossKind.values) {
      for (var beat = 0; beat < 24; beat++) {
        for (var bits = 0; bits < 64; bits++) {
          bool on(int i) => bits >> i & 1 == 1;
          kind.paint(
            canvas,
            seen,
            Offset.zero,
            100,
            beat: beat,
            mad: on(0),
            exposed: on(1),
            shut: on(2),
            split: on(3),
            left: on(4),
            right: on(5),
            roar: beat / 24,
          );
        }
      }
    }
    for (final name in seen.drawn.toSet()) {
      expect(art.has(name), isTrue, reason: name);
    }
  });

  test('Tên món trên cổng vẽ sau quái và đạn của mình', () {
    final run = PilotRun(floor: 1, level: 1, seed: 3);
    while (run.gates.isEmpty) {
      run.step();
    }
    expect(mechSheets(1), contains('chief_factory'));
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
    final log = TestRecordingCanvas();
    MechPainter(run, labels, still: true).paint(log, const Size(412, 915));
    final calls = [for (final c in log.invocations) c.invocation.memberName];
    final words = calls.indexOf(#drawParagraph);
    final sprites = [
      for (var i = 0; i < words; i++)
        if (calls[i] == #drawImageRect) i,
    ];
    // Sàn, bóng và mọi con quái đã nằm dưới chữ đầu tiên của cổng.
    expect(sprites.length, greaterThan(run.prey.length));
  });
}
