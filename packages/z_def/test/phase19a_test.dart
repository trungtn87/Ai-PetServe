import 'dart:io';
import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/bosses.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/mech_painter.dart';
import 'package:z_def/ui/mech_screen.dart';

import 'helpers.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

class _Save implements ZDefStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async => value = save;
  @override
  Future<void> deleteSave() async => value = null;
}

final _day = DateTime(2026, 12, 25, 9);
int _fit(int floor) => 1 + ((floor - 1) * 1.7).round();

PilotRun _drive(PilotRun run, int skill, int seed) {
  final bot = PilotBot(run, skill, seed);
  while (!run.over) {
    bot.think();
    run.step();
    if (run.seconds > 300) fail('Ván không kết thúc, seed $seed');
  }
  return run;
}

/// Bàn trống có sẵn hai món của [combo].
PilotRun _field(MechCombo combo, {bool half = false}) =>
    PilotRun(floor: 1, level: 1, seed: 1)
      ..tick = 7
      ..gifts.addAll([combo.first, if (!half) combo.second]);

PreyUnit _put(PilotRun run, Prey kind, double x, double y) {
  final e = PreyUnit(1000 + run.prey.length, kind, x, y, 1e6);
  run.prey.add(e);
  return e;
}

void _steps(PilotRun run, double seconds) {
  for (var i = 0; i < seconds * pilotHz; i++) {
    run.step();
  }
}

MechChain _chain({int floor = 4, int leg = 1, bool full = true}) => MechChain(
  floor: floor,
  leg: leg,
  rig: Rig.gun,
  gifts: const [MechGift.rocket, MechGift.bolt, MechGift.power],
  armor: 70,
  full: full,
);

/// Trận ngã ngũ ngay, chỉ để thử phần chốt thưởng.
PilotRun _done(PilotRun run, {required bool won}) => run
  ..won = won
  ..lost = !won
  ..kills = 100;

Future<_Save> _open(WidgetTester tester, Progress p) async {
  final save = _Save();
  await tester.pumpWidget(
    MaterialApp(
      home: MechScreen(
        key: UniqueKey(),
        campaign: Campaign(save, p),
        seed: 5,
        clock: () => _day,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return save;
}

MechScreenState _state(WidgetTester tester) =>
    tester.state(find.byType(MechScreen));

Future<void> _finish(WidgetTester tester) async {
  final state = _state(tester), bot = PilotBot(state.run!, 2, 1);
  while (!state.run!.over) {
    bot.think();
    state.advance(16667);
  }
  for (var i = 0; i < 90; i++) {
    state.advance(16667);
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  group('Món ghép', () {
    test('Mười món chia đúng năm cặp', () {
      final used = [
        for (final c in MechCombo.values) ...[c.first, c.second],
      ];
      expect(used, hasLength(10));
      expect(used.toSet(), MechGift.values.toSet());
      for (final g in MechGift.values) {
        final c = MechCombo.of(g);
        expect(MechCombo.of(c.partner(g)), c);
        expect(c.partner(c.partner(g)), g);
      }
    });

    test('Cổng báo đúng món ghép được, nhận rồi thì ghép ngay', () {
      final run = _field(MechCombo.thunder, half: true);
      expect(run.completes(MechGift.bolt), MechCombo.thunder);
      expect(run.completes(MechGift.rocket), isNull);
      expect(run.completes(MechGift.power), isNull);
      run.target = 1.5;
      run.gates.add(GiftGate(MechGift.bolt, MechGift.power)..y = 10);
      _steps(run, 1.5);
      expect(run.has(MechCombo.thunder), isTrue);
      expect(
        run.sparks.where((s) => s.combo == MechCombo.thunder),
        hasLength(1),
      );
      expect(run.completes(MechGift.bolt), isNull);
    });

    test('Có một nửa thì nửa kia ra nhiều hơn', () {
      int offers(List<MechGift> gifts) {
        var n = 0;
        for (var seed = 1; seed <= 200; seed++) {
          final run = PilotRun(floor: 1, level: 9, seed: seed)
            // Đo riêng cổng đầu, trước khi hộp hay kẻ trộm tặng món khác.
            ..tick = 6 * pilotHz - 1
            ..gifts.addAll(gifts);
          while (run.gates.isEmpty) {
            run.step();
          }
          final g = run.gates.single;
          if (g.left == MechGift.bolt || g.right == MechGift.bolt) n++;
        }
        return n;
      }

      final plain = offers(const []), half = offers([MechGift.rocket]);
      expect(half, greaterThan(plain * 2));
    });

    test('Từng món ghép làm đúng việc của nó', () {
      // Đạn chính đã tăng 30%, kiểm tra riêng để tách khỏi sát thương ghép.
      final base = PilotRun(floor: 1, level: 1, seed: 1);
      while (base.shots.isEmpty) {
        base.step();
      }
      expect(base.shots.first.damage, closeTo(base.damage * 1.3, .001));
      double hurt(MechCombo combo, bool half, double x, double y) {
        final run = _field(combo, half: half);
        final e = _put(run, Prey.heavy, x, y);
        _steps(run, 6);
        return e.maxHp - e.hp;
      }

      // Mưa băng với tới con ở góc, Đại pháo xuyên cả cột máy đứng.
      expect(hurt(MechCombo.hail, true, .8, 1), 0);
      expect(hurt(MechCombo.hail, false, .8, 1), greaterThan(0));
      expect(
        hurt(MechCombo.cannon, false, 3.5, 3) -
            hurt(MechCombo.cannon, true, 3.5, 3),
        greaterThan(150),
      );
      // Phi đội có bốn chiếc.
      expect(_field(MechCombo.squad, half: true).flock, 0);
      expect(_field(MechCombo.squad).flock, 4);
      // Giáp sống tự hồi, không vượt giáp tối đa và 40 khiên.
      final run = _field(MechCombo.living)..armor = 50;
      _steps(run, 10);
      expect(run.armor, greaterThan(52));
      expect(run.shield, inInclusiveRange(15, 25));
      run.shield = 39;
      _steps(run, 1.1);
      expect(run.shield, 40);
      // Tên lửa sấm nảy sang con ở ngoài vụ nổ.
      for (final half in [true, false]) {
        final run = _field(MechCombo.thunder, half: half);
        final strong = PreyUnit(1, Prey.heavy, 3.5, 5, 2e6);
        run.prey.add(strong);
        final near = _put(run, Prey.heavy, 5.1, 5);
        _steps(run, 4);
        expect(strong.hp, lessThan(strong.maxHp));
        expect(near.maxHp - near.hp, half ? 0 : greaterThan(0));
      }
    });
  });

  group('Chạy tiếp', () {
    test('Mang theo món, vá 40% giáp, quái trâu hơn mỗi chặng', () {
      final run = PilotRun(floor: 3, level: 10, seed: 1)
        ..gifts.addAll([MechGift.power, MechGift.pierce]);
      run.armor = run.maxArmor * .25;
      final chain = MechChain.after(run, full: true);
      expect((chain.floor, chain.leg, chain.armor), (4, 1, 65));
      expect(chain.combos, {MechCombo.cannon});
      final next = PilotRun.follow(chain, level: 10, seed: 1);
      expect((next.floor, next.leg, next.gifts.length), (4, 1, 2));
      expect(next.armor, closeTo(next.maxArmor * .65, .01));
      expect(legHealth(0), 1);
      expect(legHealth(2), closeTo(legHealth(1) * legHealth(1), .001));
      run.armor = run.maxArmor;
      expect(MechChain.after(run, full: true).armor, 100);
    });

    test('Cả chuỗi tính một lượt thưởng, tầng nào cũng có thưởng và lõi', () {
      final p = Progress();
      var run = _done(PilotRun(floor: 1, level: 1, seed: 1), won: true);
      expect(p.settlePilot(run, _day).first, isTrue);
      for (var leg = 1; leg <= 3; leg++) {
        run = PilotRun.follow(p.hangar.chain!, level: 1, seed: 1);
        expect((run.floor, run.leg), (leg + 1, leg));
        final pay = p.settlePilot(_done(run, won: true), _day);
        expect((pay.first, pay.full, pay.left), (true, true, 2));
      }
      expect((p.hangar.floor, p.hangar.runs, p.hangar.streak), (5, 1, 4));
      expect(BossKind.values.map(p.coresEarned), everyElement(1));
      // Thua thì hết chuỗi, phần đã nhận còn nguyên.
      final parts = p.parts;
      run = PilotRun.follow(p.hangar.chain!, level: 1, seed: 1);
      p.settlePilot(_done(run, won: false), _day);
      expect(p.hangar.chain, isNull);
      expect(p.parts, greaterThan(parts));
      expect((p.hangar.floor, p.hangar.streak, p.hangar.runs), (5, 4, 1));
    });

    test('Chuỗi bắt đầu khi hết lượt đủ thì cả chuỗi hưởng một phần ba', () {
      final p = Progress();
      for (var i = 0; i < 3; i++) {
        p.hangar.spend(_day);
      }
      p.settlePilot(
        _done(PilotRun(floor: 1, level: 1, seed: 1), won: true),
        _day,
      );
      final next = PilotRun.follow(p.hangar.chain!, level: 1, seed: 1);
      // Sang ngày mới giữa chuỗi cũng không đổi.
      final pay = p.settlePilot(
        _done(next, won: true),
        _day.add(const Duration(days: 1)),
      );
      expect(pay.full, isFalse);
    });

    test('Thua một ván thường không đụng tới chuỗi đang để dành', () {
      final p = Progress()..hangar.floor = 6;
      p.hangar.chain = _chain();
      p.settlePilot(
        _done(PilotRun(floor: 6, level: 1, seed: 1), won: false),
        _day,
      );
      expect(p.hangar.chain!.floor, 4);
    });

    test('Lưu và mở lại đủ, chuỗi hỏng thì bỏ mà không mất bản lưu', () {
      final p = Progress()
        ..hangar.floor = 6
        ..hangar.runs = 1
        ..hangar.day = '2026-12-25'
        ..hangar.streak = 3
        ..hangar.chain = _chain();
      final back = Progress.decode(p.encode()).hangar;
      expect(back.streak, 3);
      expect(back.chain!.toJson(), p.hangar.chain!.toJson());
      for (final bad in [
        _chain(floor: 9),
        _chain(floor: 2, leg: 2),
        _chain(leg: 0),
      ]) {
        p.hangar.chain = bad;
        final read = Progress.decode(p.encode()).hangar;
        expect(read.chain, isNull);
        expect(read.floor, 6);
      }
      expect(MechChain.read({..._chain().toJson(), 'rig': 'lạ'}), isNull);
      expect(MechChain.read('sai'), isNull);
    });

    // Mốc trong phiếu 19: giữa bảng thêm được 2 tới 3 tầng, không chạy mãi.
    test('Chuỗi nào cũng có hồi kết', () {
      final legs = <int>[];
      for (final rig in Rig.values) {
        for (final floor in [3, 8]) {
          for (var i = 0; i < 3; i++) {
            final level = _fit(floor), seed = i * 7 + 1;
            var run = PilotRun(
              floor: floor,
              level: level,
              seed: seed,
              rig: rig,
            );
            while (_drive(run, 1, seed).won) {
              expect(run.leg, lessThan(8));
              run = PilotRun.follow(
                MechChain.after(run, full: true),
                level: level,
                seed: seed,
              );
            }
            legs.add(run.leg);
          }
        }
      }
      legs.sort();
      // ignore: avoid_print
      print('19A · Số tầng thắng liền $legs');
      expect(legs[legs.length ~/ 2], inInclusiveRange(2, 4));
    });
  });

  testWidgets('Thắng rồi chạy tiếp, thoát ra vẫn còn chuỗi, vào lại đi tiếp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()..hangar.level = 8;
    final save = await _open(tester, p);
    expect(find.byKey(const Key('chain')), findsNothing);
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    await _finish(tester);
    expect(find.text('Chạy tiếp Tầng 2'), findsOneWidget);
    expect(Progress.decode(save.value).hangar.chain!.floor, 2);
    await tester.tap(find.text('Chạy tiếp'));
    await tester.pump();
    expect(_state(tester).run!.leg, 1);
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump();
    await tester.tap(find.text('Về gara, giữ chuỗi'));
    await tester.pumpAndSettle();
    expect(find.text('Chuỗi đang dở · Tầng 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chain-go')));
    await tester.pump();
    final run = _state(tester).run!;
    expect((run.floor, run.leg), (2, 1));
    // Hỏng giữa chuỗi: nói rõ phần đã nhận còn nguyên.
    run
      ..shield = 0
      ..armor = .001
      ..spits.add(Spit(run.x, mechRow, 0, 1));
    for (var i = 0; i < 90; i++) {
      _state(tester).advance(16667);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Chuỗi dừng sau 1 tầng'), findsOneWidget);
    expect(find.text('Chơi lại'), findsOneWidget);
    expect(Progress.decode(save.value).hangar.chain, isNull);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 2.0),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('Chuỗi và năm món ghép vừa màn ${size.width} · chữ ×$scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final p = Progress()
        ..reduced = scale > 1
        ..hangar.floor = 6
        ..hangar.level = 30
        ..hangar.streak = 3
        ..hangar.chain = _chain();
      await _open(tester, p);
      final list = find.byKey(const Key('combo-list'));
      await tester.ensureVisible(list);
      await tester.tap(list);
      await tester.pumpAndSettle();
      expect(find.text('Giáp sống'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      final go = find.byKey(const Key('chain-go'));
      await tester.ensureVisible(go);
      await tester.tap(go);
      await tester.pump();
      _state(tester).run!.gifts.addAll(MechGift.values);
      await _finish(tester);
      expect(_state(tester).run!.won, isTrue);
      expect(find.byKey(const Key('chain')), findsOneWidget);
    });
  }

  test('Đủ năm món ghép vẫn vẽ một khung dưới 5 mili giây', () {
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
    for (final rig in Rig.values) {
      final run = PilotRun(floor: 6, level: 9, seed: 3, rig: rig, leg: 1)
        ..gifts.addAll(MechGift.values);
      final bot = PilotBot(run, 2, 1);
      final painter = MechPainter(run, labels, still: false);
      final watch = Stopwatch();
      var frames = 0;
      while (!run.over) {
        bot.think();
        run.step();
        if (run.seconds < 80 || run.tick.isOdd) continue;
        final recorder = PictureRecorder();
        watch.start();
        painter.paint(Canvas(recorder), const Size(412, 880));
        watch.stop();
        recorder.endRecording().dispose();
        frames++;
      }
      final average = watch.elapsedMicroseconds / frames / 1000;
      // ignore: avoid_print
      print('19A · Vẽ ${rig.label} ${average.toStringAsFixed(2)} ms');
      expect(average, lessThan(5));
    }
  });
}
