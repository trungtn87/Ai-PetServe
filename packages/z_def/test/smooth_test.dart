import 'dart:io';
import 'dart:typed_data';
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
import 'package:z_def/ui/fx_kit.dart';

import 'helpers.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

const _board = Size(364, 700);

Game _field({bool reduced = false}) => Game(
  const Scenario(
    [
      [(tick: 90000, column: 1, type: RobotType.soldier)],
    ],
    10,
    {RobotType.soldier: 5},
  ),
  seed: 7,
  effects: true,
  progress: Progress()..reduced = reduced,
)..start();

Robot _put(
  Game g,
  int column,
  int row, {
  RobotType? type,
  int health = 9999999,
}) {
  final r = Robot(
    1000 + g.robots.length,
    type ?? RobotType.soldier,
    column,
    health: health,
  )..distance = row * units;
  g.robots.add(r);
  return r;
}

BoardPainter _paint(Game g, BoardFx? fx) => BoardPainter(
  g,
  null,
  TowerType.gun,
  const TextStyle(fontFamily: 'BeVietnamPro', fontSize: 12),
  fx: fx,
);

/// Ghi lại chỗ dán từng hình và chữ, đã tính mọi phép dời.
class _Spy implements Canvas {
  final _stack = <Matrix4>[];
  Matrix4 _now = Matrix4.identity();
  final images = <Rect>[], texts = <Rect>[];
  Rect _at(Rect r) => MatrixUtils.transformRect(_now, r);
  @override
  dynamic noSuchMethod(Invocation i) {
    final a = i.positionalArguments;
    switch (i.memberName) {
      case #save || #saveLayer:
        _stack.add(_now.clone());
      case #restore:
        _now = _stack.removeLast();
      case #translate:
        _now.translateByDouble(a[0] as double, a[1] as double, 0, 1);
      case #transform:
        _now.multiply(Matrix4.fromFloat64List(a[0] as Float64List));
      case #scale:
        final x = a[0] as double;
        _now.scaleByDouble(
          x,
          (a.length > 1 ? a[1] as double? : null) ?? x,
          1,
          1,
        );
      case #rotate:
        _now.rotateZ(a[0] as double);
      case #drawImageRect:
        images.add(_at(a[2] as Rect));
      case #drawParagraph:
        final p = a[0] as ui.Paragraph;
        texts.add(_at((a[1] as Offset) & Size(p.longestLine, p.height)));
      case #getSaveCount:
        return _stack.length + 1;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = File(
      '${packageRoot()}/../../assets/fonts/BeVietnamPro-Bold.ttf',
    ).readAsBytesSync();
    await (FontLoader(
      'BeVietnamPro',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
    await ZArt.open(bundle: _Art(), all: true);
  });
  tearDownAll(ZArt.close);

  test('Quái trượt đều giữa hai nhịp luật', () {
    final g = _field(), fx = BoardFx();
    _put(g, 4, 5, type: RobotType.runner);
    // Bàn có quái trừ bàn trống thì ra hình của con quái.
    double y(double pace) {
      fx.pace.value = pace;
      final spy = _Spy();
      _paint(g, fx).paint(spy, _board);
      return spy.images
          .where((r) => (r.center.dx - _board.width / 2).abs() < 30)
          .where((r) => r.center.dy > 200 && r.center.dy < 330)
          .where((r) => r.width < 80)
          .map((r) => r.bottom)
          .reduce((a, b) => a > b ? a : b);
    }

    fx.remember(g);
    g.step();
    final from = y(0), mid = y(.5), to = y(1);
    expect(to, greaterThan(from));
    expect(mid, closeTo((from + to) / 2, .01));
    // Nhịp kế bắt đầu đúng chỗ nhịp trước dừng, nên không giật.
    fx.remember(g);
    g.step();
    expect(y(0), closeTo(to, .01));
  });

  test('Quái bị dời xa hơn một ô thì tới thẳng chỗ mới', () {
    final g = _field(), fx = BoardFx();
    final r = _put(g, 2, 3);
    fx.remember(g);
    r.distance = 8 * units;
    fx.pace.value = .1;
    final a = _Spy(), b = _Spy();
    _paint(g, fx).paint(a, _board);
    fx.was.clear();
    _paint(g, fx).paint(b, _board);
    expect(a.images, b.images);
  });

  test('Vẽ dày hơn không đổi kết quả trận', () {
    Object run(bool smooth) {
      final g = _field(), fx = BoardFx();
      g.energy = 9999;
      for (final c in g.positions.take(5)) {
        g.build(c, TowerType.gun);
      }
      for (var i = 0; i < 7; i++) {
        _put(g, i + 1, 1 + i % 3, health: 60000);
      }
      for (var i = 0; i < 300; i++) {
        if (smooth) {
          fx.remember(g);
        }
        g.step();
        if (!smooth) continue;
        fx.observe(g);
        for (final pace in [.2, .7]) {
          fx.pace.value = pace;
          _paint(g, fx).paint(_Spy(), _board);
        }
      }
      return (
        g.tick,
        g.wall,
        g.energy,
        [for (final r in g.robots) (r.id, r.hp, r.distance, r.column)].join(),
      );
    }

    expect(run(true), run(false));
  });

  group('Số sát thương', () {
    List<Rect> numbers(Game g) {
      final all = _Spy(), none = _Spy();
      _paint(g, null).paint(all, _board);
      final kept = [...g.numbers];
      g.numbers.clear();
      _paint(g, null).paint(none, _board);
      g.numbers.addAll(kept);
      final rest = [...none.texts];
      return all.texts.where((t) => !rest.remove(t)).toList();
    }

    test('Nhiều nhất năm số lớn nhất, không đè nhau', () {
      final g = _field()..step();
      for (var i = 0; i < 24; i++) {
        final r = _put(g, 1 + i % 7, 2 + i ~/ 7);
        g.numbers.add(DamageLabel(r, g.tick, (1 + i) * 3000, 0));
      }
      final shown = numbers(g).toSet().toList();
      expect(shown.length, inInclusiveRange(3, 5));
      for (var i = 0; i < shown.length; i++) {
        for (var j = i + 1; j < shown.length; j++) {
          // Bỏ khoảng trống trên dưới của dòng chữ, chỉ so phần nhìn thấy.
          Rect seen(Rect r) => Rect.fromCenter(
            center: r.center,
            width: r.width,
            height: r.height * .7,
          );
          expect(seen(shown[i]).overlaps(seen(shown[j])), isFalse);
        }
      }
    });

    test('Một con trúng nhiều đòn chỉ hiện một số', () {
      final g = _field()..step();
      final r = _put(g, 4, 5);
      for (var i = 0; i < 6; i++) {
        g.numbers.add(DamageLabel(r, g.tick - i, 5000, 0));
      }
      expect(numbers(g).toSet(), hasLength(1));
    });
  });

  test('Giảm rung: đòn đánh đứng yên một hình', () {
    // Cùng một đòn vẽ ở hai lúc chỉ được khác độ mờ, không đổi hình.
    final g = _field(reduced: true);
    Shot shot(TowerType type, int tick) => (
      fusion: null,
      intensity: 1,
      tick: tick,
      from: 1,
      column: 4,
      x: 4,
      y: 6,
      radius: 1,
      type: type,
    );
    for (final type in [TowerType.gun, TowerType.coil, TowerType.ice]) {
      g.shots
        ..clear()
        ..add(shot(type, g.tick - 8));
      final a = _Spy(), b = _Spy();
      _paint(g, null).paint(a, _board);
      g.shots
        ..clear()
        ..add(shot(type, g.tick - 10));
      _paint(g, null).paint(b, _board);
      expect(a.images.length, b.images.length, reason: type.name);
    }
  });

  test('Máy vẽ chậm ba lượt liền thì tự bớt hiệu ứng', () {
    FrameMeter.watch();
    addTearDown(FrameMeter.leave);
    for (var i = 0; i < 180; i++) {
      FrameMeter.add(9);
    }
    expect(FrameMeter.lite, isFalse);
    expect(FrameMeter.reading.value!.$1, closeTo(9, .01));
    for (var i = 0; i < 180; i++) {
      FrameMeter.add(22);
    }
    expect(FrameMeter.lite, isTrue);
  });
}
