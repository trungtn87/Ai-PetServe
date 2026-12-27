import 'dart:math';

import 'area_bot.dart';
import 'config.dart';
import 'game.dart';
import 'progress.dart';

/// Khu đánh số từ 1, đi từ dưới lên. Hoành độ tính theo nửa ô.
abstract final class District {
  static const rows = [
    [1, 2],
    [3, 4, 5],
    [6, 7],
    [8, 9, 10],
    [11],
  ];
  static int region(int id) => (id - 1) ~/ 11 + 1;
  static bool boss(int id) => id % 11 == 0;
  static Iterable<int> neighbors(int id) sync* {
    final base = (region(id) - 1) * 11;
    final local = id - base;
    final y = rows.indexWhere((r) => r.contains(local));
    final x = 2 * rows[y].indexOf(local) + (rows[y].length == 2 ? 1 : 0);
    for (var j = max(0, y - 1); j <= min(4, y + 1); j++) {
      for (final (i, n) in rows[j].indexed) {
        final dx = (2 * i + (rows[j].length == 2 ? 1 : 0) - x).abs();
        if (n != local && (j == 4 || y == 4 || dx == (j == y ? 2 : 1))) {
          yield base + n;
        }
      }
    }
  }
}

typedef AreaResult = ({int score, int date});
typedef AreaPay = ({
  int parts,
  int opened,
  bool first,
  bool record,
  AreaResult result,
});

/// Luật 1 chỉ lưu đầu vào của bộ sinh và hai mốc đo. Không lưu hình đường.
class AreaEntry {
  AreaEntry(this.id, this.marks, this.weapons, this.strength);
  final int id;
  final AreaMarks marks;
  final List<TowerType> weapons;
  final double strength;
  bool passed = false;
  final best = <AreaResult>[];

  static AreaEntry measured(int id, AreaMarks m, Progress snapshot) {
    final a = Area.fromSnapshot(
      m.seed,
      snapshot,
      region: District.region(id),
      boss: District.boss(id),
    );
    return AreaEntry(id, m, a.kinds, a.power);
  }

  Area build(Progress p) => Area.fromSnapshot(
    marks.seed,
    Progress.decode(p.encode(includeLevels: false), battleCopy: true),
    region: District.region(id),
    boss: District.boss(id),
    weapons: weapons,
    strength: strength,
  );
  List<Object> encode() => [
    1,
    id,
    marks.seed,
    [for (final t in weapons) t.index],
    strength,
    marks.silver,
    marks.fill,
    passed,
    [
      for (final v in best) [v.score, v.date],
    ],
  ];
  static AreaEntry read(List data) {
    void check(bool valid) {
      if (!valid) throw const FormatException('Khu không hợp lệ');
    }

    check(data.length == 9 && data.first == 1);
    final id = data[1] as int, seed = data[2] as int;
    final weapons = [
      for (final i in data[3] as List) TowerType.values[i as int],
    ];
    final power = (data[4] as num).toDouble(),
        silver = data[5] as int,
        fill = data[6] as int;
    check(
      id > 0 &&
          seed >= 0 &&
          seed <= 0x7fffffff &&
          weapons.length >= 2 &&
          weapons.length <= 5 &&
          weapons.toSet().length == weapons.length &&
          power.isFinite &&
          power > 0 &&
          silver > 0 &&
          fill >= 0,
    );
    final e = AreaEntry(
      id,
      AreaMarks(
        seed,
        silver,
        fill,
        0,
        0,
        region: District.region(id),
        boss: District.boss(id),
      ),
      weapons,
      power,
    )..passed = data[7] as bool;
    for (final item in (data[8] as List).cast<List>()) {
      final score = item[0] as int, date = item[1] as int;
      check(
        score >= 0 &&
            date >= 0 &&
            date <= 8640000000000000 &&
            e.best.length < 5 &&
            (e.best.isEmpty || score <= e.best.last.score),
      );
      e.best.add((score: score, date: date));
    }
    return e;
  }
}

class AreaBook {
  final entries = <int, AreaEntry>{};
  int? active;
  Map<String, dynamic>? _state;
  int get cleared => entries.values.where((e) => e.passed).length;
  int get region {
    var n = 1;
    while (entries[n * 11]?.passed == true) {
      n++;
    }
    return n;
  }

  Set<int> get open => {
    for (var r = 0; r < region; r++) ...[11 * r + 1, 11 * r + 2],
    for (final e in entries.values)
      if (e.passed) ...[e.id, ...District.neighbors(e.id)],
  };
  bool replace(AreaEntry entry) {
    final id = entry.id;
    if (!open.contains(id) || entries[id]?.passed == true || active == id) {
      return false;
    }
    entries[id] = entry;
    return true;
  }

  void save(int id, AreaRun run) {
    if ((active != null && active != id) ||
        entries[id]?.marks.seed != run.area.seed) {
      throw StateError('Sai khu');
    }
    _state = run.checkpoint();
    active = id;
  }

  AreaRun resume(Progress p, {bool effects = true}) => AreaCheckpoint.restore(
    entries[active]!.build(p),
    _state!,
    effects: effects,
  );
  void clearRun() {
    active = null;
    _state = null;
  }

  Map<String, Object> encode() => {
    'list': [for (final e in entries.values) e.encode()],
    if (active != null) 'run': [active!, _state!],
  };
  void read(Object? raw, Progress p) {
    if (raw is! Map || raw['list'] is! List) return;
    for (final row in raw['list'] as List) {
      try {
        final e = AreaEntry.read(row as List);
        entries[e.id] = e;
      } on Object {
        continue;
      }
    }
    if (raw['run'] == null) return;
    try {
      final pair = raw['run'] as List;
      active = pair[0] as int;
      _state = pair[1] as Map<String, dynamic>;
      if (!open.contains(active)) throw const FormatException();
      resume(p, effects: false);
    } on Object {
      clearRun();
    }
  }
}

extension AreaRewards on Progress {
  AreaPay finishArea(int id, AreaRun run, DateTime now) {
    if (areas.active != id ||
        !run.done ||
        areas.entries[id]!.marks.seed != run.area.seed) {
      throw StateError('Ván chưa chốt');
    }
    final e = areas.entries[id]!, score = run.score.total;
    final before = areas.open;
    final first = !e.passed && score >= e.marks.pass;
    final record = e.best.isEmpty || score > e.best.first.score;
    final result = (score: score, date: now.millisecondsSinceEpoch);
    final pos = e.best.indexWhere((v) => v.score <= score);
    e.best.insert(pos < 0 ? e.best.length : pos, result);
    if (e.best.length > 5) e.best.removeLast();
    if (first) e.passed = true;
    areas.clearRun();
    if (record) tally(now, {Quest.slay: 1});
    final waves = run.wave - 1;
    var reward = 0;
    if (waves > 0) {
      reward = waves * 15 + (first ? 60 : 0);
      if (!siege.spend(now)) reward ~/= 3;
      parts += reward;
    }
    return (
      parts: reward,
      opened: areas.open.difference(before).length,
      first: first,
      record: record,
      result: result,
    );
  }
}
