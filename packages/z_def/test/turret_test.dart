import 'dart:io';
import 'dart:math' as math;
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

const _guns = [
  TowerType.gun,
  TowerType.cannon,
  TowerType.mortar,
  TowerType.beam,
  TowerType.spore,
  TowerType.vine,
  TowerType.antiAir,
];
const _fused = [
  Fusion.snow,
  Fusion.twister,
  Fusion.fireMine,
  Fusion.thornPoison,
  Fusion.light,
];

typedef _Field = ({Game g, BoardFx fx, void Function(int) go});

_Field _field({TowerType type = TowerType.gun, bool still = false}) {
  final g = Game(
    const Scenario(
      [
        [(tick: 90000, column: 1, type: RobotType.soldier)],
      ],
      10,
      {},
    ),
    seed: 3,
    level: 1,
    effects: true,
    progress: Progress()..reduced = still,
    loadout: Loadout(towers: [type], skills: const []),
  )..start();
  g.energy = 9999;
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

Robot _foe(int column, int row) =>
    Robot(500 + column, RobotType.heavy, column, health: 99999999)
      ..distance = row * units;

/// Góc trên màn của vectơ [d]: 0 là thẳng lên, dương là sang phải.
double _angle(Offset d) => math.atan2(d.dx, -d.dy);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));
  tearDownAll(ZArt.close);

  test('Đủ chín góc cho mọi cấp của tháp có nòng và tháp ghép có nòng', () {
    final art = ZArt.current.value!;
    for (var i = 0; i < 9; i++) {
      for (final t in _guns) {
        for (var level = 0; level < 4; level++) {
          expect(art.ready('turret_${t.name}${level}_$i'), isTrue);
          expect(art.ready('turret_mount_$level'), isTrue);
        }
      }
      for (final f in _fused) {
        expect(art.ready('turret_${f.name}_$i'), isTrue);
      }
    }
    for (final t in TowerType.values) {
      expect(Turret.turns(t, null), _guns.contains(t), reason: t.name);
    }
    for (final f in Fusion.values) {
      expect(Turret.turns(f.base, f), _fused.contains(f), reason: f.name);
    }
  });

  for (final type in _guns) {
    // Quạt gió chỉ thổi quái bay, súng năng lượng bắn dọc cột của mình.
    if (type == TowerType.antiAir || type == TowerType.beam) continue;
    final near = type == TowerType.mortar ? wallRow - 6 : 3;
    test('${type.name}: nòng quay về phía quái ở cả hai bên', () {
      for (final column in [2, 4]) {
        final f = _field(type: type);
        final slot = f.g.positions.firstWhere((s) => slotColumn(s) == 3);
        expect(f.g.build(slot, type), isTrue);
        f.g.robots.add(_foe(column, wallRow - near));
        f.go(5 * hz);
        final yaw = f.fx.yaw[slot]!;
        expect(yaw.sign, column < 3 ? -1 : 1);
        final target = Turret.toward(
          (column - slotColumn(slot)).toDouble(),
          -(slotRow(slot) - f.g.robots.first.y),
        );
        expect(yaw, closeTo(target, .3), reason: '$column');
        final tip = Turret.muzzle(type, null, yaw, 52)!;
        expect(tip.dx.sign, column < 3 ? -1 : 1);
        expect(tip.dy, lessThan(0));
      }
    });
  }

  test('Nòng quay theo đường gần nhất, kể cả khi quái ở sau lưng', () {
    expect(Turret.toward(0, 1).abs(), closeTo(math.pi, .001));
    expect(Turret.toward(-1, 1), lessThan(-math.pi / 2));
    // Từ chếch xuống trái sang chếch xuống phải thì đi qua phía dưới.
    expect(Turret.swing(-3, 3, .5).abs(), closeTo(math.pi, .001));
    expect(Turret.swing(-3, 3, 1), closeTo(3, .001));
    expect(Turret.swing(.2, -.4, .5), closeTo(-.1, .001));
  });

  test('Đầu nòng nằm trên đường từ bệ tới quái', () {
    for (final (dx, dy) in [
      (-3.0, -2.0),
      (-1.0, -6.0),
      (2.0, -3.0),
      (1.0, 2.0),
    ]) {
      final yaw = Turret.toward(dx, dy);
      final way =
          Turret.muzzle(TowerType.gun, null, yaw, 52)! -
          Turret.muzzle(TowerType.antiAir, null, yaw, 52)!;
      expect(_angle(way), closeTo(_angle(Offset(dx, dy)), .02));
    }
  });

  test('Hết quái thì nòng từ từ về giữa, ô trống thì quên hướng', () {
    final f = _field();
    final slot = f.g.positions.first;
    f.g
      ..build(slot, TowerType.gun)
      ..robots.add(
        _foe(slotColumn(slot) + (slotColumn(slot) < 4 ? 1 : -1), wallRow - 3),
      );
    f.go(3 * hz);
    final yaw = f.fx.yaw[slot]!.abs();
    expect(yaw, greaterThan(.1));
    f.g.robots.clear();
    f.go(hz);
    expect(f.fx.yaw[slot]!.abs(), greaterThan(yaw * .5));
    f.go(12 * hz);
    expect(f.fx.yaw[slot]!.abs(), lessThan(.02));
    f.g.sell(slot);
    f.go(1);
    expect(f.fx.yaw.containsKey(slot), isFalse);
  });

  test('Trận nạp đúng tấm đầu súng của đội tháp', () {
    final f = _field(type: TowerType.cannon);
    final sheets = sheetsFor(f.g);
    expect(sheets, containsAll(['turret_cannon', Turret.mount]));
    expect(sheets, isNot(contains('turret_gun')));
    expect(
      sheetsFor(_field(type: TowerType.coil).g),
      isNot(contains(Turret.mount)),
    );
  });

  test('Bảy súng bốn cấp và năm súng ghép ở nhiều hướng', () async {
    const cell = 52.0, w = 74.0, h = 92.0;
    const turns = [-2.9, -2.1, -1.4, -.7, 0.0, .3, 1.8];
    final rows = [
      for (final t in _guns)
        for (final level in [0, 1, 2, 3]) (t, level, null as Fusion?),
      for (final f in _fused) (f.base, 0, f),
    ];
    const across = 3;
    final deep = (rows.length / across).ceil();
    final size = Size(w * turns.length * across, h * deep);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xff3a4a5e));
    for (final (i, (type, level, fusion)) in rows.indexed) {
      for (final (k, yaw) in turns.indexed) {
        drawTower(
          canvas,
          Offset((i ~/ deep * turns.length + k + .5) * w, (i % deep + .68) * h),
          cell,
          type,
          tier: level,
          fusion: fusion,
          yaw: yaw,
        );
      }
    }
    final image = await rec.endRecording().toImage(
      size.width.round(),
      size.height.round(),
    );
    await expectLater(image, matchesGoldenFile('goldens/linux/turrets.png'));
  }, skip: !Platform.isLinux);
}
