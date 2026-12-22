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
          colors: [Color(0xff251c32), Color(0xff10182a), Color(0xff101d33)],
          stops: [0, .22, 1],
        ).createShader(board),
    );
    final grid = Paint()
      ..color = GcColors.panelBorder
      ..strokeWidth = 1;
    for (var c = 1; c < columns; c++) {
      canvas.drawLine(Offset(c * w, 0), Offset(c * w, size.height), grid);
    }
    for (var r = 1; r < wallRow; r++) {
      canvas.drawLine(Offset(0, r * h), Offset(size.width, r * h), grid);
      for (var c = 1; c < columns; c++) {
        canvas.drawCircle(
          Offset(c * w, r * h),
          1.4,
          Paint()..color = const Color(0xff374660),
        );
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
      final color = tint == null ? GcColors.tower(e.type) : Color(tint);
      if (e.type == TowerType.coil) {
        final from = center(slotColumn(e.from), slotRow(e.from));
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
        final radius = cell * e.radius * (.4 + .6 * age);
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
        final origin = center(slotColumn(e.from), slotRow(e.from));
        final start = Offset(target.dx, origin.dy - h * .4);
        final beam = Paint()
          ..color = color
          ..strokeWidth = 2.5;
        canvas.drawLine(origin, start, beam);
        canvas.drawLine(start, Offset(start.dx, 0), beam);
      } else if (e.type != TowerType.beam && age < .3) {
        canvas.drawLine(
          center(slotColumn(e.from), slotRow(e.from)),
          target,
          Paint()
            ..color = color.withValues(alpha: 1 - 3 * age)
            ..strokeWidth = 2,
        );
      }
    }
    for (final row in [game.strikeRow, game.secondRow].nonNulls) {
      canvas.drawRect(
        Rect.fromLTWH(0, (row - 1) * h, size.width, h),
        Paint()..color = GcColors.energy.withValues(alpha: .5),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 13 * h, size.width, h),
      Paint()..color = GcColors.panelBorder,
    );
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
          final plus = Paint()
            ..color = GcColors.textMuted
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
  }) {
    final type = tower.type;
    final tier = tower.appearance;
    final color = GcColors.tower(type).withValues(alpha: ghost ? 0.5 : 1);
    final rect = Rect.fromCenter(
      center: c,
      width: cell * 0.72,
      height: cell * 0.72,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.16));
    canvas.drawRRect(
      rrect,
      Paint()..color = color.withValues(alpha: ghost ? 0.08 : 0.16),
    );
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
    if (tier == 3) {
      canvas.drawCircle(c, cell * .29, stroke);
      for (final side in [-1, 1]) {
        canvas.drawCircle(
          c + Offset(side * cell * .29, 0),
          cell * .045,
          Paint()..color = GcColors.text,
        );
      }
    }
    switch (type) {
      case TowerType.coil:
        for (int i = 0; i <= tier; i++) {
          final y = c.dy + cell * (.18 - i * .085);
          canvas.drawLine(
            Offset(c.dx - cell * .16, y),
            Offset(c.dx + cell * .16, y),
            stroke,
          );
        }
        canvas.drawPath(
          Path()
            ..moveTo(c.dx + cell * .04, c.dy - cell * .25)
            ..relativeLineTo(-cell * .13, cell * .17)
            ..relativeLineTo(cell * .17, 0)
            ..relativeLineTo(-cell * .12, cell * .19),
          stroke,
        );
      case TowerType.mortar:
        canvas.drawLine(
          c + Offset(-cell * .19, cell * .2),
          c + Offset(cell * .19, cell * .2),
          stroke,
        );
        canvas.drawLine(
          c + Offset(cell * .07, cell * .19),
          c - Offset(cell * .06, cell * .09),
          stroke..strokeWidth = cell * .13,
        );
        stroke.strokeWidth = cell * .05;
        canvas.drawCircle(
          c - Offset(cell * .08, cell * .13),
          cell * .11,
          stroke,
        );
        for (int i = 0; i < tier; i++) {
          canvas.drawCircle(
            c + Offset(cell * .19, cell * (.09 - i * .1)),
            cell * .038,
            fill,
          );
        }
      case TowerType.antiAir:
        if (tier >= 1) canvas.drawLine(c, c - Offset(0, cell * .24), stroke);
        if (tier >= 2) {
          canvas.drawLine(
            c + Offset(-cell * .17, cell * .15),
            c + Offset(cell * .17, cell * .15),
            stroke,
          );
        }
        for (final sign in [-1, 1]) {
          canvas.drawLine(
            c + Offset(0, cell * .13),
            c + Offset(sign * cell * .19, -cell * .18),
            stroke,
          );
        }
        canvas.drawCircle(c, cell * .1, stroke);
      case TowerType.beam:
        for (int i = 0; i < tier; i++) {
          canvas.drawLine(
            c + Offset((i - 1) * cell * .095, 0),
            c + Offset((i - 1) * cell * .095, -cell * .20),
            stroke,
          );
        }
        canvas.drawPath(_polygon(c, cell * .22, 4, 0), stroke);
        canvas.drawLine(c, c - Offset(0, cell * .28), stroke);
      case TowerType.gun:
        canvas.drawCircle(c + Offset(0, cell * 0.06), cell * 0.12, fill);
        final barrels = math.min(3, 1 + tier);
        for (int i = 0; i < barrels; i++) {
          final x = (i - (barrels - 1) / 2) * cell * .09;
          canvas.drawLine(
            c + Offset(x, cell * .02),
            c + Offset(x, -cell * .2),
            stroke,
          );
        }
      case TowerType.ice:
        for (int i = 0; i < tier * 2; i++) {
          final a = i * math.pi / tier;
          canvas.drawLine(
            c,
            c + Offset(math.cos(a), math.sin(a)) * cell * .24,
            stroke,
          );
        }
        canvas.drawCircle(c, cell * 0.2, stroke);
        canvas.drawCircle(c, cell * 0.07, fill);
      case TowerType.cannon:
        canvas.drawPath(_polygon(c, cell * 0.2, 6, 0), fill);
        for (int i = 0; i < tier; i++) {
          final x = (i - (tier - 1) / 2) * cell * .12;
          canvas.drawLine(
            c + Offset(x, -cell * .13),
            c + Offset(x, -cell * .24),
            stroke..strokeWidth = cell * .085,
          );
        }
        canvas.drawCircle(
          c,
          cell * 0.07,
          Paint()..color = const Color(0xFF2A1405),
        );
    }
  }

  void _factory(Canvas canvas, double cell, Offset c, BossPart part) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(cell);
    final paint = Paint();
    final active = part.core && game.mother!.phase == BossPhase.exposed;
    final accent = active ? GcColors.energy : GcColors.enemy;
    void panel(double x, double y, double w, double h, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          const Radius.circular(.04),
        ),
        paint..color = color,
      );
    }

    panel(0, 0, .86, .7, GcColors.background);
    panel(0, 0, .76, .64, const Color(0xff475771));
    panel(0, 0, .55, .55, GcColors.panel);
    for (final side in [-1, 1]) {
      for (var i = -2; i <= 2; i++) {
        panel(side * .345, i * .116, .11, .078, GcColors.textMuted);
      }
    }
    if (part.core) {
      canvas.drawCircle(Offset.zero, .245, paint..color = accent);
      canvas.drawCircle(Offset.zero, .18, paint..color = GcColors.background);
      canvas.drawCircle(
        Offset.zero,
        active ? .15 : .085,
        paint..color = accent,
      );
      if (part.shield > 0) {
        canvas.drawCircle(
          Offset.zero,
          .46,
          Paint()
            ..color = GcColors.pulse
            ..style = PaintingStyle.stroke
            ..strokeWidth = .045,
        );
      }
    } else {
      for (var i = -1; i <= 1; i++) {
        panel(0, i * .13, .38, .055, GcColors.cannon);
      }
      panel(0, .29, .38, .13, GcColors.background);
      panel(0, .32, .28, .04, GcColors.enemy);
    }
    panel(0, -.52, .88, .13, GcColors.background);
    final health = .8 * part.hp / part.maxHp;
    panel(
      -.4 + health / 2,
      -.52,
      health,
      .07,
      part.core ? accent : GcColors.cannon,
    );
    canvas.restore();
  }

  void _robot(Canvas canvas, double cell, Offset c, Robot robot) {
    if (robot is BossPart) {
      _factory(canvas, cell, c, robot);
      return;
    }
    final color = robot.mutation != null
        ? GcColors.mutation
        : robot.frozen > 0
        ? GcColors.pulse
        : GcColors.robot(robot.type);
    final r =
        cell *
        switch (robot.type) {
          RobotType.heavy => .23,
          RobotType.swarm => .105,
          _ => .17,
        };
    if (robot.slowed || robot.frozen > 0) {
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
    final dark = Paint()..color = GcColors.background;
    final light = Paint()..color = GcColors.text;
    switch (robot.type) {
      case RobotType.engineer:
        canvas.drawCircle(c, r * 1.36, fill);
        canvas.drawRect(
          Rect.fromCenter(center: c, width: 1.85 * r, height: .6 * r),
          dark,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c, width: .6 * r, height: 1.85 * r),
          dark,
        );
      case RobotType.shielder:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 1.5 * r)
            ..relativeLineTo(1.3 * r, .5 * r)
            ..relativeLineTo(-.2 * r, 1.57 * r)
            ..lineTo(c.dx, c.dy + 1.65 * r)
            ..relativeLineTo(-1.1 * r, -1.08 * r)
            ..relativeLineTo(-.2 * r, -1.57 * r)
            ..close(),
          fill,
        );
        canvas.drawPath(_polygon(c, r * .8, 4, 0), dark);
        canvas.drawCircle(c, r * .36, light);
      case RobotType.digger:
        if (robot.submerged) {
          canvas.drawOval(
            Rect.fromCenter(center: c, width: 3 * r, height: 1.5 * r),
            dark,
          );
        }
        for (int i = 0; i < 3; i++) {
          final y = c.dy + (i - 1) * r * .83;
          final half = (1.3 - i * .31) * r;
          canvas.drawPath(
            Path()
              ..moveTo(c.dx - half, y)
              ..relativeLineTo(half, r * .55)
              ..relativeLineTo(half, -r * .55),
            Paint()
              ..color = color.withValues(alpha: robot.submerged ? .55 : 1)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * .5,
          );
        }
      case RobotType.flying:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - 1.8 * r, c.dy - r)
            ..relativeLineTo(1.8 * r, r * .55)
            ..relativeLineTo(1.8 * r, -r * .55)
            ..relativeLineTo(-1.8 * r, 2.1 * r)
            ..close(),
          fill,
        );
      case RobotType.breaker:
        canvas.drawPath(_polygon(c, r * 1.4, 6, math.pi / 2), fill);
        canvas.drawCircle(c + Offset(0, r * .75), r * .26, light);
      case RobotType.swarm:
        canvas.drawPath(_polygon(c, r, 4, 0), fill);
        canvas.drawCircle(c, r * .35, dark);
      case RobotType.soldier:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 2 * r, height: 1.8 * r),
            Radius.circular(r * .55),
          ),
          fill,
        );
        canvas.drawLine(
          c - Offset(0, r * .7),
          c - Offset(0, r * 1.2),
          Paint()
            ..strokeWidth = 1.5
            ..color = color,
        );
        canvas.drawCircle(c - Offset(0, r * 1.2), r * .17, light);
      case RobotType.runner:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - r, c.dy - r)
            ..relativeLineTo(r, r * .4)
            ..relativeLineTo(r, -r * .4)
            ..relativeLineTo(-r, 2.25 * r)
            ..close(),
          fill,
        );
      case RobotType.heavy:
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
    if (robot.type != RobotType.swarm && !robot.type.specialist) {
      final visor = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: 1.36 * r, height: .66 * r),
        Radius.circular(.3 * r),
      );
      canvas.drawRRect(visor, dark);
      for (final sign in [-1, 1]) {
        canvas.drawCircle(c + Offset(sign * r * .32, 0), r * .14, light);
      }
    }
    if (robot.type == RobotType.swarm && robot.hp == robot.maxHp) return;
    // Thanh máu.
    final w = cell * 0.4;
    final top = c - Offset(w / 2, r + cell * 0.14);
    canvas.drawRect(
      Rect.fromLTWH(top.dx, top.dy, w, cell * 0.05),
      Paint()..color = const Color(0x66FFFFFF),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        top.dx,
        top.dy,
        w * (robot.hp / robot.maxHp).clamp(0, 1),
        cell * 0.05,
      ),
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
