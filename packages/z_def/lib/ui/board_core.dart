part of 'board_painter.dart';

/// Hào quang tháp có lõi và vệt sáng khi lõi phát tác.
extension _CoreArt on BoardPainter {
  void _coreRing(Canvas canvas, Offset p, double cell, TowerCore core) {
    final beat = game.progress.reduced
        ? .85
        : .75 + .25 * math.sin(_calm * .09 + p.dx);
    final color = core.kind.color;
    _glow(canvas, p, cell * (.8 + .1 * core.level), color, .8 * beat);
    canvas.drawOval(
      Rect.fromCenter(
        center: p + Offset(0, cell * .14),
        width: cell * 1.02,
        height: cell * .7,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * (.03 + .02 * core.level)
        ..color = color.withValues(alpha: .8 * beat),
    );
  }

  /// Huy hiệu lục giác ở góc tháp, số chấm là cấp lõi.
  void _coreMark(Canvas canvas, Offset p, double cell, TowerCore core) {
    final c = p + Offset(-cell * .36, -cell * .02);
    canvas
      ..drawPath(
        _polygon(c, cell * .17, 6, math.pi / 2),
        Paint()..color = GcColors.edge,
      )
      ..drawPath(
        _polygon(c, cell * .13, 6, math.pi / 2),
        Paint()..color = core.kind.color,
      );
    for (var i = 0; i < core.level; i++) {
      canvas.drawCircle(
        c + Offset((i - (core.level - 1) / 2) * cell * .075, 0),
        cell * .03,
        Paint()..color = GcColors.ink,
      );
    }
  }

  void _coreFlashes(Canvas canvas, double w, double h, double cell) {
    for (final f in game.coreFlashes) {
      final t = (game.tick - f.tick) / 9;
      if (t < 0 || t >= 1) continue;
      final fade = 1 - t, still = game.progress.reduced;
      final p = Offset((f.x - .5) * w, f.y.clamp(.35, BoardPainter._reach) * h);
      final color = f.kind.color;
      switch (f.kind) {
        case BossKind.eye:
          // Tâm ngắm chụm lại rồi lóe.
          final r = cell * (still ? .45 : .7 - .35 * t);
          final line = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * .07
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: fade);
          canvas.drawCircle(p, r, line);
          for (var i = 0; i < 4; i++) {
            final d = Offset.fromDirection(i * math.pi / 2);
            canvas.drawLine(p + d * r * .55, p + d * r * 1.3, line);
          }
          _glow(canvas, p, cell * .5, Colors.white, fade * .8);
        case BossKind.queen:
          // Ba đốm bọ lao vào con mồi.
          for (var i = 0; i < 3; i++) {
            final d = Offset.fromDirection(
              i * 2 * math.pi / 3 + (still ? 0 : t * 1.4),
              cell * (still ? .3 : .75 * fade),
            );
            _glow(canvas, p + d, cell * .3, color, .9);
            canvas.drawCircle(
              p + d,
              cell * .08,
              Paint()..color = const Color(0xff4a1248),
            );
          }
        case BossKind.giant:
          for (var i = 0; i < 3; i++) {
            final q =
                p +
                Offset(
                  (i - 1) * cell * .24,
                  (still ? 0 : t * cell * .35) - (i == 1 ? cell * .15 : 0),
                );
            canvas.drawCircle(
              q,
              cell * .09 * (.6 + .4 * fade),
              Paint()..color = color.withValues(alpha: fade),
            );
          }
          _glow(canvas, p, cell * .55, color, fade * .5);
        case BossKind.hound:
          _glow(canvas, p, cell * (.45 + .3 * t), color, fade);
          _glow(
            canvas,
            p - Offset(0, still ? 0 : cell * .25 * t),
            cell * .28,
            const Color(0xffffe08a),
            fade,
          );
      }
    }
  }
}
