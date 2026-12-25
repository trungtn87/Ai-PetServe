import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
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
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async => value = save;
  @override
  Future<void> deleteSave() async => value = null;
}

final _day = DateTime(2026, 12, 25, 9);

/// Tiến trình mẫu ở Chương 10.
Progress _mid() {
  final p = Progress();
  for (var i = 1; i <= 50; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    if (towerUnlock[t]! > 50) continue;
    p.towers[t] = 7;
    p.ammo[t] = 3;
  }
  for (final x in [Passive.wall, Passive.generator, Passive.battery]) {
    p.passives[x] = 3;
  }
  return p;
}

SiegeRun _run(
  Progress p, {
  int wave = 1,
  List<SiegeCard> cards = const [],
  bool risky = false,
}) =>
    SiegeRun(seed: 9, loadout: SiegeRun.team(p), wave: wave, risky: risky)
      ..cards.addAll(cards);

SiegeGame _fight(SiegeRun run, Progress p) {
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

List<SiegeCard> _of(CardSet s, int n) {
  final own = SiegeCard.values.where((c) => c.set == s).toList();
  return [for (var i = 0; i < n; i++) own[i % own.length]];
}

Future<void> _open(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  group('Bộ thẻ', () {
    test('22 thẻ chia bốn bộ, bộ nào cũng gom được 6 thẻ', () {
      for (final s in CardSet.values) {
        final own = SiegeCard.values.where((c) => c.set == s);
        expect(own.length, greaterThanOrEqualTo(4), reason: s.label);
        expect(
          own.fold(0, (n, c) => n + (c.most > 9 ? 9 : c.most)),
          greaterThanOrEqualTo(6),
        );
      }
      final run = _run(_mid(), cards: _of(CardSet.sky, 2));
      expect(run.tier(CardSet.sky), 0);
      run.cards.add(SiegeCard.slick);
      expect(run.tier(CardSet.sky), 1);
      run.cards.addAll([SiegeCard.slick, SiegeCard.slick, SiegeCard.meteor]);
      expect((run.have(CardSet.sky), run.tier(CardSet.sky)), (6, 2));
    });

    test('Mốc 3 và 6 của từng bộ đổi đúng thứ nó nói', () {
      final p = _mid();
      SiegeGame game(List<SiegeCard> cards) => _run(p, cards: cards).open(p);
      double hit(SiegeGame g) =>
          g.preview(g.seats.first, TowerType.gun).displayDamage;
      final plain = game(const []);
      // Đầu đạn thép không đổi sát thương nên chỉ còn phần của bộ.
      final drills = List.filled(3, SiegeCard.drill);
      expect(hit(game(drills)), closeTo(hit(plain) * 1.5, .01));
      final pumps = List.filled(3, SiegeCard.bounty);
      expect(game(pumps).overloadPrice, plain.overloadPrice / 2);
      expect(game(pumps).income, plain.income + 5);
      expect(plain.surgeOpen, isFalse);
      final stock = game([...pumps, ...List.filled(3, SiegeCard.charge)])
        ..start();
      expect(stock.surgeOpen, isTrue);
      expect(hit(stock), closeTo(hit(plain) * 1.6, .01));
      expect(
        game([SiegeCard.cheap]).overloadPrice,
        (plain.overloadPrice * .75).round(),
      );
    });

    test('Thành trì tự hồi tường và đẩy lùi cả bầy đúng một lần', () {
      final p = _mid();
      final run = _run(p, wave: 9, cards: _of(CardSet.wall, 6))
        ..cards.removeWhere((c) => c == SiegeCard.spare)
        ..cards.add(SiegeCard.plate)
        ..wall = 600;
      expect(run.tier(CardSet.wall), 2);
      final g = run.open(p)..start();
      final from = g.wall;
      for (var i = 0; i < 3 * hz; i++) {
        g.step();
      }
      expect(g.wall, greaterThan(from));
      expect(g.waveAt, lessThan(0));
      var pushed = 0, last = g.waveAt;
      while (!g.over && g.tick < 200 * hz) {
        final front = g.robots.fold(
          0,
          (n, r) => r.distance > n ? r.distance : n,
        );
        g.step();
        if (g.waveAt != last) {
          pushed++;
          last = g.waveAt;
          final now = g.robots.fold(
            0,
            (n, r) => r.distance > n ? r.distance : n,
          );
          expect(now, lessThan(front));
        }
      }
      expect(pushed, 1);
    });

    test('Ba thẻ mới gây tác dụng thật', () {
      final p = _mid();
      SiegeGame after(List<SiegeCard> cards) {
        final g = _run(p, wave: 9, cards: cards).open(p)..start();
        for (var i = 0; i < 13 * hz; i++) {
          g.step();
        }
        return g;
      }

      int health(SiegeGame g) => g.robots.fold(0, (n, r) => n + r.hp);
      int reach(SiegeGame g) => g.robots.fold(0, (n, r) => n + r.distance);
      final plain = after(const []);
      expect(health(after([SiegeCard.thunder])), lessThan(health(plain)));
      final snow = after([SiegeCard.frostfall]);
      expect(snow.frostAt, greaterThan(0));
      expect(reach(snow), lessThan(reach(plain)));
    });

    test('Máy chọn giúp thích thẻ làm đủ mốc', () {
      final p = _mid();
      var helped = 0;
      for (var seed = 1; seed <= 300; seed++) {
        final run = SiegeRun(
          seed: seed,
          loadout: SiegeRun.team(p),
          wave: 9,
          choosing: true,
        )..cards.addAll([SiegeCard.slick, SiegeCard.slick]);
        if (!run.offer.any((c) => c.set == CardSet.sky)) continue;
        if (run.suggested.set == CardSet.sky) helped++;
      }
      expect(helped, greaterThan(60));
    });
  });

  group('Vào thẳng', () {
    test('Các đợt được vào là đầu khu, tới ba phần tư kỷ lục', () {
      expect(SiegeRun.starts(0), [1]);
      expect(SiegeRun.starts(7), [1]);
      expect(SiegeRun.starts(8), [1, 6]);
      expect(SiegeRun.starts(23), [1, 6, 11, 16]);
      expect(SiegeRun.starts(40).last, 26);
    });

    test('Có đủ thẻ của các đợt bỏ qua, nghiêng về bộ đã chọn', () {
      final p = _mid();
      for (final s in CardSet.values) {
        final run = SiegeRun.fresh(p, 77, start: 16, lean: s);
        expect((run.wave, run.start, run.cards.length), (16, 16, 15));
        expect(run.have(s), greaterThanOrEqualTo(5), reason: s.label);
        expect(run.choosing || run.forking, isFalse);
        expect((run.wall, run.bosses), (1000, 0));
        for (final c in run.cards.toSet()) {
          expect(run.count(c), lessThanOrEqualTo(c.most));
        }
        // Đủ năng lượng để máy chỉ huy xây kín ghế ngay.
        final g = run.open(p);
        SiegeCommander(g).think();
        expect(g.towers.length, g.seats.length);
      }
    });

    // Mốc trong phiếu 19: 3 tới 5 phút, ván nào cũng có hồi kết.
    test('Vào từ đợt 16 thì ván gọn và vẫn có hồi kết', () {
      final p = _mid();
      final minutes = <double>[], waves = <int>[];
      for (var i = 1; i <= 9; i++) {
        final run = SiegeRun.fresh(
          p,
          i * 101,
          start: 16,
          lean: CardSet.values[i % 4],
        );
        while (true) {
          final g = _fight(run, p);
          if (g.phase == Phase.lost) {
            run.lose(g);
            break;
          }
          run.close(g);
          if (run.cleared > 50) fail('Ván kéo dài mãi');
          run.pick(run.suggested);
          if (run.forking) run.go(risk: i.isEven);
        }
        minutes.add(run.ticks / hz / 120);
        waves.add(run.cleared);
      }
      minutes.sort();
      waves.sort();
      // ignore: avoid_print
      print(
        '19B · đợt $waves · phút '
        '${minutes.map((m) => m.toStringAsFixed(1)).join(' ')}',
      );
      expect(minutes[4], inInclusiveRange(2, 5));
      expect(waves[4], greaterThanOrEqualTo(19));
    });
  });

  group('Ngã rẽ', () {
    SiegeRun fork() {
      final p = _mid();
      final run = _run(p, wave: 10, cards: [SiegeCard.slick, SiegeCard.meteor]);
      // Tường thật dày, chỉ cần kết quả thắng để sang khu mới.
      p.passives[Passive.wall] = 5;
      p.wallRank = 400;
      final strong = _run(p, wave: 10, cards: run.cards);
      while (true) {
        final done = _fight(strong, p);
        if (done.phase == Phase.won) {
          strong.close(done);
          return strong;
        }
        p.wallRank += 400;
      }
    }

    test('Hạ trùm xong mới có ngã rẽ, chọn thẻ rồi mới chọn đường', () {
      final run = fork();
      expect((run.choosing, run.forking, run.wave), (true, true, 11));
      expect(() => run.go(risk: true), throwsStateError);
      run.pick(run.suggested);
      final again = SiegeRun.read(jsonDecode(jsonEncode(run.toJson())))!;
      expect((again.forking, again.prize), (true, run.prize));
      final had = run.cards.length, prize = run.prize;
      expect(prize.rarity, isNot(Rarity.common));
      final preview = run.riskPath;
      run.go(risk: true);
      expect(
        (run.risky, run.cards.length, run.cards.last),
        (true, had + 1, prize),
      );
      expect(run.forking, isFalse);
      // Xem trước thế nào thì vào đúng như vậy.
      expect(
        (run.bossKind, run.weather, run.lanes?.label, run.mutations.join()),
        (
          preview.bossKind,
          preview.weather,
          preview.lanes?.label,
          preview.mutations.join(),
        ),
      );
    });

    test('Đường hiểm trâu hơn 25%, đổi trùm, linh kiện gấp rưỡi', () {
      final p = _mid();
      final safe = _run(p, wave: 11), risk = _run(p, wave: 11, risky: true);
      expect(
        risk.scenario.hpPercent / safe.scenario.hpPercent,
        closeTo(
          1.25 *
              ((risk.lanes == null ? 1 : 1.6) / (safe.lanes == null ? 1 : 1.6)),
          .02,
        ),
      );
      expect(risk.bossKind, isNot(safe.bossKind));
      expect(risk.open(p).bossKind, risk.bossKind);
      expect(risk.level, safe.level + 10);
      final plain = Siege.reward(15, full: true);
      expect(Siege.reward(15, full: true, extra: 37), plain + 37);
      final back = SiegeRun.read(risk.toJson())!;
      expect((back.risky, back.bossKind), (true, risk.bossKind));
    });
  });

  group('Mốc nhận lõi', () {
    test('Mỗi mốc một lõi ở lần đầu, kỷ lục cũ được tính ngay', () {
      final p = Progress()..siege.best = 9;
      final before = {for (final k in BossKind.values) k: p.coresEarned(k)};
      final pay = p.finishSiege(cleared: 21, now: _day);
      expect(pay.cores, [BossKind.eye, BossKind.giant, BossKind.hound]);
      for (final k in BossKind.values) {
        expect(
          p.coresEarned(k) - before[k]!,
          pay.cores.where((c) => c == k).length,
        );
      }
      expect(p.finishSiege(cleared: 24, now: _day).cores, isEmpty);
      expect(p.finishSiege(cleared: 25, now: _day).cores, [BossKind.queen]);
      final back = Progress.decode(p.encode());
      expect(
        BossKind.values.map(back.coresEarned),
        BossKind.values.map(p.coresEarned),
      );
    });

    test(
      'Vào thẳng mà chưa qua đợt nào thì không có thưởng, không mất lượt',
      () {
        final p = Progress()..siege.best = 23;
        final pay = p.finishSiege(cleared: 15, start: 16, now: _day);
        expect((pay.parts, pay.left, p.siege.best), (0, 3, 23));
        final next = p.finishSiege(cleared: 16, start: 16, now: _day);
        expect((next.parts, next.left), (Siege.reward(16, full: true), 2));
      },
    );
  });

  test('Bản lưu ván dở của 2.20.0 đọc được, số lạ thì bỏ ván', () {
    final old = _run(_mid(), wave: 7).toJson();
    expect(old.keys, isNot(contains('start')));
    final run = SiegeRun.read(old)!;
    expect(
      (run.start, run.risky, run.forking, run.extra),
      (1, false, false, 0),
    );
    expect(SiegeRun.read({...old, 'start': 9}), isNull);
    expect(SiegeRun.read({...old, 'extra': -1}), isNull);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 2.0),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets(
      'Sảnh, chọn thẻ và ngã rẽ vừa màn ${size.width} · chữ ×$scale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final p = _mid()
          ..reduced = scale > 1
          ..siege.best = 32;
        final campaign = Campaign(_Save(), p);
        await _open(
          tester,
          SiegeScreen(campaign: campaign, seed: 5, clock: () => _day),
        );
        expect(find.text('Lần đầu qua đợt 35: 1 lõi Mắt chúa'), findsOneWidget);
        final first = find.byKey(const Key('start-6'));
        await tester.ensureVisible(first);
        await tester.tap(first);
        await tester.pumpAndSettle();
        final lean = find.byKey(const Key('lean-sky'));
        await tester.ensureVisible(lean);
        await tester.tap(lean);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vào trận'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        final s = tester.state<SiegePlayState>(find.byType(SiegePlay));
        expect((s.run.start, s.run.cards.length), (6, 5));
        expect(s.run.have(CardSet.sky), greaterThanOrEqualTo(2));
        p.passives[Passive.wall] = 5;
        p.wallRank = 900;
        void until(bool Function() done) {
          for (var i = 0; !done(); i++) {
            if (i > 100000) fail('Chờ quá lâu');
            s.advance(33334);
          }
        }

        while (!s.run.forking) {
          until(() => s.run.choosing || s.pay != null);
          expect(s.pay, isNull);
          for (
            var i = 0;
            i < 90 && find.byKey(const Key('sets')).evaluate().isEmpty;
            i++
          ) {
            s.advance(33334);
            await tester.pump();
          }
          expect(find.byKey(const Key('sets')), findsOneWidget);
          s.choose(s.run.suggested);
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 1));
        final risk = find.byKey(const Key('path-risk'));
        await tester.ensureVisible(risk);
        expect(find.textContaining('Nhận ngay:'), findsOneWidget);
        await tester.tap(risk);
        await tester.pump();
        expect((s.run.risky, s.run.forking, s.run.wave), (true, false, 11));
        expect(SiegeRun.read(p.siege.run)!.risky, isTrue);
      },
    );
  }

  testWidgets('Không chọn đường thì sau 8 giây đi đường quen', (tester) async {
    final p = _mid();
    final run = SiegeRun(
      seed: 5,
      loadout: SiegeRun.team(p),
      wave: 11,
      forking: true,
    );
    await _open(
      tester,
      SiegePlay(campaign: Campaign(_Save(), p), run: run, clock: () => _day),
    );
    expect(find.text('Chọn đường'), findsOneWidget);
    expect(find.text('Đường quen'), findsOneWidget);
    final s = tester.state<SiegePlayState>(find.byType(SiegePlay));
    for (var i = 0; run.forking && i < 400; i++) {
      s.advance(33334);
    }
    expect((run.forking, run.risky), (false, false));
    expect(s.game.fighting, isTrue);
  });
}
