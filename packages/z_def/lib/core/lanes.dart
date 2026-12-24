import 'dart:math';

import 'config.dart';
import 'rng.dart';

/// Phần bản đồ mà trận đấu và giao diện cần, chung cho sáu bản đồ rộng làm
/// sẵn và bản đồ nhiều đường tự sinh.
abstract interface class BattleMap {
  String get label;
  String get intro;
  List<Gate> get gates;
  bool rock(int column, int row);
  String gateName(int index);
  bool moatRow(int row);
  int get moatSlow;
  int? get push;
  List<int> nearestGates(int column);
}

typedef Cell = ({int column, int row});

enum LaneKind {
  snake('Một đường ngoằn ngoèo', 'Quái nối đuôi trên một đường dài.'),
  curves('Hai đường uốn lượn', 'Hai đường riêng, mỗi đường một cổng.'),
  folds('Hai đường gấp khúc', 'Hai đường nhiều khúc cua, mỗi đường một cổng.'),
  three('Ba đường', 'Ba đường, ba cổng. Chia tháp cho đủ.'),
  four('Bốn đường', 'Bốn lối vào, tháp giữa bàn đỡ được hai bên.'),
  merge('Hai đường nhập một', 'Quái từ hai phía dồn về một cổng.'),
  mergeThree('Ba đường nhập một', 'Quái từ ba phía dồn về một cổng.'),
  split('Một đường tách đôi', 'Quái vào chung rồi chia ra hai cổng.'),
  cross('Hai đường bắt chéo', 'Hai đường cắt nhau giữa bàn rồi đổi bên.'),
  loop('Tách ra rồi nhập lại', 'Hai nhánh vòng qua giữa bàn về một cổng.');

  const LaneKind(this.label, this.intro);
  final String label, intro;

  /// Phần trăm máu quái, cân bằng bot để không kiểu nào khó hẳn hơn.
  int get health => switch (this) {
    four => 82,
    folds => 88,
    curves || split => 92,
    three => 96,
    cross => 100,
    _ => 106,
  };
  int get gateCount => switch (this) {
    three => 3,
    four => 4,
    curves || folds || split || cross => 2,
    _ => 1,
  };
}

/// Bản đồ nhiều đường. Quái đi đất theo các ô của một đường từ hàng 1 tới
/// hàng 13, mọi ô còn lại là khối thép.
class LaneMap implements BattleMap {
  LaneMap(this.kind, List<List<Cell>> lanes, List<int> slots)
    : lanes = List.unmodifiable(lanes.map(List<Cell>.unmodifiable)),
      slots = List.unmodifiable(slots) {
    for (final lane in this.lanes) {
      _cells.addAll(lane);
    }
  }

  final LaneKind kind;
  final List<List<Cell>> lanes;

  /// Sáu ô tháp thường (bốn ở tường, hai cạnh khúc cua) rồi hai ô mở bằng
  /// Bệ tháp. Bài chỉ cho 4 ô dùng bốn ô đầu: ba ở tường, một giữa bàn.
  final List<int> slots;
  final _cells = <Cell>{};
  Set<Cell> get cells => _cells;

  @override
  String get label => kind.label;
  @override
  String get intro => kind.intro;
  @override
  bool rock(int column, int row) =>
      row >= 1 && row < wallRow && !_cells.contains((column: column, row: row));
  @override
  bool moatRow(int row) => false;
  @override
  int get moatSlow => 0;
  @override
  int? get push => null;

  @override
  late final List<Gate> gates = () {
    final ends = {for (final l in lanes) l.last.column}.toList()..sort();
    final share = 100 ~/ ends.length;
    return List<Gate>.unmodifiable([
      for (final (i, c) in ends.indexed)
        (
          left: c,
          right: c,
          share: i == 0 ? 100 - share * (ends.length - 1) : share,
        ),
    ]);
  }();

  @override
  String gateName(int index) => switch (gates.length) {
    1 => 'Cổng thép',
    2 => index == 0 ? 'Cổng trái' : 'Cổng phải',
    3 => const ['Cổng trái', 'Cổng giữa', 'Cổng phải'][index],
    _ => 'Cổng ${index + 1}',
  };

  @override
  List<int> nearestGates(int column) {
    int gap(Gate g) => (column - g.left).abs();
    final best = gates.map(gap).reduce(min);
    return [
      for (final (i, g) in gates.indexed)
        if (gap(g) == best) i,
    ];
  }

  /// Đường của quái vào ở cột này, chia đều bảy cột cho các đường.
  int laneAt(int column) => (column - 1) * lanes.length ~/ columns;
  int columnOf(int lane) =>
      (lane * columns + lanes.length - 1) ~/ lanes.length + 1;

  double get length => lanes.fold(0, (n, l) => n + l.length) / lanes.length;

  /// Đường quái đào đất: theo đường tới hàng 4, chui thẳng dưới khối thép
  /// rồi ngoi lên đúng đường ở hàng 11.
  List<Cell> tunnel(int lane) {
    final path = lanes[lane];
    final dive = path.indexWhere((c) => c.row == 4);
    final rise = path.indexWhere((c) => c.row == 11);
    final from = path[dive].column, to = path[rise].column;
    final step = to > from ? 1 : -1;
    return [
      ...path.take(dive + 1),
      for (var r = 5; r <= 7; r++) (column: from, row: r),
      if (from != to)
        for (var c = from + step; c != to + step; c += step)
          (column: c, row: 7),
      for (var r = 8; r <= 10; r++) (column: to, row: r),
      ...path.skip(rise),
    ];
  }

  // Lưu cả các ô để đổi bộ sinh sau này không làm đổi bài đã mở.
  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'lanes': [
      for (final l in lanes)
        [
          l.first.column,
          [
            for (var i = 1; i < l.length; i++)
              l[i].row > l[i - 1].row
                  ? 'd'
                  : l[i].column > l[i - 1].column
                  ? 'r'
                  : 'l',
          ].join(),
        ],
    ],
    'slots': slots,
  };

  factory LaneMap.read(Map<String, dynamic> data) {
    final lanes = <List<Cell>>[];
    for (final lane in data['lanes'] as List) {
      if (lane case [int start, String moves]) {
        final path = <Cell>[(column: start, row: 1)];
        for (final m in moves.split('')) {
          final (column: c, row: r) = path.last;
          path.add(switch (m) {
            'd' => (column: c, row: r + 1),
            'l' => (column: c - 1, row: r),
            'r' => (column: c + 1, row: r),
            _ => throw const FormatException('Sai đường'),
          });
        }
        lanes.add(path);
      } else {
        throw const FormatException('Sai đường');
      }
    }
    final map = LaneMap(
      LaneKind.values.byName(data['kind'] as String),
      lanes,
      (data['slots'] as List).cast<int>(),
    );
    if (!map.valid) throw const FormatException('Sai bản đồ');
    return map;
  }

  static List<Cell> _next(Cell c) => [
    (column: c.column + 1, row: c.row),
    (column: c.column - 1, row: c.row),
    (column: c.column, row: c.row + 1),
    (column: c.column, row: c.row - 1),
  ];

  bool get valid {
    if (lanes.isEmpty || lanes.length > 4 || slots.length != 8) return false;
    if (slots.toSet().length != 8) return false;
    for (final s in slots) {
      final row = slotRow(s), column = slotColumn(s);
      if (s < 1 || row < 1) return false;
      if (row == wallRow ? column == 4 : !rock(column, row)) return false;
    }
    final links = <(Cell, Cell)>{};
    for (final lane in lanes) {
      if (lane.first.row != 1 || lane.last.row != wallRow - 1) return false;
      if (lane.toSet().length != lane.length) return false;
      for (var i = 0; i < lane.length; i++) {
        final c = lane[i];
        if (c.column < 1 || c.column > columns) return false;
        if (c.row < 1 || c.row >= wallRow) return false;
        if (i == 0) continue;
        if (!_next(lane[i - 1]).contains(c)) return false;
        links
          ..add((lane[i - 1], c))
          ..add((c, lane[i - 1]));
      }
    }
    // Hai ô đường cạnh nhau mà không nối thì nhìn như đi tắt được.
    for (final c in _cells) {
      for (final n in _next(c)) {
        if (_cells.contains(n) && !links.contains((c, n))) return false;
      }
    }
    final sizes = lanes.map((l) => l.length);
    if (sizes.reduce(max) > 30) return false;
    return sizes.reduce(max) - sizes.reduce(min) <= 8;
  }

  /// Số ô của một đường nằm trong tầm ngắn nhất (rộng 3, sâu 7) của các ô tháp.
  int reach(int lane, Iterable<int> usable) => lanes[lane].where((c) {
    return usable.any((s) {
      final row = slotRow(s);
      final (top, bottom) = row == wallRow ? (7, 13) : (row - 4, row + 2);
      return (slotColumn(s) - c.column).abs() <= 1 &&
          c.row >= top &&
          c.row <= bottom;
    });
  }).length;

  static List<int>? _place(LaneKind kind, List<List<Cell>> lanes) {
    final cells = {for (final l in lanes) ...l};
    final ends = {for (final l in lanes) l.last.column}.toList()..sort();
    int near(int c) => ends.map((e) => (e - c).abs()).reduce(min);
    // Mỗi cổng một ô sát cạnh trước, rồi tới các ô gần cổng còn lại.
    final wall = <int>[];
    final free = [1, 2, 3, 5, 6, 7];
    for (final e in ends) {
      free.sort((a, b) {
        final d = (a - e).abs().compareTo((b - e).abs());
        return d != 0 ? d : a.compareTo(b);
      });
      wall.add(free.removeAt(0));
    }
    // Các ô còn lại trải ra hai cánh để đỡ quái bay, chúng không theo đường.
    while (wall.length < 4) {
      int gap(int c) => wall.map((w) => (w - c).abs()).reduce(min);
      free.sort((a, b) {
        final d = min(gap(b), 3).compareTo(min(gap(a), 3));
        if (d != 0) return d;
        final m = near(a).compareTo(near(b));
        return m != 0 ? m : a.compareTo(b);
      });
      wall.add(free.removeAt(0));
    }
    int score(int c, int r) => cells
        .where(
          (p) => (p.column - c).abs() <= 1 && p.row >= r - 4 && p.row <= r + 2,
        )
        .length;
    final spots = [
      for (var r = 4; r <= 11; r++)
        for (var c = 1; c <= columns; c++)
          if (!cells.contains((column: c, row: r)))
            (column: c, row: r, score: score(c, r)),
    ];
    spots.sort((a, b) {
      final d = b.score.compareTo(a.score);
      if (d != 0) return d;
      final m = (a.row - 8).abs().compareTo((b.row - 8).abs());
      return m != 0 ? m : a.column.compareTo(b.column);
    });
    final pads = <({int column, int row, int score})>[];
    for (final s in spots) {
      if (s.score < 4 || pads.length == 4) break;
      final gap = pads.length < 2 ? 4 : 2;
      if (pads.every(
        (p) => (p.column - s.column).abs() + (p.row - s.row).abs() >= gap,
      )) {
        pads.add(s);
      }
    }
    if (pads.length < 4) return null;
    final inner = [for (final p in pads) slotAt(p.column, p.row)];
    return [
      ...wall.take(2),
      inner[0],
      wall[2],
      inner[1],
      wall[3],
      ...inner.skip(2),
    ];
  }

  /// Cùng số bài và lượt đổi luôn ra cùng bản đồ. [gates] là số cổng nhiều
  /// nhất mà luật của bài cho phép.
  factory LaneMap.draw(int level, {int roll = 0, int gates = 4}) {
    final rng = SeededRng((level * 92821 + roll * 7349 + 57) & 0x7fffffff);
    final kinds = LaneKind.values.where((k) => k.gateCount <= gates).toList();
    // Đi hết các kiểu rồi mới lặp để hai bài gần nhau không trùng kiểu.
    final order = [...kinds];
    SeededRng(level ~/ kinds.length * 6151 + 19).shuffle(order);
    final kind = order[(level + roll) % order.length];
    while (true) {
      final lanes = _Sketch(rng).draw(kind);
      if (lanes == null) continue;
      final slots = _place(kind, lanes);
      if (slots == null) continue;
      final map = LaneMap(kind, lanes, slots);
      if (!map.valid) continue;
      final usable = map.slots.take(4);
      if ([for (var i = 0; i < lanes.length; i++) map.reach(i, usable)]
          .every((n) => n >= 6)) {
        return map;
      }
    }
  }
}

class _Sketch {
  _Sketch(this.rng);
  final SeededRng rng;
  static const bottom = wallRow - 1;
  int pick(int low, int high) => low + rng.nextInt(high - low + 1);

  static List<Cell> column(int c, int from, int to) => [
    for (var r = from; r <= to; r++) (column: c, row: r),
  ];

  static void slide(List<Cell> path, int to) {
    while (path.last.column != to) {
      final (column: c, row: r) = path.last;
      path.add((column: to > c ? c + 1 : c - 1, row: r));
    }
  }

  static void fall(List<Cell> path, int to) {
    while (path.last.row < to) {
      final (column: c, row: r) = path.last;
      path.add((column: c, row: r + 1));
    }
  }

  /// Đi xuống từ [from] tới [to], thỉnh thoảng chạy ngang trong dải cột.
  List<Cell> walk(int start, int from, int to, int low, int high, int turns) {
    final path = <Cell>[(column: start, row: from)];
    final rows = [for (var r = from + 1; r < to; r++) r];
    rng.shuffle(rows);
    final chosen = rows.take(turns).toList()..sort();
    var last = from - 1;
    for (final r in chosen) {
      if (r - last < 2) continue;
      last = r;
      fall(path, r);
      final c = path.last.column;
      final far = max(1, (high - low) ~/ 2);
      final options = [
        for (var k = low; k <= high; k++)
          if (k != c && (k - c).abs() >= far) k,
      ];
      if (options.isEmpty) continue;
      slide(path, options[rng.nextInt(options.length)]);
    }
    fall(path, to);
    return path;
  }

  List<List<Cell>>? draw(LaneKind kind) {
    switch (kind) {
      case LaneKind.snake:
        return [walk(pick(1, 7), 1, bottom, 1, 7, pick(4, 6))];
      case LaneKind.curves:
      case LaneKind.folds:
        int turns() => kind == LaneKind.curves ? pick(1, 2) : pick(3, 5);
        return [
          walk(pick(1, 3), 1, bottom, 1, 3, turns()),
          walk(pick(5, 7), 1, bottom, 5, 7, turns()),
        ];
      case LaneKind.three:
        return [
          walk(pick(1, 2), 1, bottom, 1, 2, pick(1, 4)),
          column(4, 1, bottom),
          walk(pick(6, 7), 1, bottom, 6, 7, pick(1, 4)),
        ];
      case LaneKind.four:
        // Mỗi cánh có thể nhập hai đường ở nửa dưới để bản đồ không lặp.
        List<List<Cell>> pair(int c) {
          final a = column(c, 1, bottom), b = column(c + 2, 1, bottom);
          if (rng.nextInt(3) == 0) return [a, b];
          final at = pick(6, 10), to = c + rng.nextInt(3);
          List<Cell> join(int from) {
            final path = column(from, 1, at);
            slide(path, to);
            fall(path, bottom);
            return path;
          }

          return [join(c), join(c + 2)];
        }

        return [...pair(1), ...pair(5)];
      case LaneKind.merge:
      case LaneKind.mergeThree:
        final three = kind == LaneKind.mergeThree;
        final at = pick(5, 8), to = three ? 4 : pick(2, 6);
        final left = walk(
          three ? 1 : pick(1, to - 1),
          1,
          at,
          1,
          three ? 2 : to - 1,
          pick(0, 2),
        );
        final right = walk(
          three ? 7 : pick(to + 1, 7),
          1,
          at,
          three ? 6 : to + 1,
          7,
          pick(0, 2),
        );
        slide(left, to);
        slide(right, to);
        final tail = walk(to, at, bottom, 1, 7, pick(0, 2)).skip(1);
        return [
          [...left, ...tail],
          if (three) [...column(4, 1, at), ...tail],
          [...right, ...tail],
        ];
      case LaneKind.split:
        final at = pick(4, 7), from = pick(3, 5);
        final head = column(from, 1, at);
        List<Cell> branch(int low, int high) {
          final path = [...head];
          final c = pick(low, high);
          slide(path, c);
          return [
            ...path,
            ...walk(c, at, bottom, low, high, pick(0, 2)).skip(1),
          ];
        }

        return [branch(1, from - 1), branch(from + 1, 7)];
      case LaneKind.cross:
        final at = pick(6, 8);
        final a = walk(pick(1, 2), 1, at, 1, 2, pick(0, 1));
        slide(a, pick(6, 7));
        final a2 = walk(a.last.column, at, bottom, 6, 7, pick(0, 1)).skip(1);
        final b = walk(pick(6, 7), 1, at - 2, 6, 7, pick(0, 1));
        slide(b, 4);
        fall(b, at + 2);
        slide(b, pick(1, 2));
        fall(b, bottom);
        return [
          [...a, ...a2],
          b,
        ];
      case LaneKind.loop:
        final c = pick(3, 5), top = pick(2, 4), end = pick(8, 10);
        final tail = walk(c, end, bottom, 1, 7, pick(0, 1)).skip(1).toList();
        List<Cell> side(int to) {
          final path = column(c, 1, top);
          slide(path, to);
          fall(path, end);
          slide(path, c);
          return [...path, ...tail];
        }

        return [side(pick(1, c - 1)), side(pick(c + 1, 7))];
    }
  }
}
