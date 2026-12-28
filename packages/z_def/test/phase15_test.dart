import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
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
  _Save([this.value]);
  String? value;
  bool broken = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async {
    if (broken) throw const FileSystemException('đầy');
    value = save;
  }

  @override
  Future<void> deleteSave() async => value = null;
}

PilotRun _play(int floor, int level, int seed, int skill) {
  final run = PilotRun(floor: floor, level: level, seed: seed);
  final bot = PilotBot(run, skill, seed + 1);
  while (!run.over) {
    bot.think();
    run.step();
    if (run.seconds > 300) fail('Ván không kết thúc, seed $seed');
  }
  return run;
}

/// Cấp máy vừa sức một tầng, khoảng 1,7 cấp mỗi tầng.
int _fit(int floor) => 1 + ((floor - 1) * 1.7).round();

final _day = DateTime(2026, 12, 25, 9);

Future<_Save> _open(WidgetTester tester, Progress p, {int seed = 5}) async {
  final save = _Save();
  await tester.pumpWidget(
    MaterialApp(
      home: MechScreen(
        key: UniqueKey(),
        campaign: Campaign(save, p),
        seed: seed,
        clock: () => _day,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return save;
}

MechScreenState _state(WidgetTester tester) =>
    tester.state(find.byType(MechScreen));

Future<void> _finish(WidgetTester tester, int skill) async {
  final state = _state(tester), run = state.run!;
  final bot = PilotBot(run, skill, 1);
  while (!run.over) {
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

  group('Luật trận', () {
    test('Cùng seed và cùng tay lái cho cùng một ván', () {
      final a = _play(3, 4, 11, 2), b = _play(3, 4, 11, 2);
      expect((a.tick, a.kills, a.armor), (b.tick, b.kills, b.armor));
      expect(a.gifts, b.gifts);
      expect(_play(3, 4, 12, 2).gifts, isNot(a.gifts));
    });

    // Mốc trong phiếu 15: đứng yên luôn thua, bình thường thắng tầng vừa sức
    // từ 80%, ván thắng dài 1 phút 45 đến 2 phút 45.
    for (final floor in [1, 3, 8, 15]) {
      test('Tầng $floor vừa sức', () {
        const runs = 12;
        var wins = 0, novice = 0;
        for (var i = 0; i < runs; i++) {
          final still = _play(floor, _fit(floor), i * 7 + 1, -1);
          expect(still.won, isFalse, reason: 'Đứng yên, seed $i');
          if (_play(floor, _fit(floor), i * 7 + 1, 0).won) novice++;
          final run = _play(floor, _fit(floor), i * 7 + 1, 1);
          if (!run.won) continue;
          wins++;
          expect(run.seconds, inInclusiveRange(105, 165));
        }
        // ignore: avoid_print
        print(
          '15 · Tầng $floor · bình thường $wins/$runs · tay mơ $novice/$runs',
        );
        expect(wins * 100, greaterThanOrEqualTo(80 * runs));
        expect(novice, greaterThan(0));
      });
    }

    test('Máy yếu thì kẹt, phải nâng mới đi tiếp', () {
      var weak = 0, strong = 0;
      for (var i = 0; i < 10; i++) {
        if (_play(9, 2, i + 1, 1).won) weak++;
        if (_play(9, _fit(9), i + 1, 1).won) strong++;
      }
      expect(weak, lessThanOrEqualTo(2));
      expect(strong, greaterThanOrEqualTo(8));
    });

    test('Đi bên nào nhận món bên đó, món cộng dồn', () {
      for (final side in [0, 1]) {
        final run = PilotRun(floor: 1, level: 30, seed: 4);
        run.target = side == 0 ? 1.5 : 5.5;
        while (run.gates.isEmpty && !run.over) {
          run.step();
        }
        final gate = run.gates.first;
        while (gate.taken == null && !run.over) {
          run.step();
        }
        expect(gate.taken, side);
        expect(run.gifts.last, side == 0 ? gate.left : gate.right);
        expect(gate.full(side), isTrue);
        expect(run.gifts.reversed.take(2), List.filled(2, run.gifts.last));
      }
      final run = PilotRun(floor: 1, level: 1, seed: 1);
      final base = run.damage;
      run.gifts.addAll([MechGift.power, MechGift.power]);
      expect(run.damage, closeTo(base * 1.6, .001));
      expect(run.stage, 1);
      run.gifts.add(MechGift.rate);
      expect(run.stage, 2);
      run.gifts.addAll([MechGift.drone, MechGift.bolt, MechGift.rocket]);
      expect(run.stage, 3);
    });

    test('Hứng đủ 5 pin thì Bùng sức 6 giây', () {
      final run = PilotRun(floor: 1, level: 1, seed: 1);
      for (var i = 0; i < 4; i++) {
        run.cells.add(PowerCell(run.x, 12));
        run.step();
      }
      expect((run.charge, run.surge), (4, 0));
      // Pin rơi xa máy thì không tính.
      run.cells.add(PowerCell(run.x + 2, 12));
      run.step();
      expect(run.charge, 4);
      run.cells.add(PowerCell(run.x, 12));
      run.step();
      expect((run.charge, run.surges), (0, 1));
      expect(run.surge, closeTo(6 * pilotHz, 2));
    });

    test('Khiên đỡ trước giáp, máy không ra khỏi bàn', () {
      final run = PilotRun(floor: 1, level: 1, seed: 1)..shield = 15;
      run.spits.add(Spit(run.x, mechRow, 0, 1));
      run.step();
      expect((run.shield, run.armor), (4, 100));
      run.spits.add(Spit(run.x, mechRow, 0, 1));
      run.step();
      expect((run.shield, run.armor), (0, 93));
      for (final edge in [-50.0, 50.0]) {
        run.target = edge;
        for (var i = 0; i < 90; i++) {
          run.step();
        }
        expect(run.x, inInclusiveRange(.7, pilotWidth - .7));
      }
    });
  });

  group('Tầng, cấp máy và thưởng', () {
    test('Bản lưu cũ mở được, bản mới giữ đủ và chiến dịch không đổi', () {
      final old = Progress()..parts = 500;
      expect(jsonDecode(old.encode()), isNot(contains('mech')));
      expect(Progress.decode(old.encode()).hangar.fresh, isTrue);
      old.hangar
        ..floor = 7
        ..level = 12
        ..day = '2026-12-25'
        ..runs = 2;
      final again = Progress.decode(old.encode());
      expect(
        (again.hangar.floor, again.hangar.level, again.hangar.left(_day)),
        (7, 12, 1),
      );
      expect(again.encode(), old.encode());
      final broken = jsonDecode(old.encode()) as Map<String, dynamic>;
      (broken['mech'] as Map)['floor'] = 0;
      expect(
        () => Progress.decode(jsonEncode(broken)),
        throwsA(isA<FormatException>()),
      );
    });

    test('Ba ván đầu thưởng đủ, sau đó một phần ba, sang ngày tính lại', () {
      final p = Progress();
      final pays = [
        for (var i = 0; i < 4; i++)
          p.finishPilot(floor: 1, kills: 300, won: false, now: _day),
      ];
      expect([for (final x in pays) x.parts], [75, 75, 75, 25]);
      expect([for (final x in pays) x.left], [2, 1, 0, 0]);
      expect(p.parts, 250);
      final next = p.finishPilot(
        floor: 1,
        kills: 300,
        won: true,
        now: _day.add(const Duration(days: 1)),
      );
      // 75 từ quái và 42 vì thắng lần đầu.
      expect((next.parts, next.first, next.left), (117, true, 2));
      expect(p.hangar.floor, 2);
      // Chơi lại tầng đã thắng không mở thêm tầng, không có thưởng lần đầu.
      final repeat = p.finishPilot(
        floor: 1,
        kills: 300,
        won: true,
        now: _day.add(const Duration(days: 1)),
      );
      expect((repeat.parts, repeat.first, p.hangar.floor), (75, false, 2));
      expect(
        () => p.finishPilot(floor: 3, kills: 1, won: true, now: _day),
        throwsArgumentError,
      );
    });

    test('Nâng máy trừ đúng linh kiện, giá luôn tăng', () {
      final p = Progress()..parts = 60;
      expect(p.upgradeMech(), isTrue);
      expect((p.parts, p.hangar.level), (0, 2));
      expect(p.upgradeMech(), isFalse);
      for (var i = 1; i < 200; i++) {
        expect(mechPrice(i + 1), greaterThan(mechPrice(i)));
        expect(mechPower(i + 1), greaterThan(mechPower(i)));
        expect(mechArmor(i + 1), greaterThan(mechArmor(i)));
      }
      expect(mechPrice(5000), 999999999);
    });
  });

  test('Mỗi tầng một khu, đủ tranh cho trận', () {
    final art = ZArt.current.value!;
    expect({for (var i = 1; i <= 5; i++) zoneOf(i)}, hasLength(5));
    for (var i = 1; i <= 5; i++) {
      expect(mechSheets(i).every(art.loaded), isTrue, reason: 'Tầng $i');
    }
  });

  testWidgets('Từ căn cứ vào gara, nâng máy, về lại căn cứ', (tester) async {
    final p = Progress()..parts = 100;
    final save = _Save(p.encode());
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
    await tester.tap(find.byKey(const Key('mech-door')));
    await tester.pumpAndSettle();
    expect(find.text('Tầng 1'), findsOneWidget);
    expect(find.text('Hôm nay còn 3 ván thưởng đủ'), findsOneWidget);
    final upgrade = find.byKey(const Key('mech-upgrade'));
    await tester.ensureVisible(upgrade);
    await tester.tap(upgrade);
    await tester.pumpAndSettle();
    expect(find.text('Máy chiến đấu cấp 2'), findsOneWidget);
    expect(find.textContaining('còn thiếu 25'), findsOneWidget);
    expect(Progress.decode(save.value).hangar.level, 2);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('40'), findsOneWidget);
    expect(find.byKey(const Key('continue')), findsOneWidget);
  });

  testWidgets('Kéo ngón tay thì máy chạy theo, tạm dừng thì đứng yên', (
    tester,
  ) async {
    final save = await _open(tester, Progress());
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    final state = _state(tester), run = state.run!;
    final board = find.byKey(const Key('mech-board'));
    final finger = await tester.startGesture(tester.getCenter(board));
    await finger.moveBy(const Offset(-120, 40));
    for (var i = 0; i < 30; i++) {
      state.advance(16667);
    }
    expect(run.x, lessThan(2.5));
    await finger.moveBy(const Offset(220, 0));
    for (var i = 0; i < 40; i++) {
      state.advance(16667);
    }
    expect(run.x, greaterThan(4));
    await finger.up();
    await tester.pump();

    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump();
    final tick = run.tick;
    await tester.pump(const Duration(seconds: 1));
    state.advance(500000);
    expect(run.tick, tick);
    await tester.tap(find.text('Chơi tiếp'));
    await tester.pump();
    state.advance(500000);
    expect(run.tick, greaterThan(tick));

    // Rời app giữa ván thì tự dừng.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Đang tạm dừng'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    // Bỏ ván không mất lượt thưởng và không ghi gì.
    await tester.tap(find.text('Bỏ ván'));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay còn 3 ván thưởng đủ'), findsOneWidget);
    expect(save.value, isNull);
  });

  testWidgets('Thắng thì lưu, mở tầng sau và chơi tiếp được', (tester) async {
    final p = Progress()..hangar.level = 6;
    final save = await _open(tester, p);
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    await _finish(tester, 2);
    expect(find.text('Chiến thắng'), findsOneWidget);
    expect(find.text('Đã mở Tầng 2'), findsOneWidget);
    final stored = Progress.decode(save.value);
    expect((stored.hangar.floor, stored.hangar.runs), (2, 1));
    expect(stored.parts, greaterThan(42));
    final gifts = _state(tester).run!.gifts;
    await tester.tap(find.text('Chạy tiếp'));
    await tester.pump();
    final next = _state(tester).run!;
    expect((next.floor, next.leg), (2, 1));
    expect(next.gifts, gifts);
  });

  testWidgets('Thua thì vẫn có linh kiện, lưu lỗi thì thử lại được', (
    tester,
  ) async {
    final p = Progress()..hangar.floor = 6;
    final save = await _open(tester, p);
    save.broken = true;
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    await _finish(tester, -1);
    expect(find.text('Thất bại'), findsOneWidget);
    expect(p.hangar.floor, 6);
    final retry = find.text('Không lưu được · Thử lại');
    await tester.ensureVisible(retry);
    save.broken = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(Progress.decode(save.value).hangar.runs, 1);
    await tester.tap(find.text('Gara'));
    await tester.pumpAndSettle();
    expect(find.text('Tầng 6'), findsOneWidget);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 2.0),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('Vừa màn ${size.width}×${size.height}, chữ ×$scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final p = Progress()
        ..reduced = scale > 1
        ..hangar.floor = 4
        ..hangar.level = 7;
      await _open(tester, p);
      await tester.tap(find.text('Vào trận'));
      await tester.pump();
      final state = _state(tester), bot = PilotBot(state.run!, 2, 1);
      while (!state.run!.over) {
        bot.think();
        state.advance(16667);
        if (state.run!.tick % 600 == 0) await tester.pump();
      }
      await _finish(tester, 2);
      expect(find.text('Gara'), findsOneWidget);
    });
  }

  test('Ghi lệnh vẽ một khung lúc đông nhất dưới 5 mili giây', () {
    final run = PilotRun(floor: 6, level: 9, seed: 3);
    final bot = PilotBot(run, 2, 1);
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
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
    print('15 · Vẽ ${average.toStringAsFixed(2)} ms mỗi khung');
    expect(average, lessThan(5));
  });
}
