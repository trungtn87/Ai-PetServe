import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PictureRecorder;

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
import 'save_comparison.dart';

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

int _fit(int floor) => 1 + ((floor - 1) * 1.7).round();

PilotRun _play(
  Rig rig,
  int floor,
  int seed,
  int skill, {
  FloorRule? rule,
  int level = 0,
}) {
  final run = PilotRun(
    floor: floor,
    level: level == 0 ? _fit(floor) : level,
    seed: seed,
    rig: rig,
    rule: rule,
  );
  final bot = PilotBot(run, skill, seed + 2);
  while (!run.over) {
    bot.think();
    run.step();
    if (run.seconds > 300) fail('Ván không kết thúc, seed $seed');
  }
  return run;
}

/// Bàn trống: quái chỉ có những con test đặt vào.
PilotRun _field(Rig rig, {FloorRule rule = FloorRule.none}) =>
    PilotRun(floor: 1, level: 1, seed: 1, rig: rig, rule: rule)..tick = 7;

PreyUnit _put(PilotRun run, Prey kind, double x, double y) {
  final e = PreyUnit(1000 + run.prey.length, kind, x, y, 1e6);
  run.prey.add(e);
  return e;
}

double _taken(PreyUnit e) => e.maxHp - e.hp;

final _day = DateTime(2026, 12, 25, 9);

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

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  group('Bốn máy', () {
    // Mốc trong phiếu 18: vừa sức thắng từ 85%, chênh nhau không quá 10 điểm,
    // ván thắng dài 1 phút 45 tới 2 phút 45, đứng yên thì thua.
    test('Ngang sức nhau khi vừa cấp, đứng yên thì thua', () {
      const floors = [1, 3, 8, 15], seeds = 8;
      final rates = <Rig, int>{};
      for (final rig in Rig.values) {
        var wins = 0, still = 0;
        for (final floor in floors) {
          for (var i = 0; i < seeds; i++) {
            if (_play(rig, floor, i * 7 + 1, -1).won) still++;
            final run = _play(rig, floor, i * 7 + 1, 1);
            if (!run.won) continue;
            wins++;
            expect(run.seconds, inInclusiveRange(105, 165));
          }
        }
        rates[rig] = wins * 100 ~/ (floors.length * seeds);
        // ignore: avoid_print
        print('18 · ${rig.label} ${rates[rig]}% · đứng yên $still');
        expect(rates[rig], greaterThanOrEqualTo(85), reason: rig.label);
        expect(still, lessThanOrEqualTo(1), reason: rig.label);
      }
      final sorted = rates.values.toList()..sort();
      expect(sorted.last - sorted.first, lessThanOrEqualTo(10));
    });

    test('Tia xuyên cả cột, con sau nhẹ dần, ngoài tia không trúng', () {
      final run = _field(Rig.ray);
      final near = _put(run, Prey.soldier, 3.5, 9),
          far = _put(run, Prey.soldier, 3.5, 4),
          side = _put(run, Prey.soldier, 5.6, 6);
      for (var i = 0; i < 30; i++) {
        run.step();
      }
      expect(_taken(near), greaterThan(0));
      expect(_taken(far), closeTo(_taken(near) * .8, .001));
      expect(_taken(side), 0);
      expect(run.shots, isEmpty);
    });

    test('Cối nhắm chỗ đông trong tầm và nổ lan', () {
      final run = _field(Rig.mortar);
      final crowd = [
        for (final x in [4.0, 4.4, 4.2]) _put(run, Prey.soldier, x, 5),
      ];
      final lone = _put(run, Prey.soldier, 2.4, 5),
          out = _put(run, Prey.soldier, .6, 5);
      while (run.bombs.isEmpty) {
        run.step();
      }
      expect(run.bombs.first.x, closeTo(4.2, .3));
      expect(crowd.map(_taken), everyElement(0));
      for (var i = 0; i < 40; i++) {
        run.step();
      }
      expect(crowd.map(_taken), everyElement(greaterThan(0)));
      expect(_taken(lone), lessThanOrEqualTo(_taken(crowd.first)));
      expect(_taken(out), 0);
    });

    test('Lửa gần đau hơn xa và không với tới mép trên', () {
      final run = _field(Rig.fire);
      final near = _put(run, Prey.soldier, 3.5, 9.5),
          far = _put(run, Prey.soldier, 3.5, 3),
          top = _put(run, Prey.soldier, 3.5, .5);
      for (var i = 0; i < 12; i++) {
        run.step();
      }
      expect(_taken(near), greaterThan(_taken(far) * 1.5));
      expect(_taken(far), greaterThan(0));
      expect(_taken(top), 0);
    });

    test('Mỗi món ở cổng đều có tác dụng với cả bốn máy', () {
      double dealt(Rig rig, List<MechGift> gifts) {
        final run = _field(rig)..gifts.addAll(gifts);
        final all = [
          for (final x in [3.1, 3.5, 4.6])
            for (final y in [3.0, 4.6, 7.0]) _put(run, Prey.soldier, x, y),
        ];
        for (var i = 0; i < 150; i++) {
          run.step();
        }
        return all.fold(0, (a, e) => a + _taken(e));
      }

      for (final rig in Rig.values) {
        final base = dealt(rig, const []);
        for (final g in [
          MechGift.barrel,
          MechGift.rate,
          MechGift.power,
          MechGift.pierce,
          MechGift.rocket,
          MechGift.bolt,
          MechGift.drone,
        ]) {
          expect(
            dealt(rig, [g]),
            greaterThan(base),
            reason: '${rig.label} · ${g.label}',
          );
        }
        final run = _field(rig)..gifts.add(MechGift.frost);
        final e = _put(run, Prey.soldier, 3.5, 7);
        for (var i = 0; i < 100; i++) {
          run.step();
        }
        expect(e.slow, greaterThan(0), reason: '${rig.label} · Đạn băng');
      }
    });
  });

  group('Luật tầng', () {
    test('Hai tầng đầu như cũ, từ Tầng 3 đi vòng sáu luật', () {
      expect(FloorRule.of(1), FloorRule.none);
      expect(FloorRule.of(2), FloorRule.none);
      expect({
        for (var f = 3; f <= 8; f++) FloorRule.of(f),
      }, FloorRule.values.skip(1).toSet());
      expect(FloorRule.of(9), FloorRule.of(3));
      for (final r in FloorRule.values.skip(1)) {
        expect([r.label, r.tip], everyElement(isNotEmpty));
      }
      // Máy nào cũng có ít nhất một luật hợp.
      expect({for (final r in FloorRule.values) ?r.suits}, Rig.values.toSet());
    });

    test('Mỗi luật đổi đúng thứ nó nói', () {
      final seen = <FloorRule, Map<Prey, int>>{};
      final gates = <FloorRule, int>{}, rocks = <FloorRule, int>{};
      final elites = <FloorRule, int>{};
      for (final rule in FloorRule.values) {
        final run = PilotRun(floor: 3, level: 8, seed: 9, rule: rule);
        final ids = <int>{}, doors = <GiftGate>{}, stones = <Hazard>{};
        seen[rule] = {};
        while (run.bossAt == null && !run.over) {
          run.step();
          run.armor = run.maxArmor;
          for (final e in run.prey) {
            if (!ids.add(e.id)) continue;
            seen[rule]![e.kind] = (seen[rule]![e.kind] ?? 0) + 1;
            if (e.elite) elites[rule] = (elites[rule] ?? 0) + 1;
          }
          doors.addAll(run.gates);
          stones.addAll(run.hazards.where((h) => h.rock));
        }
        gates[rule] = doors.length;
        rocks[rule] = stones.length;
      }
      int of(FloorRule r, List<Prey> kinds) =>
          kinds.fold(0, (a, k) => a + (seen[r]![k] ?? 0));
      const flies = [Prey.flying, Prey.moth];
      const thick = [Prey.shielder, Prey.breaker, Prey.heavy];
      expect(
        of(FloorRule.air, flies),
        greaterThan(of(FloorRule.none, flies) * 1.5),
      );
      expect(
        of(FloorRule.armor, thick),
        greaterThan(of(FloorRule.none, thick) * 1.5),
      );
      expect(
        of(FloorRule.swarm, const [Prey.swarm]),
        greaterThan(of(FloorRule.none, const [Prey.swarm]) * 1.5),
      );
      expect(gates[FloorRule.gates], greaterThan(gates[FloorRule.none]! + 3));
      expect(rocks.values.where((n) => n > 0), hasLength(1));
      expect(rocks[FloorRule.hail], greaterThan(10));
      expect(elites, {FloorRule.elite: 2});
    });

    test('Đá có vệt báo hơn một giây, né ra là không sao', () {
      final run = _field(Rig.gun)
        ..hazards.add(
          Hazard(
            BossKind.giant,
            3.5,
            1.5,
            shown: 7,
            from: 85,
            to: 101,
            rock: true,
          ),
        );
      run.target = 6;
      while (run.hazards.isNotEmpty) {
        run.step();
      }
      expect(run.armor, run.maxArmor);
      final hit = _field(Rig.gun)
        ..hazards.add(
          Hazard(
            BossKind.giant,
            3.5,
            1.5,
            shown: 7,
            from: 85,
            to: 101,
            rock: true,
          ),
        );
      while (hit.hazards.isNotEmpty) {
        hit.step();
      }
      expect(hit.armor, closeTo(hit.maxArmor - 6, .001));
    });

    test('Máy hợp luật thắng từ 85% khi vừa cấp', () {
      for (final rule in FloorRule.values.skip(1)) {
        final rig = rule.suits ?? Rig.gun;
        var wins = 0, runs = 0;
        for (final floor in [3, 6, 9, 13]) {
          for (var i = 0; i < 5; i++) {
            runs++;
            if (_play(rig, floor, i * 11 + 3, 1, rule: rule).won) wins++;
          }
        }
        // ignore: avoid_print
        print('18 · ${rule.label} · ${rig.label} $wins/$runs');
        expect(wins * 100, greaterThanOrEqualTo(85 * runs));
      }
    });
  });

  group('Lõi trùm', () {
    test('Tính cả bài và tầng đã thắng, chơi lại không có thêm', () {
      final p = Progress();
      expect(BossKind.values.map(p.cores), everyElement(0));
      for (var i = 1; i <= 10; i++) {
        p.stars[i] = 1;
      }
      p.hangar.floor = 7;
      // Hai bài trùm Nữ chúa, sáu tầng: Nữ chúa, Mắt chúa, Khổng lồ độc, Chó
      // ba đầu, Nữ chúa, Nữ chúa.
      expect([for (final b in BossKind.values) p.cores(b)], [2 + 3, 1, 1, 1]);
      p.felled(BossKind.eye);
      p.finishPilot(floor: 2, kills: 1, won: true, now: _day);
      expect(p.cores(BossKind.eye), 1);
      p.finishPilot(floor: 7, kills: 1, won: true, now: _day);
      expect(p.cores(BossKind.at(6)), 2);
    });

    test('Mở máy tốn đúng 1 lõi và 300 linh kiện, thiếu thì không mở', () {
      final p = Progress()
        ..parts = 700
        ..hangar.floor = 3;
      expect(p.openRig(Rig.fire), isFalse);
      expect(p.rigNeeds(Rig.fire), ['1 lõi Chó ba đầu']);
      expect(p.openRig(Rig.ray), isTrue);
      expect((p.parts, p.cores(BossKind.eye), p.hangar.rig), (400, 0, Rig.ray));
      expect(p.openRig(Rig.ray), isFalse);
      expect(p.openRig(Rig.gun), isFalse);
      p
        ..hangar.floor = 5
        ..parts = 299;
      expect(p.openRig(Rig.fire), isFalse);
      expect(p.rigNeeds(Rig.fire), ['1 linh kiện']);
      final again = Progress.decode(p.encode());
      expect(again.encode(), p.encode());
      expect(again.hangar.owns(Rig.ray), isTrue);
      expect(again.hangar.owns(Rig.fire), isFalse);
      expect(again.cores(BossKind.eye), 0);
      final broken = jsonDecode(p.encode()) as Map<String, dynamic>;
      (broken['mech'] as Map)['rig'] = 'fire';
      expect(
        () => Progress.decode(jsonEncode(broken)),
        throwsA(isA<FormatException>()),
      );
    });

    test('Bản lưu 2.18.0 mở lên đủ, nhận lõi của trùm đã hạ', () async {
      final raw = jsonDecode(
        File('${packageRoot()}/test/fixtures/save_4056.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>..['schema'] = 6;
      final save = _Save(jsonEncode(raw));
      final c = await Campaign.open(save);
      expect(c.corrupt, isFalse);
      final p = c.progress;
      final after = jsonDecode(save.value!) as Map<String, dynamic>;
      expect(after.remove('schema'), 10);
      expect(expandSave(after), raw..remove('schema'));
      expect(
        p.cores(BossKind.queen),
        greaterThanOrEqualTo(p.stars.keys.where((n) => n % 5 == 0).length),
      );
      expect(p.hangar.rig, Rig.gun);
    });
  });

  testWidgets('Gara: xem luật, mở Máy tia rồi vào trận bằng máy đó', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..parts = 350
      ..hangar.floor = 5
      ..hangar.level = 12;
    final save = await _open(tester, p);
    expect(find.text('Luật tầng này · Bọc thép'), findsOneWidget);
    expect(find.textContaining('Máy tia hợp tầng này'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rig-ray')));
    await tester.pumpAndSettle();
    // Xem máy chưa mở thì chưa vào trận được và chưa ghi gì.
    expect(find.text('Mở Máy tia trước'), findsOneWidget);
    expect(find.text('1 lõi Mắt chúa và 300 linh kiện'), findsOneWidget);
    expect(save.value, isNull);
    await tester.ensureVisible(find.byKey(const Key('rig-open')));
    await tester.tap(find.byKey(const Key('rig-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rig-open')), findsNothing);
    final stored = Progress.decode(save.value);
    expect((stored.parts, stored.hangar.rig), (50, Rig.ray));
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    expect(_state(tester).run!.rig, Rig.ray);
    _state(tester).advance(100000);
    await tester.pump();
    expect(find.text('Luật tầng: Bọc thép'), findsOneWidget);
    final run = _state(tester).run!, bot = PilotBot(run, 2, 1);
    while (!run.over) {
      bot.think();
      _state(tester).advance(16667);
    }
    for (var i = 0; i < 90; i++) {
      _state(tester).advance(16667);
    }
    await tester.pumpAndSettle();
    expect(run.won, isTrue);
    expect(find.text('1 lõi Nữ chúa'), findsOneWidget);
    // Máy khác vẫn thiếu linh kiện.
    await tester.tap(find.text('Gara'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('rig-gun')));
    await tester.tap(find.byKey(const Key('rig-gun')));
    await tester.pumpAndSettle();
    expect(Progress.decode(save.value).hangar.rig, Rig.gun);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 2.0),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('Gara và ba máy vừa màn ${size.width} · chữ ×$scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final p = Progress()
        ..reduced = scale > 1
        ..parts = 5000
        ..hangar.floor = 8
        ..hangar.level = 20;
      await _open(tester, p);
      for (final rig in Rig.values.skip(1)) {
        final card = find.byKey(Key('rig-${rig.name}'));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
        final open = find.byKey(const Key('rig-open'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vào trận'));
        await tester.pump();
        final state = _state(tester), bot = PilotBot(state.run!, 2, 1);
        for (var i = 0; i < 1500; i++) {
          bot.think();
          state.advance(16667);
          if (i % 60 == 0) await tester.pump();
        }
        await tester.tap(find.byTooltip('Tạm dừng'));
        await tester.pump();
        await tester.tap(find.text('Bỏ ván'));
        await tester.pumpAndSettle();
      }
      expect(p.hangar.opened, hasLength(3));
    });
  }

  test('Vẽ một khung dưới 5 mili giây với cả bốn máy, đủ tranh', () {
    final art = ZArt.current.value!;
    final labels = MechLabels(null);
    addTearDown(labels.dispose);
    for (final rig in Rig.values) {
      for (var i = 0; i < 8; i++) {
        expect(art.has(rig.frame(beat: i)), isTrue, reason: '$rig $i');
      }
      final run = PilotRun(floor: 6, level: 12, seed: 3, rig: rig);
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
      print('18 · Vẽ ${rig.label} ${average.toStringAsFixed(2)} ms');
      expect(average, lessThan(5));
    }
  });
}
