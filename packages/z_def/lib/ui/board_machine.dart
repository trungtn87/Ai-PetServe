part of 'board_painter.dart';

extension _MachineBoard on BoardPainter {
  Offset _movingCenter(Robot r, Size size) {
    final target = BoardPainter.robotCenter(r, size, game.tick);
    final w = size.width / columns, h = size.height / wallRow;
    final m = game.machine;
    if (m == null ||
        m.slides.isEmpty ||
        m.elapsed >= 9 ||
        game.progress.reduced) {
      return _glide(r, target, w, h);
    }
    final from = m.slides[r];
    if (from == null) return _glide(r, target, w, h);
    final start = Offset(
      (from.x - .5) * w,
      from.y.clamp(.35, BoardPainter._reach) * h,
    );
    return Offset.lerp(
      start,
      target,
      Curves.easeOut.transform(((m.elapsed - 1 + _part) / 9).clamp(0, 1)),
    )!;
  }

  void _pressPlate(Canvas canvas, MachineState m, double w, double h) {
    final age = m.elapsed + (fx?.after ?? 0);
    if (!m.running || age >= m.duration) return;
    final still = game.progress.reduced;
    final lift = still
        ? 0.0
        : age < 6
        ? 1 - age / 6
        : ((age - 15) / 6).clamp(0.0, 1.0);
    _art?.draw(
      canvas,
      'zm_plate',
      Offset(
        columns * w / 2,
        (m.kind.top - 1 + m.kind.bottom) * h / 2 - 3 * h * lift,
      ),
      7.3 * w,
      paint: Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: 1 - lift),
    );
  }

  void _machine(Canvas canvas, MachineState m, double w, double h) {
    final kind = m.kind, color = kind.color;
    final top = (kind.top - 1) * h, bottom = kind.bottom * h;
    final chute = kind == ZoneMachine.chute;
    final x = chute ? (m.column - .5) * w : 0.0;
    final area = Rect.fromLTRB(
      chute ? x - w * .6 : 0,
      top,
      chute ? x + w * .6 : columns * w,
      bottom,
    );
    if (m.charges > 0) {
      if (kind == ZoneMachine.cocoon) {
        _boundary(canvas, Rect.fromLTRB(0, top, 2 * w, bottom), color);
        _boundary(canvas, Rect.fromLTRB(5 * w, top, 7 * w, bottom), color);
      } else {
        _boundary(canvas, area, color);
      }
    }
    final still = game.progress.reduced;
    final age = m.elapsed + (fx?.after ?? 0);
    final active = m.running && age < m.duration;
    final frame = kind.frame(active);
    if (active) {
      final t = age / m.duration;
      switch (kind) {
        case ZoneMachine.press:
          break; // Tấm ép vẽ trên thân quái.
        case ZoneMachine.vent:
          final fog = Paint();
          final progress = still ? 1.0 : math.min(1.0, age / 12);
          final opacity = math.min(1.0, (1 - t) * 3);
          canvas.drawRect(
            area,
            Paint()..color = color.withValues(alpha: .18 * opacity),
          );
          for (int i = 0; i < 12; i++) {
            final left = i.isEven;
            final center = Offset(
              (left ? 0 : columns) * w +
                  (left ? 1 : -1) *
                      progress *
                      w *
                      (1.5 + math.sin(i + _calm * .04)),
              top + (i + .5) / 12 * area.height,
            );
            final cloud = Rect.fromCenter(
              center: center,
              width: w * 5,
              height: h * 2.8,
            );
            fog.shader = RadialGradient(
              colors: [
                Colors.white.withValues(alpha: .55 * opacity),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(cloud);
            canvas.drawOval(cloud, fog);
          }
        case ZoneMachine.acid:
          final fade = math.min(1.0, (m.duration - age) / (hz * .5));
          canvas.drawRect(
            area,
            Paint()..color = color.withValues(alpha: .32 * fade),
          );
          final bubbles = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = color.withValues(alpha: .8 * fade);
          canvas.drawRect(area, bubbles);
          if (!still) {
            for (int i = 0; i < 26; i++) {
              final p = (i * .618 + age / 65) % 1;
              canvas.drawCircle(
                Offset(
                  (.15 + (i * 1.77) % 6.7) * w,
                  bottom - h * (.1 + 2.8 * p),
                ),
                w * (.035 + .045 * p),
                bubbles,
              );
            }
          }
        case ZoneMachine.chute:
          final length = bottom * (still ? 1.0 : math.min(1.0, age / 8));
          final stream = Rect.fromLTWH(x - w * .48, 0, w * .96, length);
          canvas.drawRect(area, Paint()..color = color.withValues(alpha: .23));
          canvas.drawRRect(
            RRect.fromRectAndRadius(stream, Radius.circular(.35 * w)),
            Paint()
              ..shader = const LinearGradient(
                colors: [
                  Color(0xffa73c10),
                  Color(0xfffc7820),
                  Color(0xffff9b32),
                  Color(0xffbd460c),
                ],
              ).createShader(stream),
          );
          for (int i = 0; i < 13; i++) {
            final y = ((i * 2.57 + _calm * .14) % 13) * h;
            if (y < length - h * .3) {
              canvas.drawOval(
                Rect.fromCenter(
                  center: Offset(x + w * .17 * math.sin(i), y),
                  width: .24 * w,
                  height: .44 * h,
                ),
                Paint()..color = const Color(0xffffdb72),
              );
            }
          }
        case ZoneMachine.cocoon:
          final ring = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: still ? .8 : 1 - t);
          for (final side in [0.0, columns * w]) {
            for (int i = 0; i < 5; i++) {
              final c = Offset(side, area.top + area.height * (i + .5) / 5);
              canvas.drawCircle(c, w * (still ? 1 : .35 + 1.9 * t), ring);
              canvas.drawCircle(
                c,
                w * (still ? .9 : .2 + 1.85 * t),
                Paint()..color = color.withValues(alpha: .22 * (1 - t)),
              );
            }
          }
      }
    }
    if (chute) {
      _art?.draw(
        canvas,
        frame,
        Offset((active ? x : ((fx?.chuteX ?? m.column) - .5) * w), .75 * h),
        1.55 * w,
      );
      return;
    }
    final count = kind == ZoneMachine.cocoon
        ? 5
        : kind == ZoneMachine.vent
        ? 3
        : 1;
    for (int i = 0; i < count; i++) {
      final y = area.top + (i + .5) * area.height / count;
      _art?.draw(canvas, frame, Offset(-w * .12, y), 1.38 * w);
      canvas.save();
      canvas.translate(columns * w, 0);
      canvas.scale(-1, 1);
      _art?.draw(canvas, frame, Offset(-w * .12, y), 1.38 * w);
      canvas.restore();
    }
  }

  void _boundary(Canvas canvas, Rect area, Color color) {
    canvas.drawRect(area, Paint()..color = color.withValues(alpha: .1));
    final edge = Path()..addRect(area);
    final dashes = Path();
    final metric = edge.computeMetrics().first;
    for (double d = 0; d < metric.length; d += 13) {
      dashes.addPath(metric.extractPath(d, d + 7), Offset.zero);
    }
    canvas.drawPath(
      dashes,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: .85),
    );
  }
}

/// Khi máy trúng cả bầy, gộp băng và cáp cùng màu thành từng đường vẽ.
class _CrowdEffects {
  final ice = Path(), cables = Path(), locks = Path();
  void wrap(Offset p, double cell) {
    for (int i = -1; i <= 1; i++) {
      cables.addArc(
        Rect.fromCenter(
          center: p + Offset(0, i * cell * .16),
          width: cell * .76,
          height: cell * .26,
        ),
        0,
        math.pi,
      );
    }
    locks.addOval(
      Rect.fromCircle(center: p + Offset(0, cell * .14), radius: cell * .09),
    );
  }

  void paint(Canvas canvas, double cell) {
    canvas.drawPath(
      cables,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * .11
        ..color = GcColors.edge,
    );
    canvas.drawPath(
      cables,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * .065
        ..color = const Color(0xffb9c5d1),
    );
    canvas.drawPath(locks, Paint()..color = const Color(0xffffc21f));
    canvas.drawPath(ice, Paint()..color = const Color(0xd9dff8ff));
  }
}
