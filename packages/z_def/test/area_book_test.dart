import 'dart:async';
import 'dart:convert';

import 'package:z_def/core/backup.dart';
import 'package:z_def/ui/mech_screen.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/rng.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/area_session.dart';

class _Memory implements ZDefStorage {
  String? value;
  final writes = <String>[];
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String raw) async {
    writes.add(raw);
    value = raw;
  }

  @override
  Future<void> deleteSave() async {
    value = null;
  }
}

final _day = DateTime(2026, 12, 27);
int _seed(int id) => 10000 + id;
void _ready(Progress p) {
  for (final e in p.areas.entries.values.where((e) => e.pending != null)) {
    e.complete(
      AreaMarks(e.seed, 1000, 450, 10, 1, region: e.region, boss: e.boss),
    );
  }
}

Progress _setup() {
  final p = Progress();
  for (int n = 1; n <= 15; n++) {
    p.stars[n] = 2;
  }
  for (final t in TowerType.values.take(7)) {
    p.towers[t] = 7;
  }
  for (final m in Module.values.where((m) => p.owns(m.owner))) {
    p.modules[m.name] = 1;
  }
  p.areas.enter(p, _seed);
  _ready(p);
  return p;
}

void _finish(AreaRun r) {
  final bot = AreaBot(r.area);
  while (!r.done) {
    if (r.arranging) {
      bot.plan(r, AreaStyle.careful, SeededRng(1));
      expect(r.begin(), isTrue);
    }
    r.step();
  }
}

void main() {
  test('Giáp hai chiều, bốn khu và trùm mở vùng mới, chơi lại và đổi', () {
    expect(adjacentAreas(1), unorderedEquals([2, 3, 4]));
    expect(adjacentAreas(4), unorderedEquals([1, 2, 3, 5, 6, 7]));
    expect(adjacentAreas(7), unorderedEquals([6, 4, 5, 9, 10]));
    expect(adjacentAreas(10), unorderedEquals([9, 7, 11]));
    expect(adjacentAreas(11), [12, 13]);
    final p = _setup(), b = p.areas;
    expect(b.entries.keys, [1, 2]);
    expect(b.reroll(1, p, 9123), isTrue);
    _ready(p);
    expect(b.entries[1]!.seed, 9123);
    for (int base in [0, 11, 22, 33, 44]) {
      for (int n in [1, 3, 6, 8, 11]) {
        final id = base + n;
        final r = b.start(id, p);
        expect(b.reroll(id, p, 6), isFalse);
        r.score.above = 999.75;
        b.pass(r, p, _seed);
        expect(b.entries[id]!.passed, isTrue);
        expect(b.pass(r, p, _seed), isEmpty);
        b.settle(p, _day, run: r);
        expect(b.reroll(id, p, 6), isFalse);
        _ready(p);
      }
      expect(b.entries.keys, containsAll([base + 12, base + 13]));
    }
    expect(b.region, 6);
    expect(b.cleared, 25);
    expect(b.start(1, p).area.seed, 9123);
    expect(p.coresEarned(BossKind.eye), _setup().coresEarned(BossKind.eye) + 1);
  });
  test('Xếp hạng ổn định, 3 lượt chung, thưởng lần đầu luôn đủ', () {
    final p = _setup(), b = p.areas;
    b.start(1, p);
    expect(b.settle(p, _day)!.parts, 0);
    expect(p.siege.runs, 0);
    for (final (i, score) in [100, 200, 100, 700, 600, 800, 1].indexed) {
      final r = b.start(1, p)..wave = 3;
      r.score.above = score.toDouble();
      b.pass(r, p, _seed);
      final pay = b.settle(p, _day.add(Duration(minutes: i)), run: r)!;
      expect(pay.parts, (i < 3 ? 30 : 10) + (i == 3 ? 60 : 0));
      if (i == 6) expect(pay.rank, -1);
      expect(b.settle(p, _day), isNull);
    }
    final top = b.entries[1]!.top;
    expect(top.map((r) => r.score), [800, 700, 600, 200, 100]);
    expect(top.last.day, _day.millisecondsSinceEpoch);
    expect(p.parts, 190);
    expect(p.siege.best, 0);
  });
  test(
    'V10 cũ, đổi đội không đổi mốc, sức quái, bài phát. 100 khu đủ năm điểm',
    () {
      final p = _setup();
      final before = p.encode(includeLevels: false);
      expect(jsonDecode(before)['areas'], isNull);
      expect(Progress.decode(before).areas.fresh, isTrue);
      p.areas.unlock(List.generate(98, (i) => i + 3), p, _seed);
      _ready(p);
      for (final e in p.areas.entries.values) {
        e.passed = true;
        e.top.addAll(
          List.generate(
            5,
            (i) => (score: 123450 - i, day: _day.millisecondsSinceEpoch + i),
          ),
        );
      }
      final size = utf8.encode(p.encode()).length - utf8.encode(before).length;
      // ignore: avoid_print
      print('100 khu · $size byte');
      expect(size, lessThanOrEqualTo(30000));
      final base = p.areas.entries[1]!.build(p);
      final hp = base.health(13);
      p.passives[Passive.turret] = 2;
      for (int i = 16; i <= 60; i++) {
        p.stars[i] = 2;
      }
      for (final t in TowerType.values) {
        p.towers[t] = 10;
      }
      p.areas.speed = 3;
      final q = Progress.decode(p.encode());
      expect(q.areas.entries, hasLength(100));
      expect(q.areas.speed, 3);
      final a = q.areas.entries[1]!.build(q);
      expect(a.health(13), hp);
      expect(a.paths, base.paths);
      expect(List.generate(20, a.card), List.generate(20, base.card));
      expect(q.areas.entries[1]!.marks!.silver, 1000);
    },
  );
  test(
    'Đang xếp, đang gộp, đầu đợt và cổng mất máu đều phát lại đúng điểm',
    () {
      final p = _setup(), b = p.areas;
      final r = b.start(1, p);
      final gates = b.active!['gates'] as List;
      gates[0] -= 101;
      final q = Progress.decode(p.encode());
      final run = q.areas.start(1, q);
      expect(run.board.gateWalls.first, lessThan(r.board.gateWalls.first));
      expect(run.tray, hasLength(4));
      AreaBot(run.area).plan(run, AreaStyle.careful, SeededRng(1));
      expect(run.begin(2), isTrue);
      q.areas.checkpoint(run);
      for (int j = 0; j < 80; j++) {
        run.step();
      }
      q.areas.checkpoint(run);
      final copy = Progress.decode(q.encode());
      final battle = copy.areas.start(1, copy);
      expect(battle.arranging, isFalse);
      expect(battle.board.count, 2);
      expect(battle.board.tick, 0);
      while (!run.done && !run.arranging) {
        run.step();
      }
      expect(run.wave, 3);
      q.areas.checkpoint(run);
      final after = Progress.decode(q.encode());
      final setup = after.areas.start(1, after);
      expect(setup.arranging, isTrue);
      expect(setup.score.above, run.score.above);
      expect(setup.score.below, run.score.below);
      for (final x in [run, battle, setup]) {
        _finish(x);
      }
      expect(
        [battle.score.total, setup.score.total],
        [run.score.total, run.score.total],
      );
      expect(battle.ticks, run.ticks);
    },
  );
  test(
    'Tháp ghép và module trong khay không học thêm công thức khi mở lại',
    () {
      for (final learned in [true, false]) {
        final p = _setup(), e = p.areas.entries[1]!;
        for (int i = 16; i <= 60; i++) {
          p.stars[i] = 2;
        }
        for (final t in [TowerType.mortar, TowerType.cannon]) {
          p.towers[t] = 10;
          p.ammo[t] = 5;
          p.apex[t] = Apex.of(t).first;
        }
        if (learned) p.recipes.add(Fusion.lava);
        e.kinds = [
          TowerType.mortar,
          TowerType.cannon,
          TowerType.gun,
          TowerType.ice,
          TowerType.beam,
        ];
        final r = p.areas.start(1, p);
        final s = r.area.seats;
        r.tray
          ..clear()
          ..addAll([
            for (final t in e.kinds.take(3)) r.board.preview(s.first, t),
          ]);
        r.put(0, s[0]);
        r.put(0, s[1]);
        r.chips = 4;
        for (final slot in s.take(2)) {
          r.upgrade(slot);
          r.upgrade(slot);
        }
        expect(r.move(s[1], s[0]), isTrue);
        r.put(0, s[0], swap: true);
        final t = r.tray.single;
        expect(t.battleLevel, 3);
        expect(t.module, isNotNull);
        r.score
          ..below = 12.3125
          ..above = 11.17;
        p.areas.checkpoint(r);
        p.recipes.add(Fusion.lava);
        final q = Progress.decode(p.encode());
        expect(q.areas.current, 1);
        final copy = q.areas.start(1, q);
        final restored = copy.tray.single;
        expect(restored.module, t.module);
        expect(restored.absorbed, TowerType.cannon);
        expect(restored.fusion, learned ? Fusion.lava : null);
        for (final x in [r, copy]) {
          x.put(0, s[1]);
          _finish(x);
        }
        expect(copy.score.total, r.score.total);
      }
    },
  );
  test('Chỉ dùng mốc tính trước nếu đội chưa đổi', () async {
    for (final upgrade in [false, true]) {
      final p = _setup();
      int calls = 0;
      final s = AreaSession(
        Campaign(_Memory(), p),
        rate: (seed, raw, v, boss) async {
          calls++;
          final team = Progress.decode(raw);
          return AreaMarks(seed, team.level(TowerType.gun) * 100, 400, 12, 1);
        },
      );
      final r = s.start(1);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2);
      expect(p.areas.entries.keys, [1, 2]);
      if (upgrade) p.towers[TowerType.gun] = 8;
      r.score.above = 1000;
      s.checkPass(r);
      await Future<void>.delayed(Duration.zero);
      expect(calls, upgrade ? 4 : 2);
      expect(p.areas.entries[3]!.marks!.silver, upgrade ? 800 : 700);
      s.dispose();
    }
  });
  test('Chỉ bỏ ván hỏng hoặc ô hỏng', () {
    final p = _setup()..parts = 300;
    final r = p.areas.start(1, p);
    r.put(0, r.area.seats.first);
    p.areas.checkpoint(r);
    final raw = p.encode();
    for (final mutate in <void Function(dynamic)>[
      (a) => a['gates'][0] = -1,
      (a) => a['gates'][0] = 100000000,
      (a) => a['chips'] = 20,
      (a) => a['above'] = -1,
      (a) => a['below'] = 1e30,
      (a) => a['wall'] = 99,
      (a) => a['field'].add(a['field'][0]),
      (a) => a['field'][0][0] = 998,
      (a) => a['tray'][0][0] = 'abc',
      (a) => a['tray'][0][1] = 4,
      (a) => a['tray'][0][2] = 'pierce',
      (a) => a['tray'][0][3] = 'ice',
      (a) => a['tray'].addAll(List.of(a['tray'])),
      (a) => a['count'] = 5,
    ]) {
      final data = jsonDecode(raw);
      mutate(data['areas']['run']);
      final q = Progress.decode(jsonEncode(data));
      expect(q.areas.current, isNull);
      expect(q.areas.entries, hasLength(2));
      expect(q.parts, 300);
    }
    final data = jsonDecode(raw);
    data['areas']['run']['opened'] = [2];
    data['areas']['open'][1][3][0] = '?';
    final q = Progress.decode(jsonEncode(data));
    expect(q.areas.entries.keys, [1]);
    expect(q.areas.current, 1);
    expect(q.parts, 300);
  });
  test('Hàng đợi ưu tiên ô chạm, lỗi thử lại, chốt đúng một lần ghi', () async {
    final memory = _Memory(), p = _setup(), b = p.areas;
    b.unlock([3, 4, 5], p, _seed);
    final calls = <int>[], gate = Completer<void>();
    final s = AreaSession(
      Campaign(memory, p),
      clock: () => _day,
      rate: (seed, raw, v, boss) async {
        calls.add(seed);
        if (calls.length == 1) await gate.future;
        if (calls.length == 2) throw StateError('Thử lại');
        return AreaMarks(seed, 1000, 420, 12, 1);
      },
    );
    s.open();
    s.prioritize(4);
    expect(calls, [_seed(5)]);
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [_seed(5), _seed(4), _seed(3)]);
    expect(s.failed, {4});
    s.retry(4);
    await Future<void>.delayed(Duration.zero);
    expect(b.entries[4]!.pending, isNull);
    final r = s.start(1)..wave = 2;
    r.tray.clear();
    r.begin();
    await s.campaign.leave();
    final before = memory.writes.length;
    while (!r.done && !r.arranging) {
      r.step();
    }
    expect(r.done, isTrue);
    final pay = s.finish(r)!;
    expect(s.finish(r), isNull);
    await s.campaign.leave();
    expect(memory.writes.length, before + 1);
    final loaded = Progress.decode(memory.value);
    expect(loaded.areas.current, isNull);
    expect(loaded.parts, pay.parts);
    expect(loaded.siege.runs, 1);
    s.dispose();
  });
  test('Việc hôm nay tính đủ đợt gộp, hạ quái và kỷ lục, không cộng lại khi phát lại', () async {
    final p = _setup();
    final s = AreaSession(
      Campaign(_Memory(), p),
      clock: () => _day,
      rate: (seed, _, _, _) async => AreaMarks(seed, 1000, 450, 10, 1),
    );
    final run = s.start(1);
    AreaBot(run.area).plan(run, AreaStyle.careful, SeededRng(1));
    expect(run.begin(2), isTrue);
    s.checkpoint(run);
    while (run.board.fighting && run.board.killed == 0) {
      run.step();
    }
    s.checkpoint(run);
    expect(p.questCount(Quest.purge, _day), greaterThan(0));
    final again = s.start(1);
    final turn = again.board;
    while (turn.fighting) {
      again.step();
    }
    expect(turn.phase, Phase.won);
    s.recordTurn(turn);
    s.checkpoint(again);
    expect(Quest.purge.goal, 400);
    expect(p.questCount(Quest.hold, _day), 2);
    expect(p.questCount(Quest.purge, _day), turn.killed);
    expect(s.finish(again)!.record, isTrue);
    expect(p.questCount(Quest.slay, _day), 1);
    final next = s.start(1);
    expect(s.finish(next)!.record, isFalse);
    final copy = DriveCopy(p.encode(), _day).progress;
    expect(copy.gifts.daily.done[Quest.slay], 1);
    expect(copy.areas.entries[1]!.top.first.score, again.score.total);
    expect(copy.siege.best, 0);
    s.dispose();
  });
  test('Cửa căn cứ và huy hiệu theo khu, giữ bậc kiểu cũ', () {
    final p = Progress();
    String door() => ModeDoor.siege(p, onTap: () {}).sub;
    expect(door(), 'Đi mở từng khu');
    for (final (best, tier) in [(10, 1), (20, 2), (30, 3), (0, 0)]) {
      p.siege.best = best;
      expect(Medal.holdout.tier(p), tier);
    }
    p.areas.unlock(List.generate(50, (i) => i + 1), p, _seed);
    _ready(p);
    p.areas.start(1, p);
    expect(door(), 'Đang chơi dở');
    p.areas.settle(p, _day);
    for (final (n, tier) in [
      (4, 0),
      (5, 1),
      (19, 1),
      (20, 2),
      (49, 2),
      (50, 3),
    ]) {
      for (final e in p.areas.entries.values.take(n)) {
        e.passed = true;
      }
      expect(Medal.holdout.tier(p), tier);
      expect(door(), 'Vùng 5 · Đã qua $n khu');
    }
  });
}
