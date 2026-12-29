import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/board_fx.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

const _board = Size(364, 700);
final _cell = _board.width / columns, _tall = _board.height / wallRow;

class _Sheets implements Canvas {
  final used = <ui.Image>[];
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #drawImageRect) {
      used.add(i.positionalArguments.first as ui.Image);
    }
    return i.memberName == #getSaveCount ? 1 : null;
  }
}

/// Bài đầu tiên của khu [zone] có đúng số chương.
int _level(Zone zone) {
  var n = 1;
  while (Zone.of(chapterOf(n)) != zone) {
    n += 5;
  }
  return n;
}

Game _game(Zone zone, {LaneMap? lanes, MapLayout? layout, bool still = false}) {
  final s = Scenario(
    const [
      [(tick: 90000, column: 1, type: RobotType.soldier)],
    ],
    10,
    const {},
    lanes: lanes,
    layout: layout ?? MapLayout.straight,
  );
  return Game(
    s,
    seed: 3,
    level: _level(zone),
    effects: true,
    progress: Progress()..reduced = still,
  )..start();
}

BoardPainter _paint(Game g, [BoardFx? fx]) => BoardPainter(
  g,
  null,
  TowerType.gun,
  const TextStyle(fontFamily: 'BeVietnamPro'),
  fx: fx,
);

Future<ByteData> _pixels(Game g, [BoardFx? fx]) async {
  final rec = ui.PictureRecorder();
  _paint(g, fx).paint(Canvas(rec), _board);
  final image = await rec.endRecording().toImage(364, 700);
  final data = (await image.toByteData())!;
  image.dispose();
  return data;
}

/// Độ sáng trung bình của các ô thỏa [pick], bỏ mép ô.
double _light(ByteData data, bool Function(int c, int r) pick) {
  var sum = 0.0, n = 0;
  for (var r = 2; r < wallRow; r++) {
    for (var c = 1; c <= columns; c++) {
      if (!pick(c, r)) continue;
      for (var y = 6; y < _tall - 6; y += 3) {
        for (var x = 6; x < _cell - 6; x += 3) {
          final at =
              (((r - 1) * _tall + y).floor() * 364 +
                  ((c - 1) * _cell + x).floor()) *
              4;
          sum +=
              data.getUint8(at) * .3 +
              data.getUint8(at + 1) * .59 +
              data.getUint8(at + 2) * .11;
          n++;
        }
      }
    }
  }
  return sum / n;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));
  tearDownAll(ZArt.close);

  for (final zone in Zone.values) {
    test('${zone.label}: đường sáng hơn boong ở mọi kiểu bản đồ', () async {
      final seen = <LaneKind>{};
      for (final chapter in loadTemplates(paths: true)) {
        for (var n = 1; n <= 40; n++) {
          final lanes = chapter.generate(n, loadChapter().last).lanes;
          if (lanes == null || !seen.add(lanes.kind)) continue;
          final g = _game(zone, lanes: lanes);
          expect(sheetsFor(g), contains(zone.yard));
          final data = await _pixels(g);
          final road = _light(data, (c, r) => !lanes.rock(c, r));
          final slots = g.positions.toSet();
          final deck = _light(
            data,
            (c, r) => lanes.rock(c, r) && !slots.contains(slotAt(c, r)),
          );
          expect(
            road,
            greaterThan(deck * 1.08),
            reason: '${zone.name} ${lanes.kind.name} $road $deck',
          );
        }
      }
      expect(seen, hasLength(LaneKind.values.length));
      for (final layout in MapLayout.values) {
        final g = _game(zone, layout: layout);
        final has = List.generate(
          columns * (wallRow - 1),
          (i) => layout.rock(i % columns + 1, i ~/ columns + 1),
        ).contains(true);
        expect(sheetsFor(g).contains(zone.yard), has, reason: layout.name);
      }
    });
  }

  test('Boong vẽ lại y hệt và chừa trống ô tháp', () async {
    final lanes = [
      for (final t in loadTemplates(paths: true))
        for (var n = 1; n <= 40; n++) t.generate(n, loadChapter().last).lanes,
    ].nonNulls.first;
    final a = await _pixels(_game(Zone.cold, lanes: lanes));
    await _pixels(_game(Zone.forge, lanes: lanes));
    final b = await _pixels(_game(Zone.cold, lanes: lanes));
    expect(a.buffer.asUint8List(), b.buffer.asUint8List());
  });

  group('Dáng', () {
    ({Game g, BoardFx fx, void Function(int) go}) field({bool still = false}) {
      final g = _game(Zone.factory, still: still)..energy = 9999;
      final fx = BoardFx();
      return (
        g: g,
        fx: fx,
        go: (n) {
          for (var i = 0; i < n; i++) {
            fx.remember(g);
            g.step();
            fx.observe(g);
          }
        },
      );
    }

    test('Tháp nghiêng về phía mục tiêu, hết quái thì đứng thẳng', () {
      final f = field();
      final slot = f.g.positions.first;
      expect(f.g.build(slot, TowerType.gun), isTrue);
      final right = slotColumn(slot) < 4;
      final r = Robot(
        500,
        RobotType.heavy,
        slotColumn(slot) + (right ? 1 : -1),
        health: 9999999,
      )..distance = 10 * units;
      f.g.robots.add(r);
      f.go(60);
      final lean = f.fx.aim[slot]!;
      expect(lean.sign, right ? 1 : -1);
      expect(lean.abs(), inInclusiveRange(.03, BoardFx.aimMost));
      expect(f.fx.right.contains(slot), right);
      f.g.robots.clear();
      f.go(8 * hz);
      expect(f.fx.aim[slot]!.abs(), lessThan(.02));
    });

    test('Quái đi thẳng thì đứng thẳng, rẽ ngang thì nghiêng theo', () {
      final f = field();
      final r = Robot(500, RobotType.soldier, 4, health: 9999)
        ..distance = 3 * units;
      f.g.robots.add(r);
      f.go(20);
      expect(f.fx.tilt[500]!.abs(), lessThan(.01));
      r
        ..shiftFrom = 4
        ..shiftTick = f.g.tick
        ..column = 5;
      f.go(10);
      expect(f.fx.tilt[500], greaterThan(.03));
      f.go(3 * hz);
      expect(f.fx.tilt[500]!.abs(), lessThan(.01));
    });

    test('Giảm rung thì không có xác ngã', () {
      for (final still in [false, true]) {
        final f = field(still: still);
        final r = Robot(500, RobotType.heavy, 4, health: 50)
          ..distance = 5 * units;
        f.g.robots.add(r);
        f.go(3);
        f.g.hurt(r, 9999);
        f.go(12);
        expect(f.fx.deaths, hasLength(1));
        final spy = _Sheets();
        _paint(f.g, f.fx).paint(spy, _board);
        final heavy = ZArt.current.value!.picture('mob_heavy');
        expect(f.g.robots, isEmpty);
        expect(spy.used.where((i) => i == heavy).length, still ? 0 : 1);
      }
    });
  });
}
