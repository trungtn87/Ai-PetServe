import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/siege_screen.dart';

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

final _day = DateTime(2026, 12, 25, 9);

/// Tiến trình mẫu: mới chơi, Chương 3, Chương 10 và Chương 45.
Progress _at(int stage) {
  final p = Progress();
  final chapters = const [0, 3, 10, 45][stage];
  for (var i = 1; i <= chapters * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    if (towerUnlock[t]! > chapters * 5) continue;
    p.towers[t] = const [1, 4, 7, 10][stage];
    p.ammo[t] = const [1, 2, 3, 5][stage];
  }
  if (stage == 0) return p;
  for (final x in [Passive.wall, Passive.generator, Passive.battery]) {
    p.passives[x] = const [0, 1, 3, 5][stage];
  }
  for (final s in Skill.values) {
    p.skills[s] = const [1, 2, 3, 5][stage];
  }
  for (final m in Module.values) {
    if (p.owns(m.owner)) p.modules[m.name] = stage;
  }
  if (stage < 3) return p;
  p.passives[Passive.turret] = 2;
  for (final t in p.opened) {
    p.apex[t] = Apex.of(t).first;
    p.refined[t] = 20;
  }
  p.recipes.addAll(Fusion.values.where(p.hasParents));
  return p;
}

SiegeGame _wave(SiegeRun run, Progress p) {
  final g = run.open(p), c = SiegeCommander(g);
  c.think();
  g.start();
  while (!g.over) {
    c.think();
    g.step();
    if (g.tick > 400 * hz) fail('Đợt ${run.wave} không kết thúc');
  }
  return g;
}

/// Máy chỉ huy chơi trọn một ván.
SiegeRun _play(Progress p, int seed, {int stop = 60}) {
  final run = SiegeRun.fresh(p, seed);
  while (true) {
    final g = _wave(run, p);
    if (g.phase == Phase.lost) {
      run.lose(g);
      return run;
    }
    run.close(g);
    if (run.cleared >= stop) fail('Ván kéo dài mãi, seed $seed');
    run.pick(run.suggested);
  }
}

SiegeRun _run(Progress p, {int wave = 1, List<SiegeCard> cards = const []}) =>
    SiegeRun(seed: 9, loadout: SiegeRun.team(p), wave: wave)
      ..cards.addAll(cards);

Future<(SiegePlayState, _Save)> _open(
  WidgetTester tester,
  Progress p, {
  SiegeRun? run,
}) async {
  final save = _Save();
  await tester.pumpWidget(
    MaterialApp(
      home: SiegePlay(
        key: UniqueKey(),
        campaign: Campaign(save, p),
        run: run ?? SiegeRun.fresh(p, 11),
        clock: () => _day,
      ),
    ),
  );
  await tester.pump();
  return (tester.state<SiegePlayState>(find.byType(SiegePlay)), save);
}

void _until(SiegePlayState s, bool Function() done) {
  for (var i = 0; !done(); i++) {
    if (i > 100000) fail('Chờ quá lâu');
    s.advance(33334);
  }
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  // Mốc trong phiếu 15: ván thường 5 đến 10 phút ở ×2, không ván nào kéo dài
  // mãi. Người mới được phép ngắn hơn một chút.
  for (final (stage, name, low) in const [
    (0, 'mới chơi', 4.0),
    (1, 'Chương 3', 4.5),
    (2, 'Chương 10', 5.0),
    (3, 'Chương 45', 5.0),
  ]) {
    test('Máy chỉ huy chơi trọn ván · $name', () {
      final p = _at(stage);
      final runs = [for (var s = 1; s <= 9; s++) _play(p, s * 101)]
        ..sort((a, b) => a.ticks.compareTo(b.ticks));
      double minutes(SiegeRun r) => r.ticks / hz / 120;
      final waves = runs.map((r) => r.cleared).toList()..sort();
      // ignore: avoid_print
      print(
        '15B · $name · đợt $waves · phút ở ×2 '
        '${runs.map((r) => minutes(r).toStringAsFixed(1)).join(" ")}',
      );
      expect(minutes(runs[4]), inInclusiveRange(low, 10));
      expect(minutes(runs.last), lessThan(12));
      expect(waves.first, greaterThanOrEqualTo(5));
    });
  }

  test('Lưu ở đầu đợt rồi mở lại đánh ra đúng kết quả cũ', () {
    final p = _at(2);
    final run = SiegeRun.fresh(p, 42);
    for (var i = 0; i < 8; i++) {
      run.close(_wave(run, p));
      if (i.isOdd) {
        // Mở lại đúng lúc đang chọn thẻ.
        final again = SiegeRun.read(jsonDecode(jsonEncode(run)))!;
        expect(again.choosing, isTrue);
        expect(again.offer, run.offer);
      }
      run.pick(run.suggested);
    }
    final again = SiegeRun.read(jsonDecode(jsonEncode(run.toJson())))!;
    expect(again.toJson(), run.toJson());
    final a = _wave(run, p), b = _wave(again, p);
    expect(
      (a.tick, a.wall, a.energy, a.killed),
      (b.tick, b.wall, b.energy, b.killed),
    );
  });

  test('Ván lưu hỏng thì bỏ, bản lưu cũ vẫn mở được', () {
    expect(SiegeRun.read(null), isNull);
    expect(SiegeRun.read({'seed': 1}), isNull);
    final good = _run(_at(1)).toJson();
    expect(SiegeRun.read({...good, 'wall': 0}), isNull);
    expect(
      SiegeRun.read({
        ...good,
        'cards': ['lạ'],
      }),
      isNull,
    );
    final old = Progress()..parts = 90;
    expect(jsonDecode(old.encode()), isNot(contains('siege')));
    old.siege
      ..best = 12
      ..auto = false
      ..run = good;
    final again = Progress.decode(old.encode());
    expect((again.siege.best, again.siege.auto), (12, false));
    expect(SiegeRun.read(again.siege.run)!.toJson(), good);
    expect(
      jsonDecode(old.encode(includeLevels: false))['siege'],
      isNot(contains('run')),
    );
  });

  test('Thưởng theo số đợt, ba ván đầu trong ngày nhận đủ', () {
    final p = Progress();
    final pays = [
      for (var i = 0; i < 4; i++) p.finishSiege(cleared: 12, now: _day),
    ];
    expect([for (final x in pays) x.parts], [170, 170, 170, 56]);
    expect([for (final x in pays) x.record], [true, false, false, false]);
    expect((p.siege.best, p.parts, pays.last.left), (12, 566, 0));
    final next = _day.add(const Duration(days: 1));
    // Chưa qua đợt nào thì không mất lượt.
    expect(p.finishSiege(cleared: 0, now: next).left, 3);
    expect(p.finishSiege(cleared: 3, now: next).left, 2);
    // Lượt của Sinh tồn không trừ vào Lái máy.
    expect(p.hangar.left(next), 3);
  });

  group('Thẻ', () {
    test('Có 18 thẻ, ba độ hiếm, mỗi lượt ba thẻ khác nhau', () {
      expect(SiegeCard.values, hasLength(18));
      expect({for (final c in SiegeCard.values) c.rarity}, Rarity.values);
      final p = _at(2), seen = <SiegeCard>{};
      for (var seed = 1; seed <= 60; seed++) {
        for (final wave in [2, 6, 11]) {
          final run =
              SiegeRun(
                  seed: seed,
                  loadout: SiegeRun.team(p),
                  wave: wave,
                  wall: 400,
                  choosing: true,
                )
                ..towers.add((
                  seat: 0,
                  type: TowerType.gun,
                  fusion: null,
                  rank: 1,
                  priority: Priority.nearest,
                ));
          final offer = run.offer;
          expect(offer.toSet(), hasLength(3));
          expect(offer, contains(run.suggested));
          if (wave != 2) {
            expect(offer.any((c) => c.rarity != Rarity.common), isTrue);
          }
          seen.addAll(offer);
        }
      }
      expect(seen, SiegeCard.values.toSet());
    });

    test('Thẻ hết lượt thì không ra nữa, thẻ lạ thì từ chối', () {
      final p = _at(2);
      final run = _run(p, wave: 4, cards: [SiegeCard.spare])..choosing = true;
      expect(run.eligible(SiegeCard.spare), isFalse);
      expect(run.eligible(SiegeCard.mend), isFalse, reason: 'Tường còn đầy');
      final other = SiegeCard.values.firstWhere((c) => !run.offer.contains(c));
      expect(() => run.pick(other), throwsArgumentError);
      run.pick(run.offer.first);
      expect(run.choosing, isFalse);
      expect(() => run.pick(run.offer.first), throwsArgumentError);
    });

    test('Từng thẻ đổi đúng chỉ số của ván', () {
      final p = _at(2);
      final plain = _run(p).open(p);
      SiegeGame with1(SiegeCard c) => _run(p, cards: [c]).open(p);
      Tower gun(SiegeGame g) => g.preview(2, TowerType.gun);
      expect(
        gun(with1(SiegeCard.power)).displayDamage,
        closeTo(gun(plain).displayDamage * 1.15, .001),
      );
      expect(
        gun(with1(SiegeCard.speed)).rate,
        closeTo(gun(plain).rate * 1.1, .001),
      );
      expect(gun(with1(SiegeCard.scope)).reach, gun(plain).reach + .5);
      expect(gun(with1(SiegeCard.drill)).enhancements!.pierce, 4);
      expect(with1(SiegeCard.plate).maxWall, plain.maxWall * 115 ~/ 100);
      expect(with1(SiegeCard.dynamo).income, plain.income + 1);
      expect(with1(SiegeCard.barrier).barrier, 120);
      expect(
        with1(SiegeCard.reload).stats(Skill.strike).cooldownTicks,
        plain.stats(Skill.strike).cooldownTicks * 3 ~/ 4,
      );
      expect(
        with1(SiegeCard.slick).scenario.speedTenths,
        closeTo(plain.scenario.speedTenths * .92, .001),
      );
      expect(with1(SiegeCard.bounty).scenario.rewards[RobotType.soldier], 3);
    });

    test('Vá tường, pin và nâng cấp có tác dụng ngay', () {
      final p = _at(2);
      SiegeRun choosing(SiegeCard c) {
        for (var seed = 1; ; seed++) {
          final run =
              SiegeRun(
                  seed: seed,
                  loadout: SiegeRun.team(p),
                  wave: 3,
                  wall: 300,
                  energy: 10,
                  choosing: true,
                )
                ..towers.add((
                  seat: 0,
                  type: TowerType.gun,
                  fusion: null,
                  rank: 1,
                  priority: Priority.danger,
                ));
          if (run.offer.contains(c)) return run..pick(c);
        }
      }

      expect(choosing(SiegeCard.mend).wall, 650);
      expect(choosing(SiegeCard.charge).energy, 130);
      final master = choosing(SiegeCard.master);
      expect(master.towers.single.rank, 2);
      final g = master.open(p);
      expect(g.at(g.seats.first)!.battleLevel, 2);
      expect(g.at(g.seats.first)!.priority, Priority.danger);
    });

    test('Lõi dự phòng dựng lại tường đúng một lần', () {
      final p = _at(0);
      final run = _run(p, wave: 14, cards: [SiegeCard.spare]);
      final g = run.open(p)..start();
      while (!g.spared && !g.over) {
        g.step();
      }
      expect((g.spared, g.phase, g.wall), (true, Phase.battle, 400));
      while (!g.over) {
        g.step();
      }
      expect(g.phase, Phase.lost);
      run.lose(g);
      expect(run.spared, isTrue);
      expect(SiegeRun.read(run.toJson())!.spared, isTrue);
    });

    test('Mưa sao băng, Tường gai và Súng liên thanh gây thêm sát thương', () {
      final p = _at(1);
      // Tường dày để trận không dừng sớm, đếm máu quái đã mất.
      p.passives[Passive.wall] = 5;
      p.wallRank = 400;
      int dealt(List<SiegeCard> cards, {bool gun = false}) {
        final g = _run(p, wave: 13, cards: cards).open(p);
        if (gun) g.build(g.seats.first, TowerType.gun);
        g.start();
        final full = <int, int>{}, now = <int, int>{};
        while (!g.over && g.tick < 34 * hz) {
          g.step();
          for (final r in g.robots) {
            full[r.id] = r.maxHp;
            now[r.id] = r.hp;
          }
          now.updateAll((id, hp) => g.robots.any((r) => r.id == id) ? hp : 0);
        }
        expect(g.over, isFalse);
        return full.entries.fold(0, (n, e) => n + e.value - now[e.key]!);
      }

      final base = dealt(const []);
      expect(dealt([SiegeCard.meteor]), greaterThan(base));
      expect(dealt([SiegeCard.spikes]), greaterThan(base));
      expect(
        dealt([SiegeCard.barrel], gun: true),
        greaterThan(dealt(const [], gun: true)),
      );
    });
  });

  test('Đổi khu mỗi 5 đợt, trùm ở đợt cuối, tháp giữ nguyên thứ tự ghế', () {
    final p = _at(3);
    final run = SiegeRun.fresh(p, 31);
    final layouts = <String>{};
    for (var i = 1; i <= 16; i++) {
      expect((run.zone, SiegeRun.bossAt(run.wave)), ((i - 1) ~/ 5, i % 5 == 0));
      final before = [...run.towers];
      final g = run.open(p);
      layouts.add('${g.layout.label}${run.zone}');
      expect(g.scenario.boss, i % 5 == 0);
      expect(g.scenario.lanes == null, i <= 5 || i % 5 == 0);
      for (final t in before) {
        if (t.seat < g.seats.length) {
          expect(g.at(g.seats[t.seat])!.type, t.type);
        }
      }
      run.close(_wave(run, p));
      run.pick(run.suggested);
    }
    expect(layouts.length, greaterThanOrEqualTo(5));
  });

  test('Đội tự chọn luôn hợp lệ và có tháp chống bay khi đã mở', () {
    for (var stage = 0; stage < 4; stage++) {
      final p = _at(stage), team = SiegeRun.team(p);
      expect(team.allowed(p, catalog), isTrue, reason: 'Mức $stage');
      expect(team.size, lessThanOrEqualTo(p.towerLimit));
      expect(
        team.towers.contains(TowerType.antiAir),
        p.owns(TowerType.antiAir),
      );
    }
  });

  testWidgets('Từ căn cứ vào sảnh, vào trận, máy tự xây và tự chọn thẻ', (
    tester,
  ) async {
    final save = _Save(_at(1).encode());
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
    await tester.tap(find.byKey(const Key('siege-door')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn trụ được mấy đợt?'), findsOneWidget);
    expect(find.text('Máy chỉ huy: bật'), findsOneWidget);
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final s = tester.state<SiegePlayState>(find.byType(SiegePlay));
    expect(s.speed, 2);
    _until(s, () => s.run.choosing);
    await tester.pump();
    expect(find.text('Hết đợt 1'), findsOneWidget);
    expect(find.text('Chọn một thẻ'), findsOneWidget);
    expect(s.siege.towers, isNotEmpty);
    // Không chọn thì sau 8 giây máy chọn giúp.
    s.advance(7900000);
    expect(s.run.cards, isEmpty);
    s.advance(200000);
    expect((s.run.cards.length, s.run.wave, s.run.choosing), (1, 2, false));
    expect(s.game.fighting, isTrue);
    await tester.pump();

    // Chạm thẻ thì vào đợt ngay.
    _until(s, () => s.run.choosing);
    await tester.pump();
    final card = s.run.offer.last;
    await tester.tap(find.byKey(Key('siege-${card.name}')));
    await tester.pump();
    expect((s.run.cards.last, s.run.wave), (card, 3));

    // Nghỉ rồi vào lại đúng đợt, thẻ và tháp còn đủ.
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump();
    await tester.tap(find.text('Nghỉ, lần sau vào lại từ đợt 3'));
    await tester.pumpAndSettle();
    expect(find.text('Chơi tiếp đợt 3'), findsOneWidget);
    final stored = SiegeRun.read(Progress.decode(save.value).siege.run)!;
    expect((stored.wave, stored.cards.length), (3, 2));

    // Chốt ván dở vẫn nhận thưởng của hai đợt đã qua.
    await tester.tap(find.text('Chốt ván'));
    await tester.pumpAndSettle();
    expect(find.text('Vào trận'), findsOneWidget);
    expect(find.text('Kỷ lục 2 đợt'), findsOneWidget);
    expect(Progress.decode(save.value).parts, 20);
  });

  testWidgets('Tắt máy chỉ huy thì tự tay xếp như trận thường', (tester) async {
    final p = _at(1)..siege.auto = false;
    final (s, _) = await _open(tester, p);
    expect(s.game.phase, Phase.prepare);
    expect(s.game.towers, isEmpty);
    expect(find.text('Bắt đầu'), findsOneWidget);
    final board = tester.getRect(find.byKey(const Key('z-board')));
    await tester.tapAt(
      Offset(
        board.left + board.width * 1.5 / columns,
        board.bottom - board.height * .5 / wallRow,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('card-gun')));
    await tester.pump();
    await tester.tap(find.textContaining('Đặt ·'));
    await tester.pump();
    expect(s.game.towers.single.slot, 2);
    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    expect(s.game.fighting, isTrue);
    s.advance(100000);
    expect(s.game.towers, hasLength(1));
    // Bật lại giữa trận thì máy xây tiếp phần còn lại.
    await tester.tap(find.byKey(const Key('commander')));
    await tester.pump();
    s.advance(100000);
    expect(s.game.towers.length, greaterThan(1));
    expect(p.siege.auto, isTrue);
    await tester.tap(find.byKey(const Key('commander')));
    await tester.pump();
    _until(s, () => s.run.choosing);
    s.choose(s.run.offer.first);
    await tester.pump();
    expect(s.game.phase, Phase.rest);
    expect(find.text('Đợt tiếp'), findsOneWidget);
    expect(s.game.freeMove, isTrue);
  });

  testWidgets('Vỡ tường thì tổng kết, lưu kỷ lục và mở ván mới được', (
    tester,
  ) async {
    final p = _at(0);
    final save = _Save();
    await tester.pumpWidget(
      MaterialApp(
        home: SiegeScreen(
          campaign: Campaign(save, p),
          seed: 3,
          clock: () => _day,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vào trận'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    var s = tester.state<SiegePlayState>(find.byType(SiegePlay));
    _until(s, () {
      if (s.run.choosing) s.choose(s.run.suggested);
      return s.pay != null;
    });
    await tester.pumpAndSettle();
    final cleared = s.run.cleared;
    expect(find.text('Qua $cleared đợt'), findsOneWidget);
    expect(find.text('Kỷ lục mới'), findsOneWidget);
    final stored = Progress.decode(save.value);
    expect((stored.siege.best, stored.siege.run), (cleared, null));
    expect(stored.parts, Siege.reward(cleared, full: true));
    await tester.tap(find.text('Chơi lại'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    s = tester.state<SiegePlayState>(find.byType(SiegePlay).last);
    expect((s.run.wave, s.pay), (1, null));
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
      final p = _at(1)..reduced = scale > 1;
      await tester.pumpWidget(
        MaterialApp(home: SiegeScreen(campaign: Campaign(_Save(), p))),
      );
      await tester.pumpAndSettle();
      final (s, _) = await _open(tester, p);
      _until(s, () {
        if (s.run.choosing) {
          s.choose(s.run.suggested);
        }
        return s.pay != null;
      });
      await tester.pumpAndSettle();
      expect(find.text('Chơi lại'), findsOneWidget);
      final (next, _) = await _open(tester, p, run: SiegeRun.fresh(p, 4));
      _until(next, () => next.run.choosing);
      await tester.pump();
      for (final c in next.run.offer) {
        expect(find.byKey(Key('siege-${c.name}')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('commander')), warnIfMissed: false);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
