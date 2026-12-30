import 'dart:io';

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

class _Files extends CachingAssetBundle {
  _Files([this.missing = const {}]);
  final Set<String> missing;
  @override
  Future<ByteData> load(String key) async {
    if (missing.any((m) => key.endsWith('/$m.webp'))) {
      throw FlutterError('thiếu $key');
    }
    return ByteData.sublistView(
      File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
    );
  }
}

Game _game({
  int level = 1,
  Progress? progress,
  Loadout? loadout,
  List<Spawn> wave = const [],
  bool boss = false,
}) => Game(
  Scenario([wave], 10, const {}, boss: boss),
  level: level,
  seed: 3,
  effects: true,
  progress: progress,
  loadout: loadout ?? Loadout.trial,
);

Widget _board(Game g, [BoardFx? fx]) => MaterialApp(
  home: CustomPaint(
    size: const Size(350, 700),
    painter: BoardPainter(g, null, TowerType.gun, const TextStyle(), fx: fx),
  ),
);

void main() {
  test('Khu theo chương đúng phiếu, hai chương liền nhau từ 12 luôn khác', () {
    expect(
      [for (var c = 1; c <= 11; c++) Zone.of(c).name],
      [
        for (var i = 0; i < 3; i++) 'factory',
        for (var i = 0; i < 2; i++) 'cold',
        for (var i = 0; i < 2; i++) 'toxic',
        for (var i = 0; i < 3; i++) 'forge',
        'hive',
      ],
    );
    for (var c = 12; c < 200; c++) {
      expect(Zone.of(c), isNot(Zone.of(c - 1)), reason: 'Chương $c');
    }
    expect({for (var c = 12; c < 17; c++) Zone.of(c)}, Zone.values.toSet());
  });

  test('Hình tháp đổi đúng ở cấp 4, 7, 10', () {
    expect(
      [for (var l = 1; l <= 10; l++) towerTier(l)],
      [0, 0, 0, 1, 1, 1, 2, 2, 2, 3],
    );
  });

  test('Trận chỉ gọi tranh của khu, quái trong bài và tháp mang theo', () {
    final p = Progress()
      ..towers[TowerType.gun] = 7
      ..towers[TowerType.cannon] = 2;
    final g = _game(
      progress: p,
      level: 16,
      loadout: Loadout(
        towers: [TowerType.gun, TowerType.cannon],
        skills: const [],
      ),
      wave: [(tick: 0, column: 1, type: RobotType.nest)],
    );
    expect(sheetsFor(g), {
      'board_cold',
      'mob_nest',
      'mob_larva',
      'mob_soldier',
      'mob_heavy',
      'tower_gun',
      'turret_mount',
      'turret_gun',
      'turret_cannon',
    });
  });

  testWidgets('Vào trận nạp tấm cần, rời trận trả bộ nhớ', (tester) async {
    addTearDown(ZArt.close);
    final first = Object(), second = Object();
    await tester.runAsync(() async {
      await ZArt.open(bundle: _Files());
      final art = ZArt.current.value!;
      Future<void> settle() async {
        while (art.busy) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      expect(art.loaded(ZArt.base), isTrue);
      expect(art.loaded('mob_soldier'), isFalse);
      ZArt.focus(first, {'board_cold', 'mob_soldier'});
      expect(art.busy, isTrue);
      await settle();
      expect(art.loaded('board_cold'), isTrue);
      // Trận mới mở trước khi trận cũ đóng: giữ tấm của trận mới.
      ZArt.focus(second, {'board_hive', 'mob_soldier'});
      await settle();
      ZArt.release(first);
      expect(art.loaded('board_cold'), isFalse);
      expect(art.loaded('board_hive'), isTrue);
      expect(art.loaded('mob_soldier'), isTrue);
      ZArt.release(second);
      expect(art.loaded('board_hive'), isFalse);
      expect(art.loaded('mob_soldier'), isFalse);
      expect(art.loaded(ZArt.base), isTrue);
    });
  });

  testWidgets('Thiếu tranh tháp cấp cao, sàn khu hay loài quái vẫn vẽ được', (
    tester,
  ) async {
    addTearDown(ZArt.close);
    final log = debugPrint;
    debugPrint = (_, {wrapWidth}) {};
    addTearDown(() => debugPrint = log);
    final g = _game(level: 16, progress: Progress()..towers[TowerType.gun] = 10)
      ..energy = 900;
    g.build(2, TowerType.gun);
    g.start();
    g.robots.add(Robot(100, RobotType.soldier, 3)..distance = 6 * units);
    await tester.runAsync(() async {
      await ZArt.open(
        bundle: _Files({'tower_gun', 'board_cold', 'mob_soldier'}),
      );
      ZArt.focus(g, sheetsFor(g));
      while (ZArt.current.value!.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    addTearDown(() => ZArt.release(g));
    expect(ZArt.current.value!.failed('board_cold'), isTrue);
    await tester.pumpWidget(_board(g));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Sàn nhà máy thay cho sàn hỏng.
    expect(ZArt.current.value!.loaded('board'), isTrue);
    debugPrint = log;
  });

  test('Ghi đúng lúc quái đào đất ngoi lên và ấu thể hóa quái lớn', () {
    final g = _game()..start();
    final digger = Robot(100, RobotType.digger, 3)..distance = 5 * units;
    final larva = Robot(101, RobotType.larva, 5)
      ..distance = 2 * units
      ..age = 8 * hz - 3;
    g.robots.addAll([digger, larva]);
    final fx = BoardFx()..observe(g);
    expect(digger.submerged, isTrue);
    expect(fx.emerged, isEmpty);
    for (var i = 0; i < 40 * hz && fx.emerged.isEmpty; i++) {
      g.step();
      fx.observe(g);
      if (g.over) break;
    }
    expect(fx.emerged.keys, contains(100));
    expect(larva.type, isNot(RobotType.larva));
  });

  test('Đột phá cấp 10 của mỗi tháp có đúng hai nhánh để phân biệt dấu', () {
    for (final t in TowerType.values) {
      expect(Apex.of(t), hasLength(2));
    }
  });
}
