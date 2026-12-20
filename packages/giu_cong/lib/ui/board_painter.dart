import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/game.dart';
import '../core/game_map.dart';
import 'palette.dart';

/// Vẽ cả bàn 8×10 bằng một CustomPainter: lưới, đường, ô xây, tháp, robot,
/// lõi và hiệu ứng bắn. Không dùng ảnh.
class BoardPainter extends CustomPainter {
  BoardPainter({
    required this.game,
    required this.alpha,
    required this.highlightBuild,
    this.selectedSlot,
    this.previewType,
    this.textStyle = const TextStyle(),
    super.repaint,
  });

  final Game game;

  /// Phần nhịp đã trôi (0–1), để nội suy vị trí robot.
  final double alpha;

  /// Làm sáng các ô xây còn trống (đang chọn tháp và đủ điện).
  final bool highlightBuild;
  final String? selectedSlot;
  final TowerType? previewType;

  /// Kiểu chữ của app (họ chữ), dùng cho số trên lõi và nhãn cửa.
  final TextStyle textStyle;

  GameMap get map => game.map;
  GameConfig get config => game.config;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(size.width / map.cols, size.height / map.rows);
    canvas.save();
    canvas.translate((size.width - cell * map.cols) / 2, (size.height - cell * map.rows) / 2);
    Offset at(Point p) => Offset(p.x * cell, p.y * cell);

    _grid(canvas, cell);
    _paths(canvas, cell, at);
    _slots(canvas, cell);
    _core(canvas, cell);
    _ranges(canvas, cell);
    for (final tower in game.towers) {
      _tower(canvas, at(tower.slot.center), cell, tower.type);
    }
    _effects(canvas, cell, at);
    for (final robot in game.robots) {
      _robot(canvas, cell, at, robot);
    }
    canvas.restore();
  }

  void _grid(Canvas canvas, double cell) {
    final rect = Rect.fromLTWH(0, 0, cell * map.cols, cell * map.rows);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.25)),
      Paint()..color = const Color(0xFF0D1424),
    );
    final line = Paint()
      ..color = GcColors.grid
      ..strokeWidth = 1;
    for (var c = 1; c < map.cols; c++) {
      canvas.drawLine(Offset(c * cell, 0), Offset(c * cell, rect.height), line);
    }
    for (var r = 1; r < map.rows; r++) {
      canvas.drawLine(Offset(0, r * cell), Offset(rect.width, r * cell), line);
    }
  }

  bool _laneIsMain(Lane lane) {
    final plan = game.currentPlan.plan;
    if (plan.aim == null) return (plan.lanes[lane] ?? const []).isNotEmpty;
    return plan.aim == lane;
  }

  void _paths(Canvas canvas, double cell, Offset Function(Point) at) {
    for (final lane in Lane.values) {
      final cells = map.paths[lane]!;
      final path = Path();
      for (var i = 0; i < cells.length; i++) {
        final o = Offset(cells[i].cx * cell, cells[i].cy * cell);
        if (i == 0) {
          path.moveTo(o.dx, cell * 0.1);
          path.lineTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      final main = _laneIsMain(lane);
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = cell * 0.62
        ..color = GcColors.enemy.withValues(alpha: main ? 0.16 : 0.07);
      canvas.drawPath(path, glow);
      final core = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = main ? cell * 0.08 : cell * 0.05
        ..color = GcColors.enemy.withValues(alpha: main ? 0.95 : 0.45);
      if (main) {
        canvas.drawPath(path, core);
      } else {
        _dashed(canvas, path, core, cell * 0.22, cell * 0.16);
      }
      // Mũi tên chỉ hướng đi, mỗi 2 ô.
      final arrow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.05
        ..strokeCap = StrokeCap.round
        ..color = GcColors.enemy.withValues(alpha: main ? 0.95 : 0.4);
      final geometry = map.geometry[lane]!;
      for (var d = 1.5; d < geometry.length - 0.5; d += 2) {
        final p = at(geometry.pointAt(d));
        final q = at(geometry.pointAt(d + 0.05));
        final angle = math.atan2(q.dy - p.dy, q.dx - p.dx);
        final s = cell * 0.13;
        Offset rot(double dx, double dy) => Offset(
              p.dx + dx * math.cos(angle) - dy * math.sin(angle),
              p.dy + dx * math.sin(angle) + dy * math.cos(angle),
            );
        canvas.drawLine(rot(-s, -s), rot(0, 0), arrow);
        canvas.drawLine(rot(-s, s), rot(0, 0), arrow);
      }
      // Nhãn cửa.
      final gate = map.gates[lane]!;
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(gate.cx * cell, cell * 0.08), width: cell * 0.9, height: cell * 0.2),
        Radius.circular(cell * 0.1),
      );
      canvas.drawRRect(pill, Paint()..color = GcColors.enemy.withValues(alpha: main ? 0.9 : 0.5));
      _text(canvas, lane.code, Offset(gate.cx * cell, cell * 0.08), cell * 0.16, const Color(0xFF2A0A12), bold: true);
    }
  }

  void _dashed(Canvas canvas, Path path, Paint paint, double dash, double gap) {
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, math.min(d + dash, metric.length)), paint);
        d += dash + gap;
      }
    }
  }

  void _slots(Canvas canvas, double cell) {
    for (final slot in map.slots) {
      if (game.towerAt(slot.id) != null) continue;
      final rect = Rect.fromCenter(
        center: Offset(slot.cell.cx * cell, slot.cell.cy * cell),
        width: cell * 0.72,
        height: cell * 0.72,
      );
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.14));
      final lit = highlightBuild || slot.id == selectedSlot;
      canvas.drawRRect(
        rrect,
        Paint()..color = (lit ? GcColors.pulse : GcColors.textMuted).withValues(alpha: lit ? 0.10 : 0.05),
      );
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = (lit ? GcColors.pulse : GcColors.textMuted).withValues(alpha: lit ? 0.7 : 0.35);
      _dashed(canvas, Path()..addRRect(rrect), border, cell * 0.1, cell * 0.07);
      final plus = Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = (lit ? GcColors.pulse : GcColors.textMuted).withValues(alpha: lit ? 0.8 : 0.45);
      final c = rect.center;
      final s = cell * 0.1;
      canvas.drawLine(c - Offset(s, 0), c + Offset(s, 0), plus);
      canvas.drawLine(c - Offset(0, s), c + Offset(0, s), plus);
    }
  }

  void _core(Canvas canvas, double cell) {
    var x = 0.0;
    var y = 0.0;
    for (final c in map.core) {
      x += c.cx;
      y += c.cy;
    }
    final center = Offset(x / map.core.length * cell, y / map.core.length * cell);
    final r = cell * 0.48;
    final hex = _polygon(center, r, 6, -math.pi / 2);
    final health = game.coreHp / config.coreHp;
    canvas.drawCircle(
      center,
      r * 1.4,
      Paint()
        ..color = GcColors.core.withValues(alpha: 0.10 + 0.20 * health)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.25),
    );
    canvas.drawPath(hex, Paint()..color = const Color(0xFF0F3B2E));
    canvas.drawPath(
      hex,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.06
        ..color = GcColors.core,
    );
    _text(canvas, '${game.coreHp}', center, cell * 0.3, GcColors.text, bold: true);
  }

  void _ranges(Canvas canvas, double cell) {
    final slotId = selectedSlot;
    if (slotId == null) return;
    final slot = map.slot(slotId);
    final tower = game.towerAt(slotId);
    final type = tower?.type ?? previewType;
    if (type == null) return;
    final spec = config.tower(type);
    final center = Offset(slot.cell.cx * cell, slot.cell.cy * cell);
    final color = GcColors.tower(type);
    canvas.drawCircle(center, spec.range * cell, Paint()..color = color.withValues(alpha: 0.10));
    _dashed(
      canvas,
      Path()..addOval(Rect.fromCircle(center: center, radius: spec.range * cell)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: 0.7),
      cell * 0.12,
      cell * 0.08,
    );
    if (tower == null) _tower(canvas, center, cell, type, ghost: true);
  }

  void _tower(Canvas canvas, Offset c, double cell, TowerType type, {bool ghost = false}) {
    final color = GcColors.tower(type).withValues(alpha: ghost ? 0.5 : 1);
    final rect = Rect.fromCenter(center: c, width: cell * 0.72, height: cell * 0.72);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.16));
    canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: ghost ? 0.08 : 0.16));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.05
        ..color = color,
    );
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.05
      ..strokeCap = StrokeCap.round
      ..color = color;
    switch (type) {
      case TowerType.pulse:
        canvas.drawCircle(c + Offset(0, cell * 0.06), cell * 0.12, fill);
        canvas.drawLine(c + Offset(0, cell * 0.02), c - Offset(0, cell * 0.2), stroke);
      case TowerType.slow:
        canvas.drawCircle(c, cell * 0.2, stroke);
        canvas.drawCircle(c, cell * 0.07, fill);
      case TowerType.cannon:
        canvas.drawPath(_polygon(c, cell * 0.2, 6, 0), fill);
        canvas.drawCircle(c, cell * 0.07, Paint()..color = const Color(0xFF2A1405));
    }
  }

  void _effects(Canvas canvas, double cell, Offset Function(Point) at) {
    final now = game.totalTicks - 1 + alpha;
    final rate = config.tickRate;
    for (final e in game.effects) {
      final age = (now - e.tick) / rate;
      final color = GcColors.tower(e.towerType);
      if (e.splash > 0) {
        if (age < 0 || age > 0.3) continue;
        final t = age / 0.3;
        canvas.drawCircle(
          at(e.to),
          e.splash * cell * (0.4 + 0.6 * t),
          Paint()..color = color.withValues(alpha: 0.35 * (1 - t)),
        );
        canvas.drawCircle(
          at(e.to),
          e.splash * cell * (0.4 + 0.6 * t),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: 0.9 * (1 - t)),
        );
      } else {
        if (age < 0 || age > 0.1) continue;
        final t = age / 0.1;
        canvas.drawLine(
          at(e.from),
          at(e.to),
          Paint()
            ..strokeWidth = cell * 0.06
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: 1 - t),
        );
      }
    }
  }

  void _robot(Canvas canvas, double cell, Offset Function(Point) at, Robot robot) {
    final geometry = map.geometry[robot.lane]!;
    final dist = robot.prevDist + (robot.dist - robot.prevDist) * alpha;
    final c = at(geometry.pointAt(dist));
    final spec = config.robot(robot.type);
    final color = GcColors.robot(robot.type);
    final r = cell * (robot.type == RobotType.armored ? 0.2 : 0.16);
    if (robot.slowed) {
      canvas.drawCircle(
        c,
        r * 1.7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = GcColors.slow.withValues(alpha: 0.8),
      );
    }
    final fill = Paint()..color = color;
    switch (robot.type) {
      case RobotType.normal:
        canvas.drawCircle(c, r, fill);
      case RobotType.fast:
        canvas.drawPath(_polygon(c, r * 1.25, 3, -math.pi / 2), fill);
      case RobotType.armored:
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 2, height: r * 2),
          Radius.circular(r * 0.3),
        );
        canvas.drawRRect(rect, fill);
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFFB3C1),
        );
    }
    // Thanh máu.
    final w = cell * 0.4;
    final top = c - Offset(w / 2, r + cell * 0.14);
    canvas.drawRect(Rect.fromLTWH(top.dx, top.dy, w, cell * 0.05), Paint()..color = const Color(0x66FFFFFF));
    canvas.drawRect(
      Rect.fromLTWH(top.dx, top.dy, w * (robot.hp / spec.hp).clamp(0, 1), cell * 0.05),
      Paint()..color = GcColors.text,
    );
  }

  Path _polygon(Offset c, double r, int sides, double start) {
    final path = Path();
    for (var i = 0; i < sides; i++) {
      final a = start + i * 2 * math.pi / sides;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  void _text(Canvas canvas, String text, Offset center, double size, Color color, {bool bold = false}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: textStyle.merge(gcNumbers).copyWith(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  }

  @override
  bool shouldRepaint(BoardPainter oldDelegate) => true;
}

/// Đổi điểm chạm trên bàn thành ô (cột, hàng), hoặc null nếu ngoài bàn.
Cell? cellAt(Offset local, Size size, GameMap map) {
  final cell = math.min(size.width / map.cols, size.height / map.rows);
  final dx = (size.width - cell * map.cols) / 2;
  final dy = (size.height - cell * map.rows) / 2;
  final c = ((local.dx - dx) / cell).floor();
  final r = ((local.dy - dy) / cell).floor();
  if (c < 0 || r < 0 || c >= map.cols || r >= map.rows) return null;
  return Cell(c, r);
}
