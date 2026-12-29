import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/board_fx.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/boss_intro.dart';
import 'package:z_def/ui/boss_look.dart';
import 'package:z_def/ui/play_screen.dart';

import 'boss_acts_test.dart' show encounter;
import 'helpers.dart';
import 'ui_test.dart' show MemorySave;
import 'visual_fixture.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

/// Ghi lại thứ tự và bề rộng từng hình được vẽ.
class _Order extends Fake implements Canvas {
  final List<double> widths = [];
  int layers = 0;
  @override
  void saveLayer(Rect? bounds, Paint paint) => layers++;
  @override
  int getSaveCount() => 1;
  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) =>
      widths.add(dst.longestSide);
  @override
  void noSuchMethod(Invocation invocation) {}
}

const _board = Size(364, 700);

BoardPainter _paint(Game g, BoardFx? fx) => BoardPainter(
  g,
  null,
  TowerType.gun,
  const TextStyle(fontFamily: 'BeVietnamPro'),
  fx: fx,
);

Robot _small(Game g, int column, int row) {
  final r = Robot(900 + g.robots.length, RobotType.soldier, column, health: 999)
    ..distance = row * units;
  g.robots.add(r);
  return r;
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  for (var zone = 0; zone < 5; zone++) {
    test('Khu $zone: trùm to gấp rưỡi, vẽ trước quái nhỏ', () {
      final g = encounter(zone)..step();
      final m = g.mother!;
      m.core.distance = 5 * units;
      m.phase = BossPhase.exposed;
      _small(g, 4, 5);
      final canvas = _Order();
      _paint(g, null).paint(canvas, _board);
      // Hình lớn nhất trên sân là trùm, quái nhỏ cùng ô vẽ sau nên đè lên.
      final cell = _board.width / columns;
      final boss = canvas.widths.lastIndexWhere((w) => w > cell * 3);
      expect(boss, isNonNegative);
      expect(canvas.widths.skip(boss + 1).any((w) => w > cell * .7), isTrue);
      // Vùng trúng đòn vẫn là một cột giữa và hai cụm hai bên.
      expect(m.core.column, 4);
      expect({for (final p in m.pods) p.column}.difference({3, 5}), isEmpty);
    });
  }

  test('Vết nứt theo hồi: lành, một lớp, hai lớp', () async {
    Future<int> dark(int cracks) async {
      final rec = ui.PictureRecorder();
      BossKind.giant.paint(
        Canvas(rec),
        ZArt.current.value!,
        const Offset(100, 100),
        190,
        beat: 0,
        cracks: cracks,
      );
      final image = await rec.endRecording().toImage(200, 200);
      final data = (await image.toByteData())!;
      image.dispose();
      var solid = 0, sum = 0;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i + 3) > 250) solid++;
        sum = (sum * 31 + data.getUint32(i)) & 0x3fffffff;
      }
      _solid[cracks] = solid;
      return sum;
    }

    final looks = {for (var i = 0; i < 3; i++) await dark(i)};
    expect(looks, hasLength(3));
    // Vết nứt không lem ra ngoài thân.
    expect(_solid[1]! - _solid[0]!, inInclusiveRange(-60, 60));
    expect(_solid[2]! - _solid[0]!, inInclusiveRange(-60, 60));
  });

  test('Trùm gục: cảnh nổ có đầu có cuối, không đổi kết quả trận', () {
    Object run(bool painted) {
      final g = encounter(2)..step();
      final fx = BoardFx();
      final m = g.mother!;
      for (var i = 0; i < 9 && m.core.hp > 0; i++) {
        m.stagger = 0;
        g.hurt(m.core, 9999999);
        g.step();
        if (painted) fx.observe(g);
      }
      expect(m.core.hp, lessThanOrEqualTo(0));
      if (painted) {
        final at = fx.fellAt!;
        for (var i = 0; i <= BoardFx.fallTicks + 2; i++) {
          _paint(g, fx).paint(_Order(), _board);
          fx.after++;
          fx.observe(g);
        }
        expect(fx.fellAt, at);
      }
      return (g.phase, g.tick, g.wall, g.energy, m.core.hp);
    }

    expect(run(true), run(false));
  });

  test('160 quái quanh trùm hồi 3 vẫn trong mức lệnh vẽ', () {
    final g = encounter(0)..step();
    final m = g.mother!, fx = BoardFx();
    m.core.distance = 5 * units;
    m.act = 3;
    for (var i = 0; i < 160; i++) {
      _small(g, 1 + i % 7, 1 + i % 10);
    }
    fx.observe(g);
    final canvas = TestRecordingCanvas();
    _paint(g, fx).paint(canvas, _board);
    expect(canvas.invocations.length, lessThanOrEqualTo(900));
  });

  for (final reduced in [false, true]) {
    testWidgets('Hạ trùm xong chạm là qua · giảm rung $reduced', (
      tester,
    ) async {
      phone(tester);
      final p = Progress()..reduced = reduced;
      await tester.pumpWidget(
        testApp(
          PlayScreen(
            campaign: Campaign(MemorySave(), p),
            scenario: Scenario(
              const [
                [(tick: 1, column: 2, type: RobotType.soldier)],
              ],
              10,
              const {},
              boss: true,
              bossKind: BossKind.giant,
            ),
            level: 1,
            loadout: Loadout.trial,
          ),
        ),
      );
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      play.game.start();
      play.advance(1000);
      await tester.pump();
      expect(find.byKey(const Key('boss-intro')), findsOneWidget);
      play.advance(BossIntro.length);
      final g = play.game;
      for (var i = 0; i < 400 && !g.over; i++) {
        for (final r in [...g.robots]) {
          g.hurt(r, 9999999);
        }
        play.advance(1000000 ~/ hz);
      }
      expect(g.phase, Phase.won);
      await tester.pump();
      final scene = find.byKey(const Key('boss-finale'));
      if (reduced) {
        expect(scene, findsNothing);
        return;
      }
      expect(scene, findsOneWidget);
      await tester.tap(scene);
      await tester.pump();
      expect(scene, findsNothing);
    });
  }
}

final _solid = <int, int>{};
