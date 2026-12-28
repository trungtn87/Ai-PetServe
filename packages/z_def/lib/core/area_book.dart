part of 'progress.dart';

int regionOf(int id) => (id - 1) ~/ 11 + 1;
bool isBossArea(int id) => id % 11 == 0;

/// Các hàng tính từ dưới lên. Trùm là cửa một chiều sang vùng mới.
const areaRows = [
  [1, 2],
  [3, 4, 5],
  [6, 7],
  [8, 9, 10],
  [11],
];
Iterable<int> adjacentAreas(int id) sync* {
  final base = (regionOf(id) - 1) * 11;
  if (isBossArea(id)) {
    yield id + 1;
    yield id + 2;
    return;
  }
  final row = areaRows.indexWhere((r) => r.contains(id - base));
  final current = areaRows[row], index = current.indexOf(id - base);
  if (index > 0) yield id - 1;
  if (index + 1 < current.length) yield id + 1;
  for (final y in [row - 1, row + 1]) {
    if (y < 0) continue;
    final next = areaRows[y];
    if (next.length == 1) {
      yield base + 11;
      continue;
    }
    for (int j = 0; j < next.length; j++) {
      if (j == index ||
          (current.length == 2 ? j == index + 1 : j == index - 1)) {
        yield base + next[j];
      }
    }
  }
}

typedef AreaResult = ({int score, int day});
typedef AreaPay = ({
  AreaResult result,
  int rank,
  int parts,
  bool record,
  List<int> opened,
  bool first,
});

void _valid(bool ok) {
  if (!ok) throw const FormatException('Dữ liệu khu không hợp lệ');
}

int _numberIn(Object? n, int low, int high) {
  _valid(n is int && n >= low && n <= high);
  return n as int;
}

class AreaEntry {
  AreaEntry(this.id, this.seed, this.pending);
  final int id;
  int seed;
  // Chỉ giữ đội chốt lúc mở cho tới khi máy trả mốc.
  String? pending;
  int get region => regionOf(id);
  bool get boss => isBossArea(id);
  bool passed = false;
  List<TowerType> kinds = const [];
  double power = 0;
  int seats = 0;
  AreaMarks? marks;
  final top = <AreaResult>[];
  int get best => top.firstOrNull?.score ?? 0;
  int get medal => medalFor(best);
  int medalFor(int score) => !passed
      ? 0
      : score >= marks!.gold
      ? 3
      : score >= marks!.silver
      ? 2
      : 1;

  Area build(Progress snapshot) => Area.fromSnapshot(
    seed,
    snapshot,
    region: region,
    boss: boss,
    weapons: kinds.isEmpty ? null : kinds,
    strength: power == 0 ? null : power,
    healthSeats: seats == 0 ? null : seats,
  );

  void complete(AreaMarks value) {
    final snapshot = Progress.decode(pending!, battleCopy: true);
    seed = value.seed;
    final area = build(snapshot);
    kinds = area.kinds;
    power = area.power;
    seats = area.seats.length;
    marks = value;
    pending = null;
  }

  // Mảng gọn theo luật 1. Dùng tên enum để giữ nghĩa nếu thêm tháp.
  List<Object?> toJson() => [
    1,
    id,
    seed,
    if (pending != null)
      pending
    else ...[
      kinds.map((t) => t.name).toList(),
      power,
      seats,
      marks!.silver,
      marks!.fill,
      passed,
      for (final result in top) [result.score, result.day],
    ],
  ];

  static AreaEntry read(List data) {
    _valid(data.first == 1);
    final id = _numberIn(data[1], 1, 0x7fffffff),
        seed = _numberIn(data[2], 0, 0x7fffffff);
    if (data.length == 4) {
      final pending = data[3] as String;
      areaSnapshot(pending);
      return AreaEntry(id, seed, pending);
    }
    final e = AreaEntry(id, seed, null);
    e.kinds = [
      for (final name in data[3] as List)
        TowerType.values.byName(name as String),
    ];
    _valid(
      e.kinds.length >= 2 &&
          e.kinds.length <= 5 &&
          e.kinds.toSet().length == e.kinds.length,
    );
    e.power = (data[4] as num).toDouble();
    _valid(e.power > 0 && e.power <= 1000);
    e.seats = _numberIn(data[5], 6, e.boss ? 10 : 8);
    e.marks = AreaMarks(
      seed,
      _numberIn(data[6], 1, 1 << 40),
      _numberIn(data[7], 0, 1 << 40),
      0,
      1,
      region: e.region,
      boss: e.boss,
    );
    e.passed = data[8] as bool;
    _valid(data.length <= 14);
    for (final pair in data.skip(9)) {
      final score = _numberIn(pair[0], 0, e.top.lastOrNull?.score ?? 1 << 40);
      final day = _numberIn(pair[1], 0, 8640000000000000);
      e.top.add((score: score, day: day));
    }
    return e;
  }
}

Progress areaSnapshot(String raw) {
  final data = jsonDecode(raw) as Map;
  _valid(!data.containsKey('areas') && !data.containsKey('generated'));
  return Progress.decode(raw, battleCopy: true);
}

class AreaBook {
  final entries = <int, AreaEntry>{};
  int speed = 2;
  Map<String, dynamic>? active;
  int? get current => active?['id'] as int?;
  int get score => active?['score'] as int? ?? 0;
  int get newest => entries.keys.lastOrNull ?? 1;
  int get cleared => entries.values.where((e) => e.passed).length;
  int get region => entries.keys.fold(1, (v, id) => max(v, regionOf(id)));
  bool get fresh => entries.isEmpty && speed == 2;
  Map<String, dynamic> toJson() => {
    'speed': speed,
    'open': entries.values.toList(),
    if (active != null) 'run': active,
  };

  void read(Object? value) {
    if (value is! Map) return;
    if (value['speed'] case final int n when n >= 1 && n <= 3) speed = n;
    final rows = value['open'];
    if (rows is! List) return;
    for (final row in rows) {
      try {
        final e = AreaEntry.read(row as List);
        entries.putIfAbsent(e.id, () => e);
      } on Object {
        continue;
      }
    }
    if (value['run'] case final Map<String, dynamic> run) {
      try {
        final e = entries[run['id']]!;
        _valid(e.marks != null);
        _numberIn(run['score'], 0, 1 << 40);
        _numberIn(run['kills'] ?? 0, 0, 1 << 30);
        _valid((run['felled'] ?? false) is bool);
        _valid(run['first'] is bool && (!(run['first'] as bool) || e.passed));
        // Hỏng một ô mới mở không làm mất ván ở ô khác.
        run['opened'] = List<int>.from(run['opened'] as List)
            .where(entries.containsKey)
            .toList();
        AreaRun.restore(e, run);
        active = run;
      } on Object {
        active = null;
      }
    }
  }

  List<int> unlock(Iterable<int> ids, Progress p, int Function(int) seed) {
    final added = <int>[];
    final snapshot = p.encode(includeLevels: false);
    for (final id in ids) {
      if (entries.containsKey(id)) continue;
      entries[id] = AreaEntry(id, seed(id), snapshot);
      added.add(id);
    }
    return added;
  }

  // Khôi phục cả ô bị hỏng nếu các ô đã qua vẫn dẫn tới đó.
  void enter(Progress p, int Function(int) seed) {
    unlock(
      [
        1,
        2,
        for (final e in entries.values)
          if (e.passed) ...adjacentAreas(e.id),
      ],
      p,
      seed,
    );
  }

  bool reroll(int id, Progress p, int seed) {
    final e = entries[id];
    if (e == null ||
        e.passed ||
        current == id ||
        e.pending != null ||
        seed == e.seed) {
      return false;
    }
    entries.remove(id);
    unlock([id], p, (_) => seed);
    return true;
  }

  AreaRun start(int id, Progress p) {
    final e = entries[id]!;
    if (current == id) return AreaRun.restore(e, active!, effects: true);
    if (active != null || e.marks == null) throw StateError('Chưa thể vào khu');
    final snapshot = p.encode(includeLevels: false);
    final run = AreaRun(
      e.build(Progress.decode(snapshot, battleCopy: true)),
      effects: true,
    );
    active = {
      'id': id,
      'team': snapshot,
      'first': false,
      'opened': <int>[],
      'score': 0,
    };
    checkpoint(run);
    return run;
  }

  void checkpoint(AreaRun run) {
    final a = active!;
    if (run.arranging || run.board.tick == 0) a.addAll(run.checkpoint());
    a['score'] = max(score, run.score.total);
  }

  List<int> pass(AreaRun run, Progress p, int Function(int) seed) {
    final e = entries[current]!;
    if (e.passed || run.score.total < e.marks!.pass) return const [];
    e.passed = true;
    final added = unlock(adjacentAreas(e.id), p, seed);
    active!['first'] = true;
    active!['opened'] = added;
    checkpoint(run);
    return added;
  }

  AreaPay? settle(Progress p, DateTime now, {AreaRun? run}) {
    if (active == null) return null;
    final a = active!, e = entries[current]!;
    final points = max(score, run?.score.total ?? 0);
    final record = points > e.best;
    if (record) p.tally(now, {Quest.slay: 1});
    final result = (score: points, day: now.millisecondsSinceEpoch);
    final i = e.top.indexWhere((x) => x.score < points);
    final rank = i < 0 ? e.top.length : i;
    e.top.insert(rank, result);
    if (e.top.length > 5) e.top.removeLast();
    final waves = (run?.wave ?? a['wave'] as int) - 1;
    final first = a['first'] as bool;
    final reward = waves == 0
        ? 0
        : waves * (p.siege.spend(now) ? 15 : 5) + (first ? 60 : 0);
    if (waves > 0) p.command.battle(points >= e.marks!.pass);
    p.parts += reward;
    active = null;
    return (
      result: result,
      rank: rank < 5 ? rank : -1,
      parts: reward,
      record: record,
      opened: List<int>.from(a['opened'] as List),
      first: first,
    );
  }
}

class AreaMarks {
  const AreaMarks(
    this.seed,
    this.silver,
    this.fill,
    this.cleared,
    this.attempts, {
    this.region = 1,
    this.boss = false,
  });
  final int seed, silver, fill, cleared, attempts, region;
  final bool boss;
  int get pass =>
      (silver * (boss ? 55 : min(75, 65 + 3 * (region - 1))) / 100).round();
  int get gold => (silver * 1.2).round();
}
