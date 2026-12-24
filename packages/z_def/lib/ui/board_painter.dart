import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/elements.dart';

import '../core/game.dart';
import 'palette.dart';
import 'evolution_view.dart';

part 'garden_painter.dart';

/// Tất cả tọa độ chạm và vẽ dùng chung hình chữ nhật 7 × 14.
class BoardPainter extends CustomPainter {
  BoardPainter(
    this.game,
    this.selected,
    this.preview,
    this.textStyle, {
    this.fusion,
  });
  final Fusion? fusion;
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
    _map(canvas, w, h, cell);
    _garden(canvas, size, w, h, cell);
    final slot = selected;
    if (slot != null) {
      final tower =
          game.at(slot) ?? game.preview(slot, preview, fusion: fusion);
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
    for (final (c, row) in game.fireCells) {
      final rect = Rect.fromLTWH((c - 1) * w, (row - 1) * h, w, h);
      final stone = game.stoneAt(c, row);
      canvas.drawRect(
        rect,
        Paint()..color = stone ? GcColors.stone : const Color(0x99fa5418),
      );
      for (int j = -1; j <= 1; j++) {
        final base = rect.center + Offset(j * w * .24, h * .25);
        canvas.drawPath(
          Path()
            ..moveTo(base.dx - cell * .1, base.dy)
            ..relativeLineTo(cell * .12, -cell * (j == 0 ? 0.58 : .35))
            ..lineTo(base.dx + cell * .1, base.dy)
            ..close(),
          Paint()..color = stone ? GcColors.pulse : GcColors.energy,
        );
      }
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
      final point = robotCenter(r, size, game.tick);
      if (r is BossPart && r.submerged) {
        canvas.drawOval(
          Rect.fromCenter(center: point, width: cell * .68, height: cell * .22),
          Paint()..color = GcColors.soil,
        );
        continue;
      }
      if (r.ahead case final previous?) {
        canvas.drawLine(
          point,
          robotCenter(previous, size, game.tick),
          Paint()
            ..color = const Color(0xff599233)
            ..strokeWidth = cell * .28,
        );
      }
      _robot(canvas, cell, point, r);
      if (r.slowed) {
        final frost = _polygon(point, cell * .36, 6, 0);
        canvas.drawPath(frost, Paint()..color = const Color(0x556fddff));
        canvas.drawPath(
          frost,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = GcColors.slow,
        );
      }
      if (r.flashUntil > game.tick) {
        canvas.drawCircle(
          point,
          cell * .31,
          Paint()..color = const Color(0xcaffffff),
        );
      }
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
    for (final r in game.robots) {
      if (r.poison.isEmpty && r.bound == 0) continue;
      final p = robotCenter(r, size, game.tick);
      if (r.bound > 0) _wrap(canvas, p, cell);
      for (int i = 0; i < r.poison.length; i++) {
        final dot =
            p + Offset((i - (r.poison.length - 1) / 2) * .115, .33) * cell;
        canvas.drawCircle(
          dot,
          .063 * cell,
          Paint()..color = const Color(0xff6b3694),
        );
        canvas.drawCircle(dot, .04 * cell, Paint()..color = GcColors.pulse);
      }
    }
    for (final (i, e) in game.shots.indexed) {
      _attack(
        canvas,
        cell,
        e,
        center(slotColumn(e.from), slotRow(e.from)),
        Offset((e.column - .5) * w, e.y.clamp(.35, 12.65) * h),
        i < 6,
      );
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
    _gateBars(canvas, size, w, h);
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
          _tower(
            canvas,
            p,
            cell,
            game.preview(c, preview, fusion: fusion),
            ghost: true,
          );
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
        final recoil = game.progress.reduced
            ? 0.0
            : math.max(0.0, 1 - (game.tick - t.firedAt) / 4);
        _tower(
          canvas,
          p + Offset(0, cell * .11 * recoil),
          cell,
          t,
          ghost: t.offline > 0,
        );
        if (t.venom > 0) {
          canvas.drawCircle(
            p,
            cell * .44,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = GcColors.mutation,
          );
        }
        if (recoil > 0) {
          canvas.drawCircle(
            p - Offset(0, cell * .28),
            cell * .24 * recoil,
            Paint()..color = Colors.white.withValues(alpha: recoil * .8),
          );
        }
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
                robotCenter(r, size, game.tick) - Offset(0, cell * .28),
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
          robotCenter(r, size, game.tick),
          cell * .39,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = GcColors.pulse,
        );
      }
      if (r.mutation case final m?) {
        final center =
            robotCenter(r, size, game.tick) + Offset(cell * .21, cell * .1);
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
    for (final n in game.numbers) {
      final age = game.tick - n.tick;
      final point =
          robotCenter(n.target, size, game.tick) -
          Offset(0, cell * (.45 + age * .045));
      final label = n.amount < 1000
          ? (n.amount / 1000).toStringAsFixed(1)
          : '${(n.amount / 1000).round()}';
      _text(
        canvas,
        label,
        point,
        cell * .36,
        n.modifier > 0
            ? GcColors.energy
            : n.modifier < 0
            ? Colors.grey
            : GcColors.text,
        bold: true,
      );
    }
    if (chapterOf(game.level) >= 12) _weatherBadge(canvas, size);
    if (game.scenario.layout != MapLayout.straight) _mapBadge(canvas, size);
    for (final icon in icons.values) {
      icon.dispose();
    }
    canvas.restore();
  }

  void _attack(
    Canvas canvas,
    double cell,
    Shot e,
    Offset start,
    Offset end,
    bool particles,
  ) {
    final age = (game.tick - e.tick) / 15;
    final color = GcColors.tower(e.type);
    final opacity = ((1 - age) * 2).clamp(0.0, 1.0);
    final progress = math.min(1.0, age * 1.6);
    final shell = e.type == TowerType.cannon || e.type == TowerType.mortar;
    Offset point(double u) =>
        Offset.lerp(start, end, u)! -
        (shell
            ? Offset(start.dx < end.dx ? 1 : -1, 1) * cell * 3 * u * (1 - u)
            : Offset.zero);
    void stroke(Path path, double width, Color tint, double alpha) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = cell * width
          ..color = tint.withValues(alpha: alpha * opacity),
      );
    }

    if (e.type == TowerType.swamp) {
      canvas.drawOval(
        Rect.fromCenter(
          center: end,
          width: cell * (.3 + age),
          height: cell * age * .5,
        ),
        Paint()
          ..color = GcColors.cannon.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      return;
    }
    if (e.type == TowerType.spore) {
      _spores(canvas, point(progress), cell, opacity);
    }
    final path = Path()..moveTo(start.dx, start.dy);
    final beam = e.type == TowerType.beam;
    final frost = e.type == TowerType.ice;
    final bolt = e.type == TowerType.coil;
    if (bolt) {
      for (int i = 1; i <= 10; i++) {
        final p = point(i / 10);
        path.lineTo(
          p.dx +
              (i == 10
                      ? 0
                      : i.isOdd
                      ? 0.16
                      : -.16) *
                  cell,
          p.dy,
        );
      }
      if (!game.progress.reduced) {
        canvas.drawCircle(
          end,
          cell * .35 * opacity,
          Paint()..color = Colors.white.withValues(alpha: .65 * opacity),
        );
      }
    } else if (beam || frost) {
      path.lineTo(end.dx, end.dy);
    } else {
      for (int i = 1; i <= 10; i++) {
        final p = point(progress * i / 10);
        path.lineTo(p.dx, p.dy);
      }
    }
    final width = beam
        ? 0.08 + .10 * e.intensity
        : frost
        ? 0.17
        : .075;
    stroke(path, width * 2.4, color, frost ? 0.19 : .25);
    stroke(path, width, color, frost ? 0.45 : .9);
    stroke(
      path,
      width * .36,
      Colors.white,
      beam ? 0.55 + .45 * e.intensity : .75,
    );
    if (e.fusion case final f?) {
      final second = GcColors.tower(f.other);
      final middle = point(progress);
      final ink = Paint()
        ..color = second.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * .055;
      switch (f) {
        case Fusion.toxicSwamp:
        case Fusion.toxicCloud:
        case Fusion.thornPoison:
          _spores(canvas, middle, cell * .65, opacity);
        case Fusion.rain:
          stroke(path, .08, second, .8);
          for (int i = -1; i <= 1; i++) {
            final p = end + Offset(i * cell * .26, 0);
            canvas.drawLine(p, p + Offset(-.10 * cell, .45 * cell), ink);
          }
        case Fusion.light:
          for (final sign in [-1, 1]) {
            stroke(path.shift(Offset(sign * cell * .12, 0)), .04, second, .9);
          }
        case Fusion.twister:
          for (int i = 0; i < 5; i++) {
            canvas.drawOval(
              Rect.fromCenter(
                center: middle + Offset(0, i * cell * .13),
                width: cell * (.85 - i * .12),
                height: cell * .20,
              ),
              ink,
            );
          }
        case Fusion.snow:
          for (int i = 0; i < 6; i++) {
            canvas.drawLine(
              middle,
              middle + Offset.fromDirection(i * math.pi / 3 + age, cell * .42),
              ink,
            );
          }
        case Fusion.grove:
          for (int i = -1; i <= 1; i++) {
            final p = middle + Offset(i * cell * .22, 0);
            canvas.drawPath(_polygon(p, cell * .17, 3, -math.pi / 2), ink);
          }
        case Fusion.lava:
          canvas.drawPath(_polygon(middle, cell * .28, 7, age * 5), ink);
          canvas.drawCircle(
            middle,
            cell * .35,
            Paint()..color = color.withValues(alpha: .3 * opacity),
          );
      }
    }
    if (beam || bolt || frost) return;
    if (shell && progress == 1) {
      final radius = cell * e.radius * (age - .6) * 2.5;
      canvas.drawCircle(
        end,
        radius.abs(),
        Paint()..color = color.withValues(alpha: .3 * opacity),
      );
      if (particles && !game.progress.reduced) {
        for (int i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          canvas.drawPath(
            _polygon(end + Offset.fromDirection(a, radius), cell * .10, 5, a),
            Paint()..color = color.withValues(alpha: opacity),
          );
        }
      }
      return;
    }
    final pos = point(progress);
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate((end - start).direction);
    canvas.scale(cell * .015);
    final art = _Art(canvas, opacity);
    switch (e.type) {
      case TowerType.gun:
        art.shape([-14, -7, 19, 0, -14, 7, -6, 0], color);
        art.line([-6, 0, 12, 0], GcColors.text, 2);
      case TowerType.cannon:
        canvas.drawPath(_polygon(Offset.zero, 13, 7, age * 5), art.fill(color));
        art.oval(-2, -4, 5, 3, GcColors.text);
      case TowerType.mortar:
        art.shape([-34, 0, 0, -13, 8, 0, 0, 13], color);
        art.oval(0, 0, 13, 13, color);
        art.oval(3, 0, 8, 8, GcColors.energy);
      case TowerType.antiAir:
        canvas.rotate(age * 8);
        for (int i = 0; i < 3; i++) {
          canvas.rotate(math.pi * 2 / 3);
          canvas.drawPath(
            Path()
              ..moveTo(0, 0)
              ..quadraticBezierTo(21, 10, 14, -16),
            art.fill(color)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4,
          );
        }
      default:
        break;
    }
    canvas.restore();
  }

  static Offset robotCenter(Robot r, Size size, [int? tick]) {
    final spread = r.type == RobotType.swarm ? ((r.id % 3) - 1) * .21 : 0;
    // Bọ rẽ quanh đá trượt sang cột mới trong nửa giây.
    final age = tick == null ? hz : tick - r.shiftTick;
    final column = age >= 0 && age < hz ~/ 2
        ? r.shiftFrom + (r.column - r.shiftFrom) * age / (hz ~/ 2)
        : r.column.toDouble();
    return Offset(
      (column - .5 + spread) * size.width / columns,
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
  }) => _TowerPainter(
    tower.type,
    0,
    tower.fusion,
  ).draw(canvas, c, cell, tier: tower.appearance, ghost: ghost);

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
    if (!tiny &&
        !robot.airborne &&
        !robot.submerged &&
        !robot.type.gardenPest) {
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
      case RobotType.nest:
        a.oval(0, 3, 33, 27, _ink);
        a.oval(0, 2, 30, 24, color);
        a.oval(0, -4, 27, 19, GcColors.soil);
        for (final p in const [
          Offset(-12, -10),
          Offset(11, -12),
          Offset(0, 0),
        ]) {
          a.oval(p.dx, p.dy, 10, 14, const Color(0xffe6dda9));
          a.oval(p.dx - 3, p.dy - 4, 4, 6, Colors.white);
        }
        a.line([-25, 6, -10, 16, 12, 15, 27, 5], GcColors.cannon, 5);
        a.line([-20, 14, 7, 21, 21, 13], GcColors.soil, 3);
      case RobotType.larva:
        for (var i = 0; i < 4; i++) {
          final x = math.sin(i * 1.6) * 7, y = -17.0 + i * 11;
          a.oval(x, y, 11.0 + i, 10, const Color(0xffaeaa89));
          a.oval(x, y + 2, 10.0 + i, 9, color);
        }
        a.oval(0, 16, 15, 11, color);
        eyes(17, 6);
      case RobotType.moth:
        for (final d in sides) {
          a.shape([0, -7, 42 * d, -26, 32 * d, 8, 14 * d, 18], color);
          a.shape([
            0,
            1,
            24 * d,
            8,
            28 * d,
            25,
            6 * d,
            19,
          ], const Color(0xff848193));
          a.line([10 * d, 2, 23 * d, 0, 32 * d, -11], GcColors.text, 3);
          a.oval(22 * d, -8, 5, 5, _ink);
          a.line([4 * d, 12, 17 * d, 30], color, 3);
          for (int i = 0; i < 5; i++) {
            final drop = game.progress.reduced ? 0 : (game.tick + i * 7) % 30;
            a.oval(
              d * (16.0 + i * 5),
              15 + drop * 1.0,
              robot.pollenAt + hz > game.tick ? 3 : 1.7,
              2,
              GcColors.energy,
            );
          }
        }
        a.oval(0, 0, 9, 23, const Color(0xff625469));
        eyes(11, 5);
      case RobotType.worm:
        a.oval(0, 0, 29, 32, _ink);
        a.oval(0, 0, 26, 29, const Color(0xff459343));
        a.oval(-2, -4, 22, 22, color);
        a.oval(-10, -10, 6, 7, const Color(0xffd2f98b));
        if (robot.head) {
          eyes(8, 10);
          for (final d in sides) {
            a.line([16 * d, 16, 10 * d, 32, 5 * d, 23], GcColors.energy, 5);
          }
        } else {
          a.line([-21, 4, 0, 13, 21, 4], const Color(0xff387941), 4);
        }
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
    painter.dispose();
  }

  @override
  bool shouldRepaint(BoardPainter oldDelegate) => true;
}

// Dùng cùng nét vẽ cho ô trên rào, thẻ mang theo và Cây tiến hóa.
class TowerIcon extends StatelessWidget {
  const TowerIcon(
    this.type, {
    super.key,
    this.size = 42,
    this.tier = 0,
    this.fusion,
  });
  final Fusion? fusion;
  final TowerType type;
  final int tier;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _TowerPainter(type, tier, fusion),
  );
}

class _TowerPainter extends CustomPainter {
  const _TowerPainter(this.type, this.tier, this.fusion);
  final Fusion? fusion;
  final int tier;
  final TowerType type;
  @override
  void paint(Canvas canvas, Size size) =>
      draw(canvas, size.center(Offset.zero), size.shortestSide, tier: tier);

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
      case TowerType.spore:
        a.shape([-16, 14, -8, -22, 8, -22, 16, 14], const Color(0xffede4bd));
        a.oval(0, -13, 36, 11, GcColors.pulse);
        a.oval(0, -20, 34, 19, const Color(0xff9454c5));
        a.oval(-5, -26, 24, 14, color);
        for (final d in [-1.0, 1.0]) {
          a.oval(18 * d, -23, 6, 5, GcColors.pulse);
          a.oval(31 * d, -40, 4, 4, GcColors.pulse);
          a.oval(23 * d, 4, 13, 7, color);
        }
        a.oval(0, -32, 7, 5, GcColors.text);
      case TowerType.vine:
        for (final d in [-1.0, 1.0]) {
          a.line([8 * d, 15, 18 * d, -5, -12 * d, -23, -8 * d, -37], color, 7);
          a.shape([9 * d, -7, 16 * d, -31, 38 * d, -34, 32 * d, -12], color);
          a.line([8 * d, -7, 30 * d, -27], shade, 3);
          a.shape([10 * d, 7, 35 * d, -4, 27 * d, 12], GcColors.core);
        }
        a.oval(0, -31, 10, 10, GcColors.energy);
      case TowerType.swamp:
        a.oval(0, 2, 39, 22, color);
        a.oval(0, 0, 35, 17, GcColors.soil);
        for (final d in [-1.0, 1.0]) {
          a.line([18 * d, 0, 24 * d, -30], GcColors.pulse, 4);
          a.oval(24 * d, -29, 5, 12, GcColors.cannon);
          a.oval(10 * d, 1, 7, 4, color);
        }
        a.oval(0, -9, 8, 5, GcColors.core);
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
    if (fusion case final f?) {
      final second = GcColors.tower(f.other);
      switch (f) {
        case Fusion.toxicCloud:
        case Fusion.toxicSwamp:
        case Fusion.thornPoison:
          for (final d in [-1.0, 0.0, 1.0]) {
            a.oval(21 * d, -14 - 10 * d * d, 8, 8, second);
            a.oval(21 * d - 2, -16 - 10 * d * d, 3, 3, GcColors.pulse);
          }
        case Fusion.lava:
          a.shape([-38, 8, -24, -10, -14, 1, -9, -14, 3, 8], second);
          a.line([-32, 7, -24, -2, -21, 8], color, 4);
        case Fusion.grove:
          for (final x in [-20.0, 0.0, 20.0]) {
            a.shape([x - 9, 9, x, -32, x + 9, 9], second);
          }
        case Fusion.light:
          for (final d in [-1.0, 1.0]) {
            a.shape([0, 14, 8 * d, -8, 36 * d, -17, 27 * d, 4], second);
          }
        case Fusion.rain:
          for (int i = -1; i <= 1; i++) {
            a.line([i * 17.0, -4, i * 17.0 - 7, 10], second, 5);
          }
        case Fusion.twister:
          a.shape([-14, 7, -23, -9, -10, -6, -4, -38, 16, -8, 8, 8], second);
          a.oval(-4, -3, 7, 10, GcColors.energy);
        case Fusion.snow:
          for (int i = 0; i < 6; i++) {
            final d = Offset.fromDirection(i * math.pi / 3, 25);
            a.line([0, -10, d.dx, d.dy - 10], second, 5);
          }
          a.oval(0, -10, 7, 7, Colors.white);
      }
    }
    for (int i = 0; i < tier; i++) {
      a.oval((i - (tier - 1) / 2) * 12, 17, 4, 4, GcColors.text);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TowerPainter oldDelegate) =>
      oldDelegate.fusion != fusion ||
      oldDelegate.type != type ||
      oldDelegate.tier != tier;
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
