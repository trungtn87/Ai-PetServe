import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/command.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/command_view.dart';
import 'package:z_def/ui/play_screen.dart';

import 'helpers.dart';
import 'herds_art_test.dart' show board;
import 'ui_test.dart' show MemorySave, stage, tap;
import 'visual_fixture.dart';

Progress sample() {
  final p = Progress()
    ..chapter = 8
    ..parts = 4820;
  for (var n = 1; n <= 35; n++) {
    p.stars[n] = 3;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 7;
  }
  p.command
    ..earn(12 * 300 + 60 * 78 + 670)
    ..toggle(Doctrine.slayer)
    ..toggle(Doctrine.mechanic)
    ..applyPaint(TowerType.cannon, TowerPaint.frost);
  p.prepare(loadTemplates(), loadChapter().last);
  return p;
}

void main() {
  loadVisualFixture();
  for (final size in [const Size(412, 915), const Size(320, 568)]) {
    testWidgets('Chỉ huy · hai tab và đổi ngay ở Chuẩn bị · $size', (
      tester,
    ) async {
      phone(tester);
      tester.view.physicalSize = size;
      final small = size.width == 320;
      if (small) {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      final p = sample(), campaign = Campaign(MemorySave(), p);
      await tester.pumpWidget(
        testApp(
          Base(
            campaign: campaign,
            items: catalog,
            levels: loadChapter(),
            chapters: loadTemplates(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(p.command.unseen, true);
      await tester.tap(find.byKey(const Key('command')));
      await tester.pumpAndSettle();
      expect(p.command.unseen, false);
      expect(find.text('Chỉ huy cấp 13'), findsOneWidget);
      if (!small) await shot('command_doctrines');
      await tap(tester, 'Sơn tháp');
      await tester.pumpAndSettle();
      final cannon = find.byTooltip(TowerType.cannon.label);
      if (small) await tester.ensureVisible(cannon);
      await tester.tap(cannon);
      await tester.pumpAndSettle();
      if (!small) await shot('command_paints');
      final paint = find.text('Đồng cổ');
      await tester.ensureVisible(paint);
      await tester.tap(paint);
      await tester.pumpAndSettle();
      expect(p.command.paint(TowerType.cannon), TowerPaint.bronze);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, 'Chiến dịch');
      await stage(tester, 36);
      final picker = find.byKey(const Key('doctrine-picker'));
      await Scrollable.ensureVisible(tester.element(picker), alignment: .35);
      await tester.pumpAndSettle();
      if (!small) await shot('command_prepare');
      await tester.tap(picker);
      await tester.pumpAndSettle();
      for (final d in [Doctrine.slayer, Doctrine.elite]) {
        final tile = find.byKey(ValueKey('doctrine-${d.name}'));
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Xong'));
      await tap(tester, 'Xong');
      await tester.pumpAndSettle();
      expect(p.command.doctrines, {Doctrine.mechanic, Doctrine.elite});
      expect(find.text('Thợ máy · Ít mà tinh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Lên cấp sau trận, mở rồi trở lại không nhận hai lần', (
    tester,
  ) async {
    phone(tester);
    final p = Progress()..reduced = true;
    p.command.earn(300);
    await tester.pumpWidget(
      testApp(
        PlayScreen(
          campaign: Campaign(MemorySave(), p),
          scenario: const Scenario([[]], 10, {}),
          level: 1,
          loadout: Loadout.trial,
        ),
      ),
    );
    await tap(tester, 'Bắt đầu');
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen));
    state.advance(1000000);
    await tester.pumpAndSettle();
    expect(p.command.xp, 400);
    expect(find.textContaining('Đã mở · Học thuyết Diệt trùm'), findsOneWidget);
    await shot('command_result');
    await tester.tap(find.byKey(const Key('command-result')));
    await tester.pumpAndSettle();
    expect(find.byType(CommandView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(p.command.xp, 400);
  });

  testWidgets('Bốn tháp sơn không thêm lệnh vẽ', (tester) async {
    phone(tester);
    final p = sample();
    const team = [
      TowerType.gun,
      TowerType.cannon,
      TowerType.beam,
      TowerType.ice,
    ];
    for (final (i, t) in team.indexed) {
      p.command.applyPaint(t, TowerPaint.values[i]);
    }
    await tester.pumpWidget(
      testApp(
        PlayScreen(
          campaign: Campaign(MemorySave(), p),
          level: 36,
          scenario: const Scenario(
            [
              [(tick: 600, column: 3, type: RobotType.heavy)],
            ],
            10,
            {},
          ),
          loadout: Loadout(towers: team, skills: [Skill.strike, Skill.repair]),
        ),
      ),
    );
    final state = tester.state<PlayScreenState>(find.byType(PlayScreen)),
        g = state.game..energy = 2000;
    for (final (i, t) in team.indexed) {
      expect(g.build([2, 3, 5, 6][i], t), isTrue);
    }
    await tap(tester, 'Bắt đầu');
    state.advance(1000000);
    await tester.pump();
    await shot('command_board');
    int calls() {
      final canvas = TestRecordingCanvas();
      board(g).paint(canvas, const Size(364, 700));
      return canvas.invocations.length;
    }

    final painted = calls();
    for (final t in team) {
      g.progress.command.applyPaint(t, null);
    }
    expect(calls(), painted);
  });

  test('Ma trận sơn, alpha tháp mờ và tháp ghép', () async {
    final spec = await File(
      '${packageRoot()}/../../docs/owner/z-def-them-viec/cap-chi-huy/cau-lenh.md',
    ).readAsString();
    for (final color in TowerPaint.values) {
      final row = spec
          .split('\n')
          .singleWhere(
            (s) => s.startsWith('| ${color.level} | ${color.label} |'),
          );
      final rgb = row.split('`')[1].split(', ').map(double.parse).toList();
      expect(color.matrix, [
        ...rgb.take(3),
        0,
        0,
        ...rgb.skip(3).take(3),
        0,
        0,
        ...rgb.skip(6),
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]);
    }
    final canvas = TestRecordingCanvas(), f = Fusion.values.first;
    drawTower(
      canvas,
      Offset.zero,
      48,
      f.base,
      fusion: f,
      ghost: true,
      coating: TowerPaint.frost,
    );
    final call = canvas.invocations.singleWhere(
      (c) => c.invocation.memberName == #drawImageRect,
    );
    final paint = call.invocation.positionalArguments.last as Paint;
    expect(paint.color.a, closeTo(.5, .01));
    expect(paint.colorFilter, ColorFilter.matrix(TowerPaint.frost.matrix));
  });
}
