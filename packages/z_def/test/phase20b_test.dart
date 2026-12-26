import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart' hide Element;
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/tree.dart';

import 'helpers.dart';

const gun = TowerType.gun, ice = TowerType.ice;

/// Đã thắng [won] bài, mọi tháp cấp 10, lõi rộng rãi nhờ kỷ lục Sinh tồn.
Progress _rich({int won = 60, int best = 200}) {
  final p = Progress()..parts = 100000;
  for (var i = 1; i <= won; i++) {
    p.stars[i] = 2;
  }
  p.chapter = p.unlockedChapter;
  for (final t in TowerType.values) {
    if (p.owns(t)) p.towers[t] = 10;
  }
  p.siege.best = best;
  return p;
}

/// Một loại tháp bắn bầy quái không chết, quay vòng giữa bàn trong 60 giây.
Game _bench(
  TowerType t,
  TowerCore? core, {
  int count = 12,
  RobotType type = RobotType.soldier,
  bool effects = false,
}) {
  final p = _rich();
  if (core != null) p.fitted[t] = core;
  final g = Game(
    Scenario(
      [
        [
          for (var i = 0; i < count; i++)
            (tick: i * 8, column: 1 + i * 3 % 7, type: type),
        ],
      ],
      1,
      loadChapter().last.rewards,
      parts: const {},
      hpPercent: 2000000,
    ),
    seed: 2,
    level: 61,
    progress: p,
    effects: effects,
    loadout: Loadout(towers: [t], skills: []),
  )..energy = 99999;
  for (final slot in g.positions) {
    g.build(slot, t);
  }
  g.start();
  for (var i = 0; i < 60 * hz; i++) {
    g.step();
    for (final r in g.robots) {
      if (r.y > 11) r.distance = 6 * units;
    }
  }
  return g;
}

void main() {
  group('Lắp, nâng, đổi, tháo', () {
    test('Ba cấp tốn 1, 2, 3 lõi và 200, 400, 800 linh kiện', () {
      final p = _rich();
      const kind = BossKind.eye;
      final (cores, parts) = (p.cores(kind), p.parts);
      for (final (held, paid) in [(1, 200), (3, 600), (6, 1400)]) {
        expect(p.fitCore(gun, kind), isTrue);
        expect(p.cores(kind), cores - held);
        expect(p.parts, parts - paid);
      }
      expect(p.fitted[gun], (kind: kind, level: 3));
      expect(p.nextCore(gun, kind), isNull);
      expect(p.fitCore(gun, kind), isFalse);
      expect(p.dropCore(gun), isTrue);
      expect(p.cores(kind), cores);
      expect(p.parts, parts - 1400);
      expect(p.dropCore(gun), isFalse);
    });

    test('Đổi loại thì lấy lại đủ lõi cũ, bắt đầu từ cấp 1', () {
      final p = _rich();
      final before = p.cores(BossKind.queen);
      p
        ..fitCore(gun, BossKind.queen)
        ..fitCore(gun, BossKind.queen);
      expect(p.cores(BossKind.queen), before - 3);
      expect(p.fitCore(gun, BossKind.giant), isTrue);
      expect(p.cores(BossKind.queen), before);
      expect(p.fitted[gun], (kind: BossKind.giant, level: 1));
    });

    test('Thiếu lõi, thiếu linh kiện hoặc chưa có tháp thì không lắp được', () {
      final p = _rich(won: 5, best: 0);
      expect(p.coresOpen, isTrue);
      expect(p.cores(BossKind.queen), 1);
      expect(p.fitCore(gun, BossKind.eye), isFalse);
      expect(p.coreNeeds(gun, BossKind.eye), ['1 lõi Mắt chúa']);
      expect(p.fitCore(TowerType.kennel, BossKind.queen), isFalse);
      p.parts = 199;
      expect(p.fitCore(gun, BossKind.queen), isFalse);
      p.parts = 200;
      expect(p.fitCore(gun, BossKind.queen), isTrue);
      expect(p.fitCore(TowerType.cannon, BossKind.queen), isFalse);
      expect(Progress().coresOpen, isFalse);
    });

    test('Nhắc khi lõi còn cần cho máy chiến đấu hoặc ghép tháp', () {
      final p = _rich(best: 10);
      expect(p.cores(BossKind.eye), 1);
      expect(p.coreWarning(gun, BossKind.eye), contains(Rig.ray.label));
      expect(p.coreNeeds(gun, BossKind.eye), isEmpty);
      p.hangar.opened.add(Rig.ray);
      expect(p.coreWarning(gun, BossKind.eye), isNull);
      p
        ..siege.best = 200
        ..apex.addAll({
          Fusion.light.base: Apex.of(Fusion.light.base).first,
          Fusion.light.other: Apex.of(Fusion.light.other).first,
        });
      for (final k in BossKind.values) {
        p.spentCores[k] = p.coresEarned(k) - (k == BossKind.eye ? 3 : 0);
      }
      expect(p.coreWarning(gun, BossKind.eye), contains('Ghép tháp'));
    });

    test('Lõi đang lắp không dùng để mở máy hay ghép tháp được', () {
      final p = _rich(best: 10);
      expect(p.rigNeeds(Rig.ray), isEmpty);
      p.fitCore(gun, BossKind.eye);
      expect(p.rigNeeds(Rig.ray), ['1 lõi Mắt chúa']);
      expect(p.coreBill[BossKind.eye], isNull);
      p.dropCore(gun);
      expect(p.rigNeeds(Rig.ray), isEmpty);
    });
  });

  group('Bản lưu', () {
    test('Ghi đọc đủ; bản 2.23.0 mở được và chưa có lõi nào lắp', () {
      final p = _rich()
        ..fitCore(gun, BossKind.hound)
        ..fitCore(gun, BossKind.hound)
        ..fitCore(ice, BossKind.queen);
      final back = Progress.decode(p.encode());
      expect(back.fitted, p.fitted);
      expect(back.cores(BossKind.hound), p.cores(BossKind.hound));
      final old = jsonDecode(p.encode()) as Map<String, dynamic>
        ..['schema'] = 8
        ..remove('fitted');
      final opened = Progress.decode(jsonEncode(old));
      expect(opened.fitted, isEmpty);
      expect(opened.parts, p.parts);
      expect(opened.stars, p.stars);
      expect((jsonDecode(opened.encode()) as Map)['schema'], 10);
    });

    test('Mục hỏng hoặc quá số lõi thì bỏ riêng, phần khác giữ nguyên', () {
      final p = _rich(won: 5, best: 0);
      for (final (raw, kept) in <(Object, Map<TowerType, TowerCore>)>[
        (
          {
            'gun': ['queen', 1],
          },
          {gun: (kind: BossKind.queen, level: 1)},
        ),
        (
          {
            'gun': ['queen', 2],
          },
          {},
        ),
        (
          {
            'gun': ['queen', 1],
            'cannon': ['queen', 1],
          },
          {gun: (kind: BossKind.queen, level: 1)},
        ),
        (
          {
            'gun': ['rồng', 1],
            'xe': ['queen', 1],
            'cannon': 3,
          },
          {},
        ),
        ([1, 2], {}),
      ]) {
        final data = jsonDecode(p.encode()) as Map<String, dynamic>
          ..['fitted'] = raw;
        final back = Progress.decode(jsonEncode(data));
        expect(back.fitted, kept, reason: '$raw');
        expect(back.stars, p.stars);
      }
    });
  });

  group('Trong trận', () {
    test('Không lắp lõi thì trận y như cũ', () {
      final a = _bench(gun, null);
      expect(a.coreFlashes, isEmpty);
      expect(a.towers.every((t) => t.core == null && t.coreBeat == 0), isTrue);
    });

    for (final kind in BossKind.values) {
      test(
        'Lõi ${kind.label} làm mọi tháp đang có mạnh hơn, càng cao càng mạnh, '
        'không cặp nào quá tay',
        () {
          for (final t in _rich().opened) {
            final base = _bench(t, null).totalDamage;
            var last = base;
            for (var level = 1; level <= CoreSlot.most; level++) {
              final n = _bench(t, (kind: kind, level: level)).totalDamage;
              expect(n, greaterThan(last), reason: '${t.label} cấp $level');
              last = n;
            }
            if (t != ice) {
              expect(last, lessThan(base * 1.95), reason: t.label);
            }
          }
        },
      );
    }

    test('Mắt chúa: đúng phát thứ tư mới đau thêm', () {
      final g = _bench(gun, (kind: BossKind.eye, level: 2), effects: true);
      expect(g.towers.first.coreBeat, greaterThan(20));
      expect(g.coreFlashes.length, inInclusiveRange(1, 24));
      expect(g.coreFlashes.every((f) => f.kind == BossKind.eye), isTrue);
    });

    test('Khổng lồ độc xuyên giáp: lợi hơn hẳn khi gặp quái giáp dày', () {
      double gain(RobotType type) {
        const core = (kind: BossKind.giant, level: 2);
        final base = _bench(gun, null, type: type).totalDamage;
        return _bench(gun, core, type: type).totalDamage / base;
      }

      expect(gain(RobotType.heavy), greaterThan(gain(RobotType.runner)));
    });

    test('Chó ba đầu chỉ văng khi có con bên cạnh', () {
      const core = (kind: BossKind.hound, level: 2);
      expect(
        _bench(gun, core, count: 1).totalDamage,
        _bench(gun, null, count: 1).totalDamage,
      );
    });

    test('Tháp ghép dùng lõi của tháp gốc, lõi giữ nguyên khi nâng và dời', () {
      final p = _rich();
      final f = Fusion.light;
      p.fitCore(f.base, BossKind.eye);
      final g = Game(
        loadScenario(),
        seed: 1,
        level: 61,
        progress: p,
        loadout: Loadout(towers: [gun], skills: []),
      );
      expect(g.preview(4, f.base, fusion: f).core, p.fitted[f.base]);
      expect(g.preview(4, gun).core, isNull);
    });

    test('Có tác dụng trong Sinh tồn', () {
      final p = _rich()..fitCore(gun, BossKind.giant);
      final run = SiegeRun.fresh(p, 1);
      final g = run.open(p);
      expect(g.preview(g.positions.first, gun).core, p.fitted[gun]);
    });

    test('Phát lại theo nhật ký lệnh ra đúng kết quả', () {
      final p = _rich()
        ..fitCore(gun, BossKind.eye)
        ..fitCore(TowerType.cannon, BossKind.hound);
      final s = loadChapter()[4];
      final g = Game(
        s,
        seed: 5,
        level: 5,
        progress: p,
        loadout: Loadout(towers: [gun, TowerType.cannon], skills: []),
      );
      g
        ..build(g.positions[1], gun)
        ..build(g.positions[3], TowerType.cannon)
        ..start();
      for (var i = 0; i < 40 * hz && !g.over; i++) {
        if (g.phase == Phase.choice) g.choose(g.choices.first);
        g.step();
      }
      final again = replay(s, record(g));
      expect(again.totalDamage, g.totalDamage);
      expect(again.wall, g.wall);
    });
  });

  group('Màn hình', () {
    Future<Progress> tree(
      WidgetTester t, {
      Size size = const Size(412, 915),
      double text = 1,
      Progress? progress,
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final p = progress ?? _rich();
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: Scaffold(
            body: EvolutionTree(
              progress: p,
              items: catalog,
              onChanged: () {},
              start: 'gun',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return p;
    }

    Future<void> tap(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    for (final (size, text) in const [
      (Size(412, 915), 1.0),
      (Size(320, 568), 2.0),
    ]) {
      testWidgets('Lắp, nâng, đổi, tháo ở $size, chữ ×$text', (t) async {
        final p = await tree(t, size: size, text: text);
        await tap(t, find.byKey(const ValueKey('node-core')));
        expect(find.byType(CoreRow), findsNWidgets(4));
        await tap(t, find.byKey(const ValueKey('core-row-eye')));
        await tap(t, find.byKey(const Key('core-fit')));
        expect(p.fitted[gun], (kind: BossKind.eye, level: 1));
        await tap(t, find.byKey(const Key('core-fit')));
        expect(p.fitted[gun]!.level, 2);
        await tap(t, find.byKey(const ValueKey('core-row-giant')));
        expect(find.textContaining('Lấy lại 3 lõi Mắt chúa'), findsOneWidget);
        await tap(t, find.byKey(const Key('core-fit')));
        expect(p.fitted[gun], (kind: BossKind.giant, level: 1));
        await tap(t, find.byKey(const Key('core-drop')));
        expect(p.fitted, isEmpty);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('Chưa có lõi nào thì chưa có ô lõi', (t) async {
      await tree(t, progress: Progress());
      expect(find.byKey(const ValueKey('node-core')), findsNothing);
    });

    for (final reduced in [false, true]) {
      testWidgets('Hào quang và vệt sáng vẽ được, giảm rung $reduced', (
        t,
      ) async {
        for (final kind in BossKind.values) {
          final g = _bench(gun, (kind: kind, level: 3), effects: true);
          g.progress.reduced = reduced;
          await t.pumpWidget(
            MaterialApp(
              home: CustomPaint(
                size: const Size(350, 700),
                painter: BoardPainter(g, null, gun, const TextStyle()),
              ),
            ),
          );
          expect(t.takeException(), isNull);
        }
      });
    }
  });
}
