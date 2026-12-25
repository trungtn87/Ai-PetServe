part of 'board_painter.dart';

/// Máy chiến đấu giữ tường trong đợt thêm.
extension _WallMechArt on BoardPainter {
  static const _row = 11.8;

  /// Nhảy lên trong một phần ba giây, tụt xuống khi hết giờ.
  double _rise(WallMech m) => game.progress.reduced
      ? 1
      : math.min(
          ((game.tick - m.calledAt) / 10).clamp(0.0, 1.0),
          (m.left / 8).clamp(0.0, 1.0),
        );

  /// Tia và lửa nằm dưới quái để vẫn nhìn rõ con nào đang tới.
  void _mechFire(Canvas canvas, double w, double h, double cell) {
    final m = game.mech;
    if (m == null || !m.active || game.tick - m.firedAt > 5) return;
    final x = (m.column - .5) * w, y = (_row - .6) * h;
    final beat = game.progress.reduced ? 1.0 : .9 + .1 * math.sin(_calm * .6);
    switch (m.rig) {
      case Rig.ray:
        for (final (k, color, a) in const [
          (.62, Color(0xff2fb8ff), .34),
          (.34, Color(0xff61e6ff), .6),
          (.12, Colors.white, .9),
        ]) {
          final half = w * k * beat;
          canvas.drawRect(
            Rect.fromLTRB(x - half, 0, x + half, y),
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(x - half, 0),
                Offset(x + half, 0),
                [
                  color.withValues(alpha: 0),
                  color.withValues(alpha: a),
                  color.withValues(alpha: a),
                  color.withValues(alpha: 0),
                ],
                const [0, .35, .65, 1],
              ),
          );
        }
      case Rig.fire:
        for (final side in const [-1, 0, 1]) {
          for (var i = 0; i < 10; i++) {
            final u = game.progress.reduced
                ? (i + .5) / 10
                : (i / 10 + _calm * .02 + (side + 1) * .03) % 1;
            _glow(
              canvas,
              Offset(x + side * (.6 + u * 1.1) * w * .8, y - u * 6.4 * h),
              cell * (.3 + u * .9),
              Color.lerp(const Color(0xffffe08a), const Color(0xffff3a12), u)!,
              (1 - u * .75) * .85,
            );
          }
        }
      case Rig.gun:
        final dash = Paint()
          ..color = const Color(0xffffe9a8)
          ..strokeWidth = cell * .09
          ..strokeCap = StrokeCap.round;
        final shift = game.progress.reduced ? 0.0 : _calm % 6 / 6;
        for (final side in const [-.42, 0.0, .42]) {
          for (var i = 0; i < 7; i++) {
            final top = y - (i + shift + (side == 0 ? .5 : 0)) * 1.7 * h;
            if (top < 0) continue;
            canvas.drawLine(
              Offset(x + side * w, top),
              Offset(x + side * w, top + .6 * h),
              dash,
            );
          }
        }
      case Rig.mortar:
    }
  }

  void _mech(Canvas canvas, double w, double h, double cell) {
    final m = game.mech;
    if (m == null) return;
    for (final b in m.bombs) {
      final to = Offset((b.x - .5) * w, b.y * h);
      final age = game.tick - b.at;
      if (age >= 0) {
        final fade = 1 - age / 9;
        _glow(canvas, to, cell * (1.1 + age * .06), Rig.mortar.color, fade);
        continue;
      }
      final t = ((game.tick - b.from) / (b.at - b.from)).clamp(0.0, 1.0);
      final from = Offset((b.startX - .5) * w, (_row - .7) * h);
      final p =
          Offset.lerp(from, to, t)! -
          Offset(0, math.sin(t * math.pi) * cell * 1.5);
      canvas.drawCircle(
        to,
        cell * 1.3 * (.5 + .5 * t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Rig.mortar.color.withValues(alpha: .5),
      );
      _glow(canvas, p, cell * .45, Rig.mortar.color, .8);
      canvas
        ..drawCircle(p, cell * .2, Paint()..color = const Color(0xff1a2a10))
        ..drawCircle(p, cell * .14, Paint()..color = Rig.mortar.color);
    }
    if (!m.active) return;
    final rise = _rise(m);
    final p = Offset((m.column - .5) * w, (_row + (1 - rise) * 1.4) * h);
    canvas.drawOval(
      Rect.fromCenter(
        center: p + Offset(0, cell * .6),
        width: cell * 1.7,
        height: cell * .5,
      ),
      Paint()..color = Color.fromRGBO(0, 0, 0, .4 * rise),
    );
    final fade = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, rise);
    if (_art?.draw(
          canvas,
          m.rig.frame(beat: _calm ~/ 6 % 8),
          p,
          cell * (m.rig == Rig.gun ? 2.5 : 2.9),
          paint: fade,
        ) !=
        true) {
      canvas.drawCircle(p, cell * .7, Paint()..color = m.rig.color);
    }
    // Hai mũi tên nhắc kéo ngang, tắt khi đã cầm lái.
    if (m.aim == null && rise == 1) {
      for (final side in const [-1, 1]) {
        final tip = p + Offset(side * cell * 1.55, 0);
        canvas.drawPath(
          Path()
            ..moveTo(tip.dx - side * cell * .2, tip.dy - cell * .24)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(tip.dx - side * cell * .2, tip.dy + cell * .24),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * .1
            ..strokeCap = StrokeCap.round
            ..color = GcColors.core,
        );
      }
    }
    // Vạch thời gian còn lại.
    final bar = Rect.fromCenter(
      center: p + Offset(0, cell * 1.02),
      width: cell * 1.6,
      height: cell * .14,
    );
    final round = Radius.circular(cell * .07);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(bar.inflate(1.5), round),
        Paint()..color = GcColors.edge,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            bar.left,
            bar.top,
            bar.width * m.left / WallMech.stay,
            bar.height,
          ),
          round,
        ),
        Paint()..color = GcColors.core,
      );
  }
}
