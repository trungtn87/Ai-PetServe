part of 'board_painter.dart';

extension MachineBoard on BoardPainter {
  void _machine(Canvas canvas, ZoneMachine m, double w, double h, double cell) {
    final kind = m.kind;
    final reduced = game.progress.reduced;
    final active = m.active > 0, age = m.duration - m.active;
    final y = (kind.first - 1) * h, bottom = kind.last * h;
    final width = columns * w;
    final progress = active && !reduced ? age / m.duration : 0.0;
    final ink = Paint()..color = m.color;
    final zone = Rect.fromLTRB(0, y, width, bottom);
    final chute = Rect.fromLTRB((m.column - 1) * w, y, m.column * w, bottom);
    final areas = switch (kind) {
      MachineKind.cocoon => [
        Rect.fromLTRB(0, y, 2 * w, bottom),
        Rect.fromLTRB(5 * w, y, width, bottom),
      ],
      MachineKind.chute => [chute],
      _ => [zone],
    };
    if (m.stored > 0 || active) {
      for (final area in areas) {
        canvas.drawRect(area, ink..color = m.color.withValues(alpha: .10));
        final edge = Path()..addRect(area.deflate(1));
        final dashes = Path();
        for (final line in edge.computeMetrics()) {
          for (double at = 0; at < line.length; at += 12) {
            dashes.addPath(line.extractPath(at, at + 7), Offset.zero);
          }
        }
        canvas.drawPath(
          dashes,
          Paint()
            ..color = m.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      }
    }
    if (active) {
      switch (kind) {
        case MachineKind.press:
          final lift = reduced
              ? 0.0
              : math.max(
                  0.0,
                  math.max(1 - age / (hz * .2), 1 - m.active / (hz * .3)),
                );
          _art?.draw(
            canvas,
            'zm_plate',
            zone.center - Offset(0, lift * 2 * h),
            7.3 * w,
            paint: Paint()
              ..color = Colors.white.withValues(alpha: 1 - lift)
              ..filterQuality = FilterQuality.medium,
          );
        case MachineKind.vent:
          final mist = Paint()
            ..shader = LinearGradient(
              colors: [
                Colors.white.withValues(alpha: .75 * (1 - progress)),
                m.color.withValues(alpha: .22 * (1 - progress)),
                Colors.white.withValues(alpha: .75 * (1 - progress)),
              ],
            ).createShader(zone);
          canvas.drawRect(zone, mist);
          for (int i = 0; i < 18; i++) {
            final pass = (_calm / 70 + i * .37) % 1;
            canvas.drawCircle(
              Offset(
                width * (i.isEven ? pass : 1 - pass),
                y + h * (.5 + i * 2.7 % 6),
              ),
              cell * (.15 + pass * .38),
              ink
                ..color = Colors.white.withValues(
                  alpha: .32 * (1 - progress) * (1 - pass),
                ),
            );
          }
        case MachineKind.acid:
          final fade = math.min(1.0, m.active / (.5 * hz));
          canvas.drawRect(
            zone,
            ink..color = m.color.withValues(alpha: .32 * fade),
          );
          if (!reduced) {
            final foam = Paint()
              ..style = PaintingStyle.stroke
              ..color = m.color.withValues(alpha: .8 * fade)
              ..strokeWidth = 1.5;
            for (int i = 0; i < 20; i++) {
              final p = (age / 49 + .61 * i) % 1;
              canvas.drawCircle(
                Offset((i + .5) * width / 20, bottom - h * (.2 + 2.6 * p)),
                cell * (.05 + .10 * p),
                foam,
              );
            }
          }
        case MachineKind.chute:
          final flow = Rect.fromLTWH(
            chute.left + .14 * w,
            0,
            w * .72,
            bottom * (reduced ? 1 : math.min(1, age / 9)),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(flow, Radius.circular(cell * .26)),
            ink..color = const Color(0xeaf56509),
          );
          for (int i = 0; i < 11; i++) {
            final p = (i / 11 + _calm / 32) % 1;
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset(chute.center.dx, flow.height * p),
                width: w * .28,
                height: h * .44,
              ),
              ink..color = const Color(0xffffce64),
            );
          }
        case MachineKind.cocoon:
          for (final x in [0.0, width]) {
            for (int i = 3; i < 14; i += 2) {
              canvas.drawCircle(
                Offset(x, (i - .5) * h),
                cell * (.75 + 1.85 * progress),
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 3
                  ..color = m.color.withValues(alpha: 1 - progress),
              );
            }
          }
      }
    }
    if (kind == MachineKind.chute) {
      _art?.draw(
        canvas,
        m.frame,
        Offset((m.displayColumn - .5) * w, .36 * h),
        1.55 * cell,
      );
    } else {
      final n = kind == MachineKind.cocoon
          ? 5
          : kind == MachineKind.vent
          ? 3
          : 1;
      for (int i = 0; i < n; i++) {
        final at = y + zone.height * (i + .5) / n;
        _art?.draw(canvas, m.frame, Offset(-.15 * w, at), 1.5 * cell);
        canvas.save();
        canvas.translate(width, 0);
        canvas.scale(-1, 1);
        _art?.draw(canvas, m.frame, Offset(-.15 * w, at), 1.5 * cell);
        canvas.restore();
      }
    }
  }
}
