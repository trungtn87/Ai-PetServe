part of 'board_painter.dart';

extension _GardenPainter on BoardPainter {
  void _garden(Canvas canvas, Size size, double w, double h, double cell) {
    final time = game.progress.reduced ? 0 : game.tick;
    for (final t in game.towers) {
      if (t.type != TowerType.swamp || t.offline > 0) continue;
      final rect = Rect.fromLTRB(
        (t.left - 1) * w,
        (t.top - 1) * h,
        t.right * w,
        t.bottom * h,
      );
      final pond = RRect.fromRectAndRadius(
        rect.deflate(2),
        Radius.circular(cell * .35),
      );
      canvas.drawRRect(pond, Paint()..color = const Color(0xbb784f35));
      final ripple = Paint()
        ..color = t.fusion == null ? const Color(0xbbe5b578) : GcColors.mutation
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7;
      canvas.drawRRect(pond, ripple);
      for (int i = 0; i < t.width * 3; i++) {
        final p = Offset(
          (t.left - .5 + i % t.width) * w,
          rect.top + rect.height * ((i ~/ t.width) + .5) / 3,
        );
        final rad = cell * (.23 + .08 * math.sin(time * .08 + i * 5));
        canvas.drawOval(
          Rect.fromCenter(center: p, width: rad * 2, height: rad * .7),
          ripple,
        );
        canvas.drawCircle(
          p - Offset(rad * .72, rad * .3),
          cell * .045,
          Paint()..color = GcColors.cannon,
        );
      }
    }
    for (final c in game.clouds) {
      for (final dy in [-1.0, 0.0, 1.0]) {
        _spores(canvas, Offset((c.column - .5) * w, (c.y + dy) * h), cell, .82);
      }
    }
    if (game.progress.reduced) return;
    final rect = Offset.zero & size;
    switch (game.scenario.weather) {
      case Weather.clear:
        break;
      case Weather.fog:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99eef3fa), Color(0x00dce8ec)],
              stops: [0, .48],
            ).createShader(rect),
        );
      case Weather.sun:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment.topRight,
              radius: 1.8,
              colors: [Color(0x63ffdb67), Color(0x12ffed94)],
            ).createShader(rect),
        );
      case Weather.rain:
        final paint = Paint()
          ..color = const Color(0x8866deff)
          ..strokeWidth = 1.4;
        for (int i = 0; i < 72; i++) {
          final p = Offset(
            (i * 71 - time * 2) % size.width,
            (i * 139 + time * 8) % size.height,
          );
          canvas.drawLine(p, p + Offset(-.07, .28) * cell, paint);
        }
      case Weather.wind:
        for (int i = 0; i < 16; i++) {
          final p = Offset(
            (i * 137 + time * 3) % size.width,
            (i * 79 + 12 * math.sin(time * .1 + i)) % size.height,
          );
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(.6 * math.sin(time * .08 + i));
          canvas.drawLine(
            Offset(-cell * .46, 0),
            Offset.zero,
            Paint()..color = const Color(0x66d1ef91),
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: cell * .26,
              height: cell * .115,
            ),
            Paint()..color = const Color(0xb6bbe858),
          );
          canvas.restore();
        }
    }
  }

  void _weatherBadge(Canvas canvas, Size size) {
    final w = game.scenario.weather;
    final painter = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: String.fromCharCode(w.icon.codePoint),
            style: TextStyle(
              fontFamily: w.icon.fontFamily,
              fontSize: 14,
              color: GcColors.core,
            ),
          ),
          TextSpan(
            text: ' ${w.label}',
            style: textStyle.copyWith(
              fontSize: 12,
              color: GcColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final p = Offset(size.width - painter.width - 11, 7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (p & painter.size).inflate(4),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xd9101c19),
    );
    painter.paint(canvas, p);
    painter.dispose();
  }

  void _wrap(Canvas canvas, Offset p, double cell) {
    for (int i = -1; i <= 1; i++) {
      final rect = Rect.fromCenter(
        center: p + Offset(0, i * cell * .14),
        width: cell * .68,
        height: cell * .24,
      );
      canvas.drawArc(
        rect,
        0,
        math.pi,
        false,
        Paint()
          ..color = GcColors.pulse
          ..strokeWidth = cell * .065
          ..style = PaintingStyle.stroke,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: rect.centerRight,
          width: cell * .18,
          height: cell * .1,
        ),
        Paint()..color = GcColors.core,
      );
    }
  }

  void _spores(Canvas canvas, Offset p, double cell, double alpha) {
    for (int i = 0; i < 13; i++) {
      final point = p + Offset.fromDirection(i * 2.4, cell * .035 * i);
      canvas.drawCircle(
        point,
        cell * .18,
        Paint()..color = GcColors.mutation.withValues(alpha: alpha * .26),
      );
      canvas.drawCircle(
        point,
        cell * (i.isEven ? .042 : .065),
        Paint()
          ..color = (i.isEven ? GcColors.pulse : GcColors.mutation).withValues(
            alpha: alpha,
          ),
      );
    }
  }

  /// Đá phủ rêu và hào nước của bản đồ, vẽ dưới bọ và tháp.
  void _map(Canvas canvas, double w, double h, double cell) {
    final layout = game.scenario.layout;
    if (layout == MapLayout.straight) return;
    final time = game.progress.reduced ? 0 : game.tick;
    if (layout == MapLayout.moat) {
      final water = Rect.fromLTWH(0, 6 * h + h * .12, columns * w, h * .76);
      canvas.drawRect(water, Paint()..color = const Color(0xcc2f6f8f));
      final wave = Paint()
        ..color = const Color(0x9989d4f0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (int i = 0; i < columns * 2; i++) {
        final x = (i + .5) * w / 2;
        final y = water.center.dy + math.sin(time * .06 + i) * h * .12;
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(x, y),
            width: w * .32,
            height: h * .16,
          ),
          0,
          math.pi,
          false,
          wave,
        );
      }
      for (final c in [1, 4, 7]) {
        final leaf = Offset((c - .5) * w + w * .18, water.center.dy - h * .08);
        canvas.drawOval(
          Rect.fromCenter(center: leaf, width: cell * .34, height: cell * .22),
          Paint()..color = const Color(0xff5ea85e),
        );
      }
    }
    for (int row = 1; row < wallRow; row++) {
      for (int c = 1; c <= columns; c++) {
        if (!layout.rock(c, row)) continue;
        final rect = Rect.fromLTWH((c - 1) * w, (row - 1) * h, w, h).deflate(2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(cell * .22)),
          Paint()..color = const Color(0xff6b6457),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * .38),
            Radius.circular(cell * .22),
          ),
          Paint()..color = const Color(0xff5f8f4e),
        );
        for (final dx in [.28, .62]) {
          canvas.drawCircle(
            Offset(rect.left + rect.width * dx, rect.top + rect.height * .68),
            cell * .05,
            Paint()..color = const Color(0x553a332b),
          );
        }
      }
    }
  }

  void _mapBadge(Canvas canvas, Size size) {
    final m = game.scenario.layout;
    final painter = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: String.fromCharCode(m.icon.codePoint),
            style: TextStyle(
              fontFamily: m.icon.fontFamily,
              fontSize: 14,
              color: GcColors.energy,
            ),
          ),
          TextSpan(
            text: ' ${m.label}',
            style: textStyle.copyWith(
              fontSize: 12,
              color: GcColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const p = Offset(11, 7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (p & painter.size).inflate(4),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xd9101c19),
    );
    painter.paint(canvas, p);
    painter.dispose();
  }

  /// Thanh máu từng cổng ngay trên rào đá.
  void _gateBars(Canvas canvas, Size size, double w, double h) {
    final gates = game.layout.gates;
    final walls = game.gateWalls, maxima = game.gateMaxWalls;
    final thick = 3 + (game.maxWall - wallHp) / 100;
    for (final (i, g) in gates.indexed) {
      final left = (g.left - 1) * w, width = (g.right - g.left + 1) * w;
      if (gates.length > 1) {
        canvas.drawRect(
          Rect.fromLTWH(left + 1, 13 * h, width - 2, thick),
          Paint()..color = const Color(0x66101c19),
        );
      }
      final ratio = maxima[i] == 0 ? 0.0 : walls[i] / maxima[i];
      canvas.drawRect(
        Rect.fromLTWH(
          left + (gates.length > 1 ? 1 : 0),
          13 * h,
          (width - (gates.length > 1 ? 2 : 0)) * ratio,
          thick,
        ),
        Paint()
          ..color = gates.length > 1 && ratio < .6
              ? GcColors.enemy
              : GcColors.core,
      );
    }
  }
}
