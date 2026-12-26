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

/// Bài đang chơi của [p], đã có đủ bài tạo sẵn.
Progress _ready(int stage) {
  final p = _at(stage);
  final top = p.unlockedChapter;
  final chapters = loadTemplates(paths: true), economy = loadChapter().last;
  // Các bài đã thắng của những chương gần nhất, như một bản lưu thật.
  for (var c = top - 2; c <= top; c++) {
    if (c < 2) continue;
    p.chapter = c;
    p.prepare(chapters, economy);
  }
  return p;
}

DateTime _on(int day, [int hour = 9]) => DateTime(2026, 12, day, hour);

void main() {
  group('Kho linh kiện', () {
    test('Đầy sau 8 giờ, nhận nửa trận, không cộng dồn quá một lần', () {
      final p = _at(1)..gifts.depot.since = _on(24).millisecondsSinceEpoch;
      expect(p.depotParts(_on(24), 400), 0);
      expect(p.depotParts(_on(24, 13), 400), 100);
      expect(p.depotParts(_on(24, 17), 400), 200);
      expect(p.depotParts(_on(30), 400), 200);
      final before = p.parts;
      expect(p.emptyDepot(_on(24, 17), 400), 200);
      expect(p.parts, before + 200);
      expect(p.emptyDepot(_on(24, 17), 400), 0);
    });

    test(
      'Bản lưu cũ có sẵn một kho đầy, người chưa đánh trận nào thì chưa',
      () {
        expect(_at(1).depotFill(_on(24)), 1);
        final p = Progress();
        expect(p.depotFill(_on(24)), 0);
        p.finish(
          level: 1,
          earnedStars: 0,
          killsReward: 0,
          waves: 1,
          day: _on(24),
        );
        expect(p.depotFill(_on(24, 13)), .5);
      },
    );

    test('Vặn đồng hồ tới rồi lui chỉ được đúng một lần đầy', () {
      final p = _at(1)..gifts.depot.since = _on(24).millisecondsSinceEpoch;
      expect(p.emptyDepot(_on(28), 400), 200);
      for (var i = 0; i < 5; i++) {
        expect(p.emptyDepot(_on(24, 9 + i), 400), 0);
        expect(p.emptyDepot(_on(28), 400), 0);
      }
      // Đồng hồ thật đuổi kịp mốc cũ thì kho lại chạy.
      expect(p.emptyDepot(_on(28, 17), 400), 200);
    });

    test('Nửa trận tính sát phần thưởng thật của bài đang chơi', () {
      final p = _ready(2);
      for (final n in [3, 42]) {
        final s = n <= 5 ? loadChapter()[n - 1] : p.battle(n)!;
        final d = Deputy(p, s, n);
        final plan = d.plans.firstWhere((x) => d.rehearse(x) > 0);
        final g = d.open(plan), c = Deputy.command(g, plan);
        c.think();
        g.start();
        while (!g.over) {
          c.think();
          g.step();
          if (g.phase == Phase.choice) c.think();
        }
        final real = p.payFor(
          n,
          ((g.partsFromKills ~/ 2 + 20 * g.durations.length) * s.rewardScale)
                  .round() +
              50,
          p.battle(n),
        );
        expect(p.battleWorth(n, s), closeTo(real, real * .12));
      }
    });
  });

  group('Việc hôm nay', () {
    test('Mỗi ngày ba việc, mỗi chế độ một việc, đổi theo ngày', () {
      final all = <Quest>{};
      for (var d = 1; d <= 90; d++) {
        final list = Daily.of(DailyRuns.dayOf(_on(d)));
        expect(list.map((q) => q.mode), GameMode.values);
        expect(Daily.of(DailyRuns.dayOf(_on(d))), list);
        all.addAll(list);
      }
      expect(all, unorderedEquals(Quest.values));
    });

    test('Xong cả ba thì mở một hộp, hôm sau có việc mới', () {
      final p = _at(1), today = p.quests(_on(24));
      p.tally(_on(24), {for (final q in today.take(2)) q: q.goal});
      expect(p.questsMet(_on(24)), 2);
      expect(p.boxesReady(_on(24)), 0);
      expect(p.openBoxes(_on(24), 300), 0);
      p.tally(_on(24), {today.last: today.last.goal});
      final before = p.parts;
      expect(p.openBoxes(_on(24), 300), 300);
      expect(p.openBoxes(_on(24), 300), 0);
      expect(p.parts, before + 300);
      expect(p.gifts.daily.boxes, 1);
      expect(p.questsMet(_on(25)), 0);
    });

    test('Quên mở thì hộp để dành, nghỉ vài ngày không mất', () {
      final p = _at(1);
      p.tally(_on(24), {for (final q in p.quests(_on(24))) q: q.goal});
      expect(p.boxesReady(_on(28)), 1);
      p.tally(_on(28), {for (final q in p.quests(_on(28))) q: q.goal});
      expect(p.boxesReady(_on(28)), 2);
      expect(p.openBoxes(_on(28), 300), 600);
      expect(p.openBoxes(_on(28), 300), 0);
    });

    test('Lùi ngày thì vẫn là việc của ngày mới nhất, không mở lại được', () {
      final p = _at(1);
      p.tally(_on(26), {for (final q in p.quests(_on(26))) q: q.goal});
      expect(p.openBoxes(_on(26), 300), 300);
      for (final d in [24, 25, 26]) {
        p.tally(_on(d), {for (final q in Quest.values) q: q.goal});
        expect(p.openBoxes(_on(d), 300), 0);
      }
    });
  });

  group('Máy đánh giúp', () {
    test('Tìm được cách thắng ở mọi bài vừa qua, trận thật ra y như thử', () {
      final p = _ready(3), last = p.stars.length;
      for (var n = last - 9; n <= last; n++) {
        final d = Deputy(p, p.battle(n)!, n);
        final plan = d.plans.firstWhere(
          (x) => d.rehearse(x) > 0,
          orElse: () => fail('Bài $n không có cách thắng'),
        );
        expect(plan.kit.allowed(p, catalog, p.battle(n)!.limit), isTrue);
        expect(d.rehearse(plan), d.rehearse(plan));
      }
      expect(
        Deputy(p, p.battle(last)!, last).plans.length,
        lessThanOrEqualTo(Deputy.tries),
      );
    });

    test('Ba ván đầu đủ thưởng rồi một phần ba, không đụng tới sao', () {
      final p = _ready(2), n = p.stars.length;
      p.stars[n] = 1;
      final stars = {...p.stars}, history = jsonEncode(p.evolution);
      final pays = [
        for (var i = 0; i < 4; i++)
          p.finishDeputy(
            level: n,
            killsReward: 300,
            waves: 5,
            won: true,
            now: _on(24),
          ),
      ];
      expect(pays.map((e) => e.full), [true, true, true, false]);
      expect(pays.map((e) => e.left), [2, 1, 0, 0]);
      expect(pays.last.parts, pays.first.parts ~/ 3);
      expect(p.stars, stars);
      expect(jsonEncode(p.evolution), history);
      expect(p.victories, isEmpty);
      expect(p.gifts.deputy.left(_on(23)), 0, reason: 'lùi ngày');
      expect(p.gifts.deputy.left(_on(25)), 3);
      expect(
        () => p.finishDeputy(
          level: n + 1,
          killsReward: 0,
          waves: 1,
          won: true,
          now: _on(24),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Huy hiệu', () {
    test('Đủ 24 cái, bản lưu cũ có sẵn các bậc đã đạt', () {
      expect(Medal.values.length * 3, 24);
      for (final m in Medal.values) {
        expect(m.goals, hasLength(3));
        expect(m.goals, [...m.goals]..sort());
      }
      expect(Progress().medals, 0);
      final p = _at(2)
        ..siege.best = 22
        ..hangar.floor = 6;
      // 50 bài 2 sao và 10 trận trùm.
      expect(Medal.march.tier(p), 1);
      expect(Medal.stars.tier(p), 1);
      expect(Medal.hunter.tier(p), 1);
      expect(Medal.faces.tier(p), 0);
      expect(Medal.holdout.tier(p), 2);
      expect(Medal.pilot.tier(p), 1);
      p
        ..felled(BossKind.eye)
        ..felled(BossKind.hound)
        ..felled(BossKind.giant);
      expect(Medal.faces.tier(p), 3);
    });
  });

  test('Bản lưu cũ giữ nguyên từng chữ, quà lưu và đọc lại đủ', () {
    final old = _at(2).encode();
    expect(Progress.decode(old).encode(), old);
    final p = Progress.decode(old)
      ..emptyDepot(_on(24), 400)
      ..finishDeputy(
        level: 3,
        killsReward: 10,
        waves: 3,
        won: true,
        now: _on(24),
      );
    p
      ..tally(_on(24), {Quest.win: 1, Quest.hunt: 120})
      ..gifts.seen = 4
      ..gifts.daily.owed = 1;
    final again = Progress.decode(p.encode());
    expect(again.encode(), p.encode());
    expect(again.gifts.deputy.left(_on(24)), 2);
    expect(again.boxesReady(_on(24)), greaterThanOrEqualTo(1));
    // Phần quà hỏng thì chỉ bỏ quà.
    final odd = jsonDecode(p.encode()) as Map<String, dynamic>;
    odd['gifts'] = {'depot': 'x', 'seen': 2};
    expect(Progress.decode(jsonEncode(odd)).stars, p.stars);
  });

  group('Màn hình', () {
    setUpAll(() => ZArt.open(bundle: _Art(), all: true));

    Future<void> open(
      WidgetTester tester,
      _Save save, {
      Size size = const Size(412, 915),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: ZDefHome(
            key: UniqueKey(),
            storage: save,
            levels: loadChapter(),
            chapters: loadTemplates(paths: true),
            clock: () => _on(24),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Nhận kho, mở hộp, xem huy hiệu rồi lưu', (tester) async {
      final p = _ready(2);
      p.tally(_on(24), {for (final q in p.quests(_on(24))) q: q.goal});
      final save = _Save(p.encode());
      await open(tester, save);
      expect(find.textContaining('Đầy rồi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('depot')));
      await tester.pumpAndSettle();
      expect(find.text('Đầy sau 8 giờ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quests')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-box')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mai có việc mới'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('medals')));
      await tester.pumpAndSettle();
      expect(find.text('Tiến quân'), findsOneWidget);
      final saved = Progress.decode(save.value);
      expect(saved.parts, greaterThan(p.parts));
      expect(saved.gifts.daily.boxes, 1);
      expect(saved.gifts.seen, saved.medals);
      expect(saved.gifts.depot.since, _on(24).millisecondsSinceEpoch);
    });

    testWidgets('Máy đánh giúp bài đã thắng từ màn Chiến dịch', (tester) async {
      final p = _ready(2);
      final n = p.stars.length;
      p
        ..stars.remove(n)
        ..generated.removeWhere((k, _) => chapterOf(k) > p.unlockedChapter)
        ..chapter = p.unlockedChapter;
      final save = _Save(p.encode());
      await open(tester, save);
      await tester.tap(find.text('Chiến dịch'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assist')), findsNothing);
      final won = find.byKey(ValueKey('stage-${n - 1}'));
      await tester.ensureVisible(won);
      await tester.pumpAndSettle();
      await tester.tap(won);
      await tester.pumpAndSettle();
      expect(find.text('Còn 3 ván thưởng đủ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('assist')));
      for (
        var i = 0;
        i < 40 && find.byType(DeputyPlay).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final play = tester.state<DeputyPlayState>(find.byType(DeputyPlay));
      while (!play.game.over) {
        play.advance(33333);
      }
      play.advance(900000);
      await tester.pump();
      expect(play.game.phase, Phase.won);
      expect(find.text('Máy đã thắng giúp'), findsOneWidget);
      final saved = Progress.decode(save.value);
      expect(saved.parts, p.parts + play.pay!.parts);
      expect(saved.stars, p.stars);
      expect(saved.gifts.daily.done[Quest.deputy], 1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();
      expect(find.text('Còn 2 ván thưởng đủ'), findsOneWidget);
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
        final p = _ready(2);
        p.gifts.daily.owed = 2;
        await open(tester, _Save(p.encode()), size: size, scale: scale);
        for (final key in ['quests', 'medals']) {
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Chiến dịch'));
        await tester.pumpAndSettle();
      });
    }
  });
}
