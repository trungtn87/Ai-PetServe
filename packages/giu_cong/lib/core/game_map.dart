import 'dart:math' as math;

import 'config.dart';

/// Ô trên lưới: cột [c] từ trái sang, hàng [r] từ trên xuống.
class Cell {
  const Cell(this.c, this.r);

  final int c;
  final int r;

  double get cx => c + 0.5;
  double get cy => r + 0.5;

  bool isNeighbor(Cell other) => (c - other.c).abs() + (r - other.r).abs() == 1;

  static Cell fromJson(Object? json) {
    final list = json! as List;
    return Cell((list[0] as num).toInt(), (list[1] as num).toInt());
  }

  List<int> toJson() => [c, r];

  @override
  bool operator ==(Object other) =>
      other is Cell && other.c == c && other.r == r;

  @override
  int get hashCode => c * 1000 + r;

  @override
  String toString() => '($c,$r)';
}

class Point {
  const Point(this.x, this.y);

  final double x;
  final double y;

  double distanceTo(Point other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}

/// Vai trò ô xây theo vị trí trên bàn, để mang đội hình sang map khác.
///
/// Phía A là nửa có cửa A (bên trái), phía B là nửa có cửa B (bên phải),
/// giữa là hai cột 3–4. "Cửa" là hàng 0–4, "lõi" là hàng 5–9.
enum SlotRole { aGate, aCore, bGate, bCore, midGate, midCore }

extension SlotRoleCode on SlotRole {
  String get code => const {
        SlotRole.aGate: 'A-cua',
        SlotRole.aCore: 'A-loi',
        SlotRole.bGate: 'B-cua',
        SlotRole.bCore: 'B-loi',
        SlotRole.midGate: 'giua-cua',
        SlotRole.midCore: 'giua-loi',
      }[this]!;

  String get label => const {
        SlotRole.aGate: 'cánh A gần cửa',
        SlotRole.aCore: 'cánh A gần lõi',
        SlotRole.bGate: 'cánh B gần cửa',
        SlotRole.bCore: 'cánh B gần lõi',
        SlotRole.midGate: 'giữa gần cửa',
        SlotRole.midCore: 'giữa gần lõi',
      }[this]!;

  bool get nearCore =>
      this == SlotRole.aCore || this == SlotRole.bCore || this == SlotRole.midCore;

  /// Thứ tự ô thay thế khi ô cùng vai trò đã hết: cùng phía khác tầng,
  /// rồi giữa, rồi phía bên kia.
  List<SlotRole> get fallbacks {
    switch (this) {
      case SlotRole.aGate:
        return [SlotRole.aCore, SlotRole.midGate, SlotRole.midCore, SlotRole.bGate, SlotRole.bCore];
      case SlotRole.aCore:
        return [SlotRole.aGate, SlotRole.midCore, SlotRole.midGate, SlotRole.bCore, SlotRole.bGate];
      case SlotRole.bGate:
        return [SlotRole.bCore, SlotRole.midGate, SlotRole.midCore, SlotRole.aGate, SlotRole.aCore];
      case SlotRole.bCore:
        return [SlotRole.bGate, SlotRole.midCore, SlotRole.midGate, SlotRole.aCore, SlotRole.aGate];
      case SlotRole.midGate:
        return [SlotRole.midCore, SlotRole.aGate, SlotRole.bGate, SlotRole.aCore, SlotRole.bCore];
      case SlotRole.midCore:
        return [SlotRole.midGate, SlotRole.aCore, SlotRole.bCore, SlotRole.aGate, SlotRole.bGate];
    }
  }

  static SlotRole parse(String value) {
    for (final role in SlotRole.values) {
      if (role.code == value) return role;
    }
    throw FormatException('Vai trò ô xây không hợp lệ: $value');
  }

  /// Vai trò đúng theo luật vị trí, để bộ kiểm tra map đối chiếu.
  static SlotRole fromCell(Cell cell, int cols, int rows) {
    final midLeft = cols ~/ 2 - 1;
    final midRight = cols ~/ 2;
    final gateSide = cell.r < rows ~/ 2;
    if (cell.c < midLeft) return gateSide ? SlotRole.aGate : SlotRole.aCore;
    if (cell.c > midRight) return gateSide ? SlotRole.bGate : SlotRole.bCore;
    return gateSide ? SlotRole.midGate : SlotRole.midCore;
  }
}

class BuildSlot {
  const BuildSlot({required this.id, required this.cell, required this.role});

  final String id;
  final Cell cell;
  final SlotRole role;

  Point get center => Point(cell.cx, cell.cy);

  factory BuildSlot.fromJson(Map<String, Object?> json) => BuildSlot(
        id: json['id']! as String,
        cell: Cell.fromJson(json['cell']),
        role: SlotRoleCode.parse(json['role']! as String),
      );
}

class SpawnGroup {
  const SpawnGroup(this.type, this.count);

  final RobotType type;
  final int count;

  factory SpawnGroup.fromJson(Map<String, Object?> json) => SpawnGroup(
        parseRobotType(json['type']! as String),
        (json['count']! as num).toInt(),
      );
}

/// Kiểu phương án của AI.
enum PlanKind { focus, split, armorBehindFast }

PlanKind parsePlanKind(String value) {
  for (final kind in PlanKind.values) {
    if (kind.name == value) return kind;
  }
  throw FormatException('Kiểu phương án không hợp lệ: $value');
}

/// Một phương án AI soạn sẵn cho một đợt.
class WavePlan {
  const WavePlan({
    required this.id,
    required this.kind,
    required this.aim,
    required this.label,
    required this.lanes,
  });

  final String id;
  final PlanKind kind;

  /// Cánh nhắm tới: [Lane.a], [Lane.b], hoặc null nếu chia đều.
  final Lane? aim;
  final String label;
  final Map<Lane, List<SpawnGroup>> lanes;

  int cost(GameConfig config) {
    var total = 0;
    for (final groups in lanes.values) {
      for (final group in groups) {
        total += config.robot(group.type).cost * group.count;
      }
    }
    return total;
  }

  int count(Lane lane, [RobotType? type]) {
    var total = 0;
    for (final group in lanes[lane] ?? const <SpawnGroup>[]) {
      if (type == null || group.type == type) total += group.count;
    }
    return total;
  }

  factory WavePlan.fromJson(Map<String, Object?> json) {
    final lanesJson = json['lanes']! as Map<String, Object?>;
    final aim = json['aim']! as String;
    return WavePlan(
      id: json['id']! as String,
      kind: parsePlanKind(json['kind']! as String),
      aim: aim == 'both' ? null : LaneName.parse(aim),
      label: json['label']! as String,
      lanes: {
        for (final entry in lanesJson.entries)
          LaneName.parse(entry.key): [
            for (final group in entry.value! as List)
              SpawnGroup.fromJson(group as Map<String, Object?>),
          ],
      },
    );
  }
}

/// Lý do ghi sẵn: đội hình tốt nhất của map [fromMap] mang sang map này
/// sẽ mất máu chủ yếu ở [lane] (và ở [wave] nếu có ghi).
class WeakExpectation {
  const WeakExpectation({
    required this.fromMap,
    required this.lane,
    required this.text,
    this.wave,
  });

  final String fromMap;
  final Lane lane;

  /// Đợt, đếm từ 1.
  final int? wave;
  final String text;

  factory WeakExpectation.fromJson(Map<String, Object?> json) =>
      WeakExpectation(
        fromMap: json['from']! as String,
        lane: LaneName.parse(json['lane']! as String),
        wave: (json['wave'] as num?)?.toInt(),
        text: json['text']! as String,
      );
}

/// Đường robot đi, theo tâm các ô liên tiếp.
class PathGeometry {
  PathGeometry(this.cells) : length = (cells.length - 1).toDouble();

  final List<Cell> cells;

  /// Tổng độ dài tính bằng ô, từ tâm ô cửa tới tâm ô lõi.
  final double length;

  Point pointAt(double dist) {
    if (dist <= 0) return Point(cells.first.cx, cells.first.cy);
    if (dist >= length) return Point(cells.last.cx, cells.last.cy);
    final i = dist.floor();
    final f = dist - i;
    final a = cells[i];
    final b = cells[i + 1];
    return Point(a.cx + (b.cx - a.cx) * f, a.cy + (b.cy - a.cy) * f);
  }

  /// Số ô của đường có tâm nằm trong tầm [range] từ [center].
  int cellsInRange(Point center, double range) {
    var count = 0;
    for (final cell in cells) {
      if (Point(cell.cx, cell.cy).distanceTo(center) <= range) count++;
    }
    return count;
  }
}

class GameMap {
  GameMap({
    required this.id,
    required this.name,
    required this.order,
    required this.cols,
    required this.rows,
    required this.gates,
    required this.core,
    required this.paths,
    required this.slots,
    required this.waves,
    required this.winHint,
    required this.weakAgainst,
  }) : geometry = {
          for (final entry in paths.entries) entry.key: PathGeometry(entry.value),
        };

  final String id;
  final String name;
  final int order;
  final int cols;
  final int rows;
  final Map<Lane, Cell> gates;
  final List<Cell> core;
  final Map<Lane, List<Cell>> paths;
  final List<BuildSlot> slots;

  /// Mỗi đợt một danh sách phương án: đợt 1 có một, các đợt sau có hai.
  final List<List<WavePlan>> waves;
  final String winHint;
  final List<WeakExpectation> weakAgainst;
  final Map<Lane, PathGeometry> geometry;

  BuildSlot slot(String id) => slots.firstWhere((s) => s.id == id);

  BuildSlot? slotAt(Cell cell) {
    for (final slot in slots) {
      if (slot.cell == cell) return slot;
    }
    return null;
  }

  /// Cánh có đường đi qua ô này (có thể cả hai ở chỗ giao).
  Set<Lane> lanesAt(Cell cell) => {
        for (final entry in paths.entries)
          if (entry.value.contains(cell)) entry.key,
      };

  WeakExpectation? expectationFrom(String mapId) {
    for (final e in weakAgainst) {
      if (e.fromMap == mapId) return e;
    }
    return null;
  }

  factory GameMap.fromJson(Map<String, Object?> json) {
    final gatesJson = json['gates']! as Map<String, Object?>;
    final pathsJson = json['paths']! as Map<String, Object?>;
    return GameMap(
      id: json['id']! as String,
      name: json['name']! as String,
      order: (json['order']! as num).toInt(),
      cols: (json['cols']! as num).toInt(),
      rows: (json['rows']! as num).toInt(),
      gates: {
        for (final entry in gatesJson.entries)
          LaneName.parse(entry.key): Cell.fromJson(entry.value),
      },
      core: [for (final c in json['core']! as List) Cell.fromJson(c)],
      paths: {
        for (final entry in pathsJson.entries)
          LaneName.parse(entry.key): [
            for (final c in entry.value! as List) Cell.fromJson(c),
          ],
      },
      slots: [
        for (final s in json['slots']! as List)
          BuildSlot.fromJson(s as Map<String, Object?>),
      ],
      waves: [
        for (final w in json['waves']! as List)
          [
            for (final p in (w as Map<String, Object?>)['plans']! as List)
              WavePlan.fromJson(p as Map<String, Object?>),
          ],
      ],
      winHint: json['winHint']! as String,
      weakAgainst: [
        for (final e in (json['weakAgainst'] as List?) ?? const [])
          WeakExpectation.fromJson(e as Map<String, Object?>),
      ],
    );
  }
}
