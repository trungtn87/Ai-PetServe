import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';

import 'helpers.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

class _Save implements ZDefStorage {
  _Save([this.value]);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async => value = save;
  @override
  Future<void> deleteSave() async => value = null;
}

/// Đang ở Chương [chapter], tháp kịch cấp và đã chọn đỉnh.
Progress _at(int chapter) {
  final p = Progress();
  for (var i = 1; i <= (chapter - 1) * 5; i++) {
    p.stars[i] = 2;
  }
  p.chapter = chapter;
  for (final t in TowerType.values) {
    if (!p.owns(t)) continue;
    p.towers[t] = 10;
    p.ammo[t] = 5;
    p.apex[t] = Apex.of(t).first;
  }
  return p;
}

Game _field(Fusion f, {List<TowerType> extra = const []}) {
  final g = Game(
    const Scenario(
      [
        [(tick: 9000 * hz, column: 1, type: RobotType.soldier)],
      ],
      10,
      {},
    ),
    seed: 5,
    level: 106,
    effects: true,
    progress: _at(24)..recipes.add(f),
    loadout: Loadout(towers: extra, skills: const [], fusion: f),
  )..energy = 5000;
  return g;
}

Robot _put(Game g, RobotType type, int column, double row, [int hp = 100000]) {
  final r = Robot(1000 + g.robots.length, type, column, health: hp)
    ..distance = ((row - 1) * units).round()
    ..frozen = 100000;
  g.robots.add(r);
  return r;
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  group('Ghép bằng lõi', () {
    test('Mở từ Chương 12, tốn 3 lõi và 1500 linh kiện, không tốn ngọc', () {
      final early = _at(11)..parts = 9000;
      expect(early.learn(Fusion.lava), isFalse);
      final p = _at(12)..parts = 1500;
      p.gems.add(Gem(GemKind.speed, BigInt.two));
      final before = p.coresEarned(BossKind.queen);
      expect(p.canLearn(Fusion.lava), isTrue);
      expect(p.learn(Fusion.lava), isTrue);
      expect((p.parts, p.gems.length), (0, 1));
      expect(p.cores(BossKind.queen), before - 3);
      final again = Progress.decode(p.encode());
      expect(again.encode(), p.encode());
      expect(again.recipes, {Fusion.lava});
    });

    test('Dùng loại dư trước, chừa lõi còn cần để mở máy', () {
      final p = _at(12);
      p.hangar.floor = 6;
      // Mười một lõi từ chiến dịch và năm tầng đầu.
      p.spentCores[BossKind.queen] = p.coresEarned(BossKind.queen) - 2;
      expect([for (final b in BossKind.values) p.cores(b)], [2, 1, 1, 1]);
      final bill = p.coreBill;
      expect(bill[BossKind.queen], 2);
      expect(bill.values.reduce((a, b) => a + b), 3);
      // Đã mở máy bằng một loại thì lấy lõi loại còn dư đó trước.
      p.hangar
        ..floor = 11
        ..opened.add(Rig.fire);
      p.spentCores[BossKind.hound] = 1;
      p.spentCores[BossKind.queen] = p.coresEarned(BossKind.queen) - 2;
      expect(p.coreBill.keys, contains(BossKind.queen));
      p.spentCores.addAll({
        for (final b in BossKind.values) b: p.coresEarned(b),
      });
      expect(p.coreBill, isEmpty);
    });

    test('Bản lưu 2.19.0 và cách ghép học bằng ngọc còn nguyên', () async {
      final old = jsonDecode(
        (_at(24)..recipes.add(Fusion.snow)).encode(),
      ) as Map<String, dynamic>..['schema'] = 7;
      final save = _Save(jsonEncode(old));
      final c = await Campaign.open(save);
      expect(c.corrupt, isFalse);
      expect(c.progress.recipes, {Fusion.snow});
      final after = jsonDecode(save.value!) as Map<String, dynamic>;
      expect(after.remove('schema'), 10);
      expect(after, old..remove('schema'));
    });
  });

  group('Ba cách ghép mới', () {
    test('Mắt sấm giật con khỏe nhất, Cột điện nảy thêm vào con bị soi', () {
      int hits({required bool eye}) {
        final g = _field(Fusion.stormEye, extra: [TowerType.coil]);
        if (eye) expect(g.buildFusion(3), isTrue);
        expect(g.build(2, TowerType.coil), isTrue);
        g.start();
        final big = _put(g, RobotType.heavy, 5, 4, 900000);
        _put(g, RobotType.soldier, 2, 12);
        var seen = 0;
        for (var i = 0; i < 4 * hz; i++) {
          g.step();
          seen += g.shots
              .where(
                (s) =>
                    s.tick == g.tick - 1 &&
                    s.type == TowerType.coil &&
                    s.column == 5,
              )
              .length;
        }
        if (eye) {
          expect(big.markTicks, greaterThan(0));
          expect(big.hp, lessThan(big.maxHp));
        }
        return seen;
      }

      expect(hits(eye: false), 0);
      expect(hits(eye: true), greaterThan(0));
    });

    test('Bãi mìn lửa để lại vũng lửa 3 giây', () {
      final g = _field(Fusion.fireMine);
      expect(g.buildFusion(3), isTrue);
      g.start();
      while (g.jars.isEmpty) {
        g.step();
      }
      final jar = g.jars.first;
      final r = _put(g, RobotType.soldier, jar.column, jar.y + .5);
      while (g.jars.contains(jar)) {
        g.step();
      }
      expect(g.fireCells.length, greaterThanOrEqualTo(6));
      final hp = r.hp;
      g.steps(hz);
      expect(r.hp, lessThan(hp));
      g.towers.single.offline = 100000;
      g.jars.clear();
      g.steps(3 * hz);
      expect(g.fireCells, isEmpty);
    });

    test('Bầy chó độc thả hai chó, không tranh mồi, cắn là dính độc', () {
      final g = _field(Fusion.venomPack);
      expect(g.buildFusion(3), isTrue);
      g.start();
      final prey = [
        for (final (c, row) in [(3, 7.0), (5, 7.0)])
          _put(g, RobotType.heavy, c, row, 900000),
      ];
      g.step();
      expect(g.dogs, hasLength(2));
      expect(g.dogs.map((d) => d.prey).toSet(), prey.toSet());
      while (g.dogs.every((d) => d.state != DogState.bite) ||
          g.dogs.any((d) => d.state == DogState.run)) {
        g.step();
      }
      g.steps(hz);
      final held = [for (final d in g.dogs) ...d.held];
      expect(held.toSet(), hasLength(held.length));
      expect(prey.every((r) => r.poison.isNotEmpty), isTrue);
      expect(g.overload(3), isTrue);
      expect(g.dogs.every((d) => d.fierce), isTrue);
      g.sell(3);
      expect(g.dogs, isEmpty);
    });

    test('Đủ tranh cho mười hai tháp ghép', () {
      final art = ZArt.current.value!;
      expect(Fusion.values, hasLength(12));
      for (final f in Fusion.values) {
        expect(art.loaded('fusion_${f.name}'), isTrue, reason: f.label);
        expect(art.has('f_${f.name}_s0'), isTrue);
      }
    });
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(412, 915), 2.0),
  ]) {
    testWidgets('Mở ghép trong Cây tiến hóa · ${size.width} · ×$scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final save = _Save((_at(12)..parts = 5000).encode());
      await tester.pumpWidget(
        MaterialApp(
          home: ZDefHome(
            storage: save,
            levels: loadChapter(),
            chapters: loadTemplates(paths: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tree = find.text('Cây tiến hóa');
      await tester.ensureVisible(tree);
      await tester.tap(tree);
      await tester.pumpAndSettle();
      final tab = find.descendant(
        of: find.byType(TabBar),
        matching: find.text('Ghép nguyên tố'),
      );
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('core-shelf')), findsOneWidget);
      final buy = find.textContaining('Mở bằng').first;
      await tester.ensureVisible(buy);
      await tester.pumpAndSettle();
      await tester.tap(buy);
      await tester.pumpAndSettle();
      expect(Progress.decode(save.value).recipes, hasLength(1));
      expect(Progress.decode(save.value).parts, 3500);
    });
  }
}
