import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/catalog.dart';
import '../core/game.dart';
import 'palette.dart';
import 'evolution_view.dart';

/// Tất cả tọa độ chạm và vẽ dùng chung hình chữ nhật 7 × 14.
class BoardPainter extends CustomPainter {
  BoardPainter(this.game, this.selected, this.preview, this.textStyle);
  final Game game;
  final int? selected;
  final TowerType preview;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / columns, h = size.height / wallRow;
    final cell = math.min(w, h);
    Offset center(int c, int r) => Offset((c - .5) * w, (r - .5) * h);
    final board = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(board, const Radius.circular(14)));
    canvas.drawRect(
      board,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [GcColors.soil, GcColors.grass, GcColors.panel],
          stops: [0, .22, 1],
        ).createShader(board),
    );
    final grid = Paint()
      ..color = const Color(0x33b1c688)
      ..strokeWidth = 1;
    for (var c = 1; c < columns; c++) {
      canvas.drawLine(Offset(c * w, 0), Offset(c * w, size.height), grid);
    }
    for (var r = 1; r < wallRow; r++) {
      canvas.drawLine(Offset(0, r * h), Offset(size.width, r * h), grid);
      for (var c = 1; c < columns; c++) {
        if ((r * 7 + c * 3) % 5 == 0) {
          final p = Offset(c * w, r * h);
          for (final dx in [-4.0, 0.0, 4.0]) {
            canvas.drawLine(
              p,
              p + Offset(dx, dx == 0 ? -7 : -4),
              Paint()
                ..color = const Color(0x665ea85e)
                ..strokeWidth = 2,
            );
          }
        }
      }
    }
    for (var c = 1; c <= columns; c++) {
      final x = (c - .5) * w;
      final paint = Paint()
        ..color = GcColors.enemy.withValues(alpha: .72)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      canvas.drawPath(
        Path()
          ..moveTo(x - cell * .15, h * .2)
          ..relativeLineTo(cell * .15, cell * .09)
          ..relativeLineTo(cell * .15, -cell * .09),
        paint,
      );
    }
    final slot = selected;
    if (slot != null) {
      final tower = game.at(slot) ?? game.preview(slot, preview);
      final type = tower.type;
      final color = GcColors.tower(type);
      final area = Rect.fromLTRB(
        math.max(0, (tower.left - 1) * w),
        (tower.top - 1) * h,
        math.min(size.width, tower.right * w),
        tower.bottom * h,
      );
      canvas.drawRect(area, Paint()..color = color.withValues(alpha: .12));
      canvas.drawRect(
        area.deflate(1),
        Paint()
          ..color = color
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }
    for (final mark in game.traces) {
      final fade = 1 - (game.tick - mark.tick) / 9;
      final p = Offset((mark.column - .5) * w, mark.y.clamp(.35, 12.65) * h);
      for (final dx in [-.12, 0.0, .12]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: p + Offset(dx, dx == 0 ? -.06 : .04) * cell,
            width: cell * .1,
            height: cell * .065,
          ),
          Paint()..color = GcColors.cannon.withValues(alpha: fade * .7),
        );
      }
    }
    for (final r in game.robots) {
      final point = robotCenter(r, size);
      _robot(canvas, cell, point, r);
      if (slot != null && game.at(slot)?.focus == r.id) {
        canvas.drawCircle(
          point,
          cell * .37,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = GcColors.energy,
        );
      }
    }
    for (final e in game.shots) {
      final target = Offset((e.column - .5) * w, e.y.clamp(.35, 12.65) * h);
      final age = (game.tick - e.tick) / 10;
      final module = game.loadout.modules[e.type];
      final tint = module == null ? null : Module.values.byName(module).color;
      final color = GcColors.tower(e.type);
      final origin = center(slotColumn(e.from), slotRow(e.from));
      final trail = tint == null ? color : Color(tint);
      if (e.type != TowerType.beam && e.type != TowerType.coil) {
        final p = Offset.lerp(origin, target, math.min(1, age * 1.6))!;
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate((target - origin).direction);
        canvas.scale(cell / 100);
        final a = _Art(canvas, 1 - age);
        a.line([-28, 0, 0, 0], trail, 3);
        switch (e.type) {
          case TowerType.gun:
            a.shape([-11, -6, 17, 0, -11, 6, -5, 0], color);
          case TowerType.cannon:
            canvas.drawPath(
              _polygon(Offset.zero, 12, 7, age * 5),
              a.fill(GcColors.cannon),
            );
            a.oval(-2, -4, 5, 3, GcColors.text);
          case TowerType.mortar:
            a.shape([-32, 0, 0, -13, 8, 0, 0, 13], color);
            a.oval(0, 0, 13, 13, color);
            a.oval(3, 0, 8, 8, GcColors.energy);
          case TowerType.antiAir:
            for (final y in [-9.0, 0.0, 9.0]) {
              canvas.drawPath(
                Path()
                  ..moveTo(-26, y)
                  ..quadraticBezierTo(18, y + 7, 12, y - 5),
                a.fill(color)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4,
              );
            }
          default:
            break;
        }
        canvas.restore();
      }
      if (e.type == TowerType.coil) {
        final from = origin;
        final bolt = Path()..moveTo(from.dx, from.dy);
        for (int i = 1; i <= 6; i++) {
          final p = Offset.lerp(from, target, i / 6)!;
          bolt.lineTo(
            p.dx + (i == 6 ? 0 : (i.isOdd ? 1 : -1) * cell * .095),
            p.dy,
          );
        }
        canvas.drawPath(
          bolt,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: 1 - age),
        );
      } else if (e.type == TowerType.cannon || e.type == TowerType.mortar) {
        if (age < .5) continue;
        final radius = cell * e.radius * age;
        for (int i = 0; i < 6; i++) {
          final a = math.pi * i / 3;
          final chip = target + Offset(math.cos(a), math.sin(a)) * radius;
          canvas.drawPath(
            _polygon(chip, cell * .07, 5, a),
            Paint()..color = trail.withValues(alpha: 1 - age),
          );
        }
        canvas.drawCircle(
          target,
          radius,
          Paint()..color = color.withValues(alpha: .3 * (1 - age)),
        );
        canvas.drawCircle(
          target,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: 1 - age),
        );
      } else if (e.type == TowerType.beam && age == 0) {
        final start = Offset(target.dx, origin.dy - h * .4);
        final beam = Paint()
          ..color = color
          ..strokeWidth = 2.5;
        canvas.drawLine(origin, start, beam);
        canvas.drawLine(start, Offset(start.dx, 0), beam);
        canvas.drawLine(
          start,
          Offset(start.dx, 0),
          beam
            ..color = trail.withValues(alpha: .22)
            ..strokeWidth = 7,
        );
      }
    }
    for (final row in [game.strikeRow, game.secondRow].nonNulls) {
      canvas.drawRect(
        Rect.fromLTWH(0, (row - 1) * h, size.width, h),
        Paint()..color = GcColors.slow.withValues(alpha: .5),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 13 * h, size.width, h),
      Paint()..color = GcColors.soil,
    );
    for (int row = 0; row < 2; row++) {
      for (int i = -1; i < columns; i++) {
        final brick = Rect.fromLTWH(
          (i + row * .5) * w + 1,
          (13 + row * .5) * h + 1,
          w - 2,
          h * .5 - 2,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(brick, const Radius.circular(4)),
          Paint()..color = GcColors.stone,
        );
        canvas.drawLine(
          brick.topLeft + const Offset(4, 2),
          brick.topRight + const Offset(-4, 2),
          Paint()
            ..color = const Color(0x55fff5d9)
            ..strokeWidth = 2,
        );
      }
    }
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        13 * h,
        size.width * game.wall / game.maxWall,
        3 + (game.maxWall - wallHp) / 100,
      ),
      Paint()..color = GcColors.core,
    );
    final core = center(4, 14);
    canvas.drawPath(
      _polygon(core, cell * .41, 6, math.pi / 2),
      Paint()..color = GcColors.core,
    );
    _text(canvas, 'Z', core, cell * .44, GcColors.background, bold: true);
    for (final c in game.positions) {
      final p = center(slotColumn(c), slotRow(c));
      final t = game.at(c);
      if (c == slot) {
        canvas.drawRect(
          Rect.fromCenter(center: p, width: w - 3, height: h - 3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = GcColors.text,
        );
      }
      if (t == null) {
        if (c == slot) {
          _tower(canvas, p, cell, game.preview(c, preview), ghost: true);
        } else {
          canvas.drawCircle(p, cell * .22, Paint()..color = GcColors.soil);
          final plus = Paint()
            ..color = GcColors.text
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            p - Offset(cell * .13, 0),
            p + Offset(cell * .13, 0),
            plus,
          );
          canvas.drawLine(
            p - Offset(0, cell * .13),
            p + Offset(0, cell * .13),
            plus,
          );
        }
      } else {
        _tower(canvas, p, cell, t, ghost: t.offline > 0);
        final bar = Paint()
          ..strokeWidth = cell * .06
          ..strokeCap = StrokeCap.round
          ..color = GcColors.energy;
        for (int i = 0; i < t.battleLevel; i++) {
          final start =
              p +
              Offset(
                (i - (t.battleLevel - 1) / 2) * cell * .19 - cell * .06,
                cell * .31,
              );
          canvas.drawLine(start, start + Offset(cell * .12, 0), bar);
        }
        if (t.comboUntil > game.tick) {
          final badge = p - Offset(cell * .31, cell * .31);
          canvas.drawCircle(
            badge,
            cell * .19,
            Paint()..color = GcColors.background,
          );
          for (final sign in [-1, 1]) {
            canvas.drawCircle(
              badge + Offset(sign * cell * .055, 0),
              cell * .083,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..color = GcColors.core,
            );
          }
        }
        if (t.module case final m?) {
          final paint = Paint()..color = Color(m.color);
          canvas.drawCircle(
            p + Offset(cell * .29, -cell * .29),
            cell * .078,
            paint,
          );
          if (t.type == TowerType.ice) {
            paint.color = paint.color.withValues(alpha: .65);
            for (final r in game.robots.where(
              (r) => r.chilling == t && r.slowed,
            )) {
              canvas.drawCircle(
                robotCenter(r, size) - Offset(0, cell * .28),
                cell * .065,
                paint,
              );
            }
          }
        }
        if (t.boost > 0 || t.cooldown > 0) {
          final active = t.boost > 0;
          canvas.drawArc(
            Rect.fromCircle(center: p, radius: cell * .44),
            -math.pi / 2,
            2 *
                math.pi *
                (active ? t.boost / (6 * hz) : 1 - t.cooldown / (20 * hz)),
            false,
            Paint()
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke
              ..color = active ? GcColors.energy : GcColors.textMuted,
          );
        }
        if (t.offline > 0) {
          _text(
            canvas,
            '${(t.offline / hz).ceil()}',
            p,
            cell * .42,
            GcColors.text,
            bold: true,
          );
        }
      }
    }
    final icons = <IconData, TextPainter>{};
    // Vẽ dấu sau đạn và hiệu ứng để không bị che ở ×2.
    for (final r in game.robots) {
      if (r.shield > 0 &&
          (game.scenario.rules.contains(Rule.shield) ||
              r.type == RobotType.shielder ||
              r.charged ||
              r.mutation == null && r is! BossPart)) {
        canvas.drawCircle(
          robotCenter(r, size),
          cell * .39,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = GcColors.pulse,
        );
      }
      if (r.mutation case final m?) {
        final center = robotCenter(r, size) + Offset(cell * .21, cell * .1);
        canvas.drawCircle(
          center,
          cell * .22,
          Paint()..color = const Color(0xff7623cc),
        );
        canvas.drawCircle(
          center,
          cell * .22,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = GcColors.mutation,
        );
        final glyph = icons[m.icon] ??= TextPainter(
          text: TextSpan(
            text: String.fromCharCode(m.icon.codePoint),
            style: TextStyle(
              fontFamily: m.icon.fontFamily,
              fontSize: cell * .33,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
      }
    }
    for (final icon in icons.values) {
      icon.dispose();
    }
    canvas.restore();
  }

  static Offset robotCenter(Robot r, Size size) {
    final spread = r.type == RobotType.swarm ? ((r.id % 3) - 1) * .21 : 0;
    return Offset(
      (r.column - .5 + spread) * size.width / columns,
      r.y.clamp(r is BossPart ? .64 : .35, r is BossPart ? 12.53 : 12.65) *
          size.height /
          wallRow,
    );
  }

  void _tower(
    Canvas canvas,
    Offset c,
    double cell,
    Tower tower, {
    bool ghost = false,
  }) =>
      _TowerPainter(tower.type)
          .draw(canvas, c, cell, tier: tower.appearance, ghost: ghost);

  void _factory(Canvas canvas, double cell, Offset c, BossPart part) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(cell / 100);
    final a = _Art(canvas);
    final exposed = game.mother!.phase == BossPhase.exposed;
    final color = exposed ? GcColors.energy : GcColors.enemy;
    if (part.core) {
      for (final side in [-1.0, 1.0]) {
        for (final y in [-16.0, 0.0, 16.0]) {
          a.line([side * 10, 4, side * 33, y, side * 41, y + 8], color, 5);
        }
        canvas.save();
        canvas.rotate(side * .95);
        a.oval(0, -35, 14, 35, const Color(0xc3d5fff1));
        a.line([0, -8, 0, -58], GcColors.core, 3);
        canvas.restore();
      }
      a.oval(0, -14, 25, 30, _ink);
      a.oval(0, -16, 21, 25, color);
      a.oval(-6, -26, 9, 6, GcColors.text);
      a.line([-19, -7, 0, -3, 19, -7], _ink, 5);
      a.oval(0, 12, 13, 14, _ink);
      a.oval(0, 28, 20, 15, color);
      for (final side in [-1.0, 1.0]) {
        a.oval(side * 10, 28, 5, 5, _ink);
        a.line([side * 16, 36, side * 24, 41, side * 30, 35], color, 3);
      }
      if (part.shield > 0) {
        canvas.drawCircle(
          Offset.zero,
          46,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = GcColors.pulse,
        );
      }
    } else {
      a.oval(0, 0, 34, 36, GcColors.soil);
      for (final y in [-13.0, 10.0]) {
        for (final side in [-1.0, 1.0]) {
          a.oval(side * 13, y, 10, 14, GcColors.cannon);
          a.oval(side * 13 - 2, y - 4, 6, 8, GcColors.text);
        }
      }
      a.line([-32, 0, -20, 22, 0, 32, 20, 22, 32, 0], GcColors.pulse, 6);
    }
    a.line([-39, -49, 39, -49], _ink, 10);
    a.line(
      [-39, -49, -39 + 78 * part.hp / part.maxHp, -49],
      part.core ? color : GcColors.cannon,
      6,
    );
    canvas.restore();
  }

  void _robot(Canvas canvas, double cell, Offset c, Robot robot) {
    if (robot is BossPart) {
      _factory(canvas, cell, c, robot);
      return;
    }
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(cell / 100);
    final a = _Art(canvas);
    final color = GcColors.robot(robot.type);
    const wings = Color(0xd5e4faff);
    const sides = [-1.0, 1.0];
    final tiny = robot.type == RobotType.swarm;
    void ring(Color color, double radius, double width) => canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
    if (robot.airborne) a.oval(0, 23, 24, 10, const Color(0x7a141111));
    if (!tiny && !robot.airborne && !robot.submerged) {
      for (final side in sides) {
        for (final y in [-16.0, 0.0, 16.0]) {
          a.line([side * 7, y * .5, side * 21, y, side * 28, y + 6], _ink, 6);
          a.line([side * 17, y, side * 25, y + 4], GcColors.cannon, 2);
        }
      }
    }
    void eyes(double y, [double gap = 7]) {
      for (final side in sides) {
        a.oval(side * gap, y, 3.7, 4.5, _ink);
        a.oval(side * gap - 1, y - 1, 1.6, 1.8, GcColors.text);
      }
    }

    switch (robot.type) {
      case RobotType.soldier:
        a.oval(0, -17, 12, 13, color);
        a.oval(0, 0, 9, 8, const Color(0xffb74a34));
        a.oval(0, 15, 17, 13, color);
        for (final side in sides) {
          a.line([side * 10, 22, side * 18, 32, side * 24, 28], color, 3);
        }
        eyes(16);
      case RobotType.runner:
        a.oval(0, -6, 13, 25, color);
        a.oval(0, 12, 11, 10, const Color(0xffbd6237));
        a.line([0, -27, 0, 3], GcColors.soil, 3);
        for (final side in sides) {
          a.line([side * 6, 18, side * 15, 31, side * 31, 37], color, 3);
        }
        eyes(13, 5);
      case RobotType.heavy:
        a.oval(0, 16, 16, 14, _ink);
        a.oval(0, -5, 25, 26, const Color(0xffb4a7ca));
        a.oval(0, -5, 22, 23, color);
        a.line([-19, 2, 0, 8, 19, 2], _ink, 4);
        a.line([0, -27, 0, 7], _ink, 4);
        a.oval(-10, -14, 5, 7, const Color(0xff9e94c1));
        eyes(20);
      case RobotType.swarm:
      case RobotType.flying:
        if (tiny) canvas.scale(.53);
        for (final side in sides) {
          canvas.save();
          canvas.rotate(side * .63);
          a.oval(side * 18, -20, 11, 21, wings);
          canvas.restore();
        }
        a.oval(0, -4, 13, 23, _ink);
        a.oval(0, -7, 11, 17, color);
        if (!tiny) {
          for (final y in [-13.0, -2.0]) {
            a.line([-9, y, 9, y], _ink, 5);
          }
          a.oval(0, 15, 13, 10, color);
          eyes(16);
        } else {
          a.line([0, 6, 0, 27], GcColors.text, 3);
          canvas.scale(1 / .53);
        }
      case RobotType.breaker:
        a.oval(0, -12, 14, 19, color);
        a.oval(0, 10, 18, 13, const Color(0xffffae60));
        for (final side in sides) {
          a.shape([
            side * 6,
            18,
            side * 19,
            13,
            side * 15,
            30,
            side * 3,
            36,
            side * 9,
            26,
          ], color);
        }
        eyes(10);
      case RobotType.engineer:
        ring(color.withValues(alpha: .22), 28, 11);
        ring(color, 30, 3);
        a.oval(0, -6, 19, 20, color);
        a.oval(0, 15, 12, 9, color);
        a.line([0, -16, 0, 4], GcColors.background, 6);
        a.line([-10, -6, 10, -6], GcColors.background, 6);
        eyes(16, 5);
      case RobotType.shielder:
        ring(const Color(0xaa82dcff), 34, 3);
        a.oval(0, 15, 14, 14, _ink);
        a.oval(0, -6, 23, 22, color);
        a.line([0, -27, 0, 15], _ink, 3);
        for (final side in sides) {
          for (final y in [-14.0, 2.0]) {
            a.oval(side * 11, y, 5, 5, _ink);
          }
          a.oval(side * 6, 20, 3, 3, GcColors.text);
        }
      case RobotType.digger:
        if (robot.submerged) {
          for (int i = 0; i < 5; i++) {
            a.oval(
              i.isEven ? -6 : 6,
              -i * 13.0,
              17 - i * 2.0,
              10 - i * 1.2,
              GcColors.soil,
            );
            a.oval(i.isEven ? 5 : -5, -i * 13.0, 5, 3, color);
          }
        } else {
          a.oval(0, -7, 13, 24, color);
          a.oval(0, 9, 14, 10, GcColors.cannon);
          eyes(10);
        }
        for (final side in sides) {
          a.shape([
            side * 12,
            6,
            side * 26,
            4,
            side * 33,
            23,
            side * 24,
            19,
            side * 20,
            31,
            side * 10,
            25,
          ], GcColors.cannon);
        }
    }
    if (robot.slowed || robot.frozen > 0) {
      ring(GcColors.slow, tiny ? 20 : 36, robot.frozen > 0 ? 5 : 2);
      for (final side in sides) {
        canvas.drawPath(
          _polygon(Offset(side * 20, -16), 7, 4, 0),
          a.fill(GcColors.slow),
        );
      }
    }
    if (!tiny || robot.hp != robot.maxHp) {
      final y = tiny ? -22.0 : -37.0;
      a.line([-19, y, 19, y], _ink, 6);
      a.line([-19, y, -19 + 38 * robot.hp / robot.maxHp, y], GcColors.text, 3);
    }
    canvas.restore();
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

  void _text(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    Color color, {
    bool bold = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: textStyle
            .merge(gcNumbers)
            .copyWith(
              fontSize: size,
              color: color,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(BoardPainter oldDelegate) => true;
}

// Dùng cùng nét vẽ cho ô trên rào, thẻ mang theo và Cây tiến hóa.
class TowerIcon extends StatelessWidget {
  const TowerIcon(this.type, {super.key, this.size = 42});
  final TowerType type;
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _TowerPainter(type));
}

class _TowerPainter extends CustomPainter {
  const _TowerPainter(this.type);
  final TowerType type;
  @override
  void paint(Canvas canvas, Size size) =>
      draw(canvas, size.center(Offset.zero), size.shortestSide);

  void draw(
    Canvas canvas,
    Offset center,
    double cell, {
    int tier = 0,
    bool ghost = false,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(cell / 100);
    final a = _Art(canvas, ghost ? .48 : 1);
    final color = GcColors.tower(type);
    final shade = Color.lerp(color, GcColors.background, .54)!;
    a.oval(0, 14, 38, 17, _ink);
    a.oval(0, 12, 34, 14, shade);
    switch (type) {
      case TowerType.gun:
        for (final side in [-1.0, 1.0]) {
          a.shape([
            0,
            17,
            -35 * side,
            9,
            -43 * side,
            -19,
            -15 * side,
            -6,
          ], color);
          a.shape([
            0,
            16,
            -21 * side,
            -4,
            -20 * side,
            -32,
            4 * side,
            -10,
          ], const Color(0xff4fba65));
          a.line([0, 15, side * 29, -7], shade, 4);
        }
        a.shape([-12, 7, 0, -44, 13, 7, 0, 17], color);
        a.shape([0, 10, 0, -33, 9, 5], shade);
        a.oval(0, 6, 5, 5, GcColors.energy);
      case TowerType.cannon:
        a.shape([
          -37,
          8,
          -27,
          -21,
          3,
          -38,
          25,
          -27,
          38,
          0,
          23,
          18,
          -16,
          22,
        ], shade);
        a.shape([-36, 6, -27, -21, 3, -38, 25, -27, 6, -13, -11, 9], color);
        a.shape([
          -10,
          9,
          6,
          -13,
          25,
          -27,
          33,
          -4,
          14,
          8,
        ], const Color(0xffb57550));
        a.line([-25, -18, 1, -31, 14, -27], GcColors.text, 4);
        a.line([-10, 9, 14, 8, 21, 15], _ink, 3);
      case TowerType.ice:
        for (final side in [-1.0, 1.0]) {
          a.shape([
            side * 10,
            13,
            side * 13,
            -11,
            side * 36,
            -24,
            side * 31,
            7,
          ], color);
        }
        a.shape([
          -18,
          -13,
          0,
          -44,
          19,
          -13,
          13,
          10,
          0,
          20,
          -15,
          9,
        ], const Color(0xff3389cf));
        a.shape([0, -44, 0, 20, -15, 9, -18, -13], color);
        a.shape([0, -44, -18, -13, 0, -6], GcColors.text);
        a.line([-37, 12, -24, 15, -10, 12, 8, 14, 30, 9], GcColors.text, 4);
      case TowerType.antiAir:
        for (int i = 0; i < 4; i++) {
          final y = -29.0 + i * 14, w = 37.0 - i * 7;
          canvas.drawPath(
            Path()
              ..moveTo(-w, y)
              ..cubicTo(-w, -10 + y, w, -16 + y, w, y - 5)
              ..cubicTo(w, y + 6, -w, y + 12, -w, y),
            a.fill(i.isEven ? color : GcColors.text),
          );
        }
        a.line([7, 11, 0, 20, -10, 23], color, 5);
      case TowerType.beam:
        a.shape([-18, 12, -4, -12, 4, -12, 18, 12, 0, 20], color);
        canvas.save();
        canvas.translate(0, -12);
        for (int i = 0; i < 8; i++) {
          a.shape([-4, -17, 0, -34, 4, -17], color);
          canvas.rotate(math.pi / 4);
        }
        a.oval(0, 0, 15, 15, color);
        a.oval(0, 0, 9, 9, GcColors.text);
        canvas.restore();
      case TowerType.coil:
        a.oval(-22, -12, 16, 14, color);
        a.oval(-3, -21, 21, 20, color);
        a.oval(18, -14, 18, 16, color);
        a.oval(0, -7, 31, 11, shade);
        a.shape([
          -1,
          -19,
          16,
          -19,
          5,
          -5,
          18,
          -5,
          -8,
          24,
          -3,
          4,
          -16,
          4,
        ], GcColors.energy);
      case TowerType.mortar:
        a.shape([-40, 18, -15, -23, 13, -23, 38, 18], const Color(0xff773e3a));
        a.shape([
          -40,
          18,
          -15,
          -23,
          13,
          -23,
          28,
          3,
          10,
          -5,
          4,
          15,
          -6,
          -10,
          -16,
          -5,
        ], color);
        a.oval(-1, -23, 16, 5, GcColors.energy);
        a.line([0, -24, -4, -11, 3, -5, -2, 9], GcColors.energy, 4);
        for (final side in [-1.0, 1.0]) {
          a.oval(15 * side, -36, 4, 5, color);
        }
        a.oval(0, -41, 4, 6, GcColors.energy);
    }
    for (int i = 0; i < tier; i++) {
      a.oval((i - (tier - 1) / 2) * 12, 17, 4, 4, GcColors.text);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TowerPainter oldDelegate) => oldDelegate.type != type;
}

const _ink = Color(0xff19171c);

// Hệ tọa độ cục bộ 100 đơn vị mỗi ô, gốc ở tâm hình.
class _Art {
  _Art(this.canvas, [this.opacity = 1]);
  final Canvas canvas;
  final double opacity;
  final _paint = Paint();
  Paint fill(Color color) => _paint
    ..style = PaintingStyle.fill
    ..color = opacity == 1 ? color : color.withValues(alpha: color.a * opacity);

  void oval(double x, double y, double rx, double ry, Color color) =>
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: 2 * rx, height: 2 * ry),
        fill(color),
      );

  Path _path(List<double> xy) {
    final path = Path()..moveTo(xy[0], xy[1]);
    for (int i = 2; i < xy.length; i += 2) {
      path.lineTo(xy[i], xy[i + 1]);
    }
    return path;
  }

  void line(List<double> xy, Color color, double width) => canvas.drawPath(
    _path(xy),
    fill(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  void shape(List<double> xy, Color color) =>
      canvas.drawPath(_path(xy)..close(), fill(color));
}
