part of 'board_painter.dart';

extension _BossDisplay on BoardPainter {
  void _acts(Canvas canvas, Size size, Mother m, Offset p, double cell) {
    final age = _time - m.attackAt;
    if (age >= 0 && age < 26 && !game.progress.reduced) {
      _impact(canvas, m, _stand(p, cell), cell, age / 26);
    }
    if (m.core.hp <= 0) return;
    final bar = Offset(size.width / 2, cell * 1.28);
    final width = size.width * .72, height = cell * .32;
    const gold = Color(0xffffd52a);
    final color = const [
      Color(0xfffa6651),
      Color(0xffff8826),
      Color(0xffdf3020),
    ][m.act - 1];
    void label(String text, Offset at, double scale, Color ink) =>
        _text(canvas, text, at, cell * scale, ink, bold: true, outline: true);
    label(
      '${m.kind.title(m.mad)} · Hồi ${m.act}/3',
      bar - Offset(0, cell * .43),
      .34,
      m.mad ? m.kind.tone(true) : Colors.white,
    );
    final ratio = m.core.hp / m.core.maxHp;
    _bar(canvas, bar, width, height, ratio, color);
    double x(double value) => bar.dx + (value - .5) * width;
    if (m.casting) {
      canvas.drawRect(
        Rect.fromLTRB(
          x(math.max(0, m.castGoal) / m.core.maxHp),
          bar.dy - height / 2,
          x(ratio),
          bar.dy + height / 2,
        ),
        Paint()..color = gold,
      );
    }
    for (final mark in const [.35, .70]) {
      canvas.drawLine(
        Offset(x(mark), bar.dy - height * .6),
        Offset(x(mark), bar.dy + height * .6),
        Paint()
          ..color = GcColors.edge
          ..strokeWidth = 2,
      );
    }
    final caption = bar + Offset(0, cell * .52);
    if (m.casting || m.stagger > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: caption,
            width: size.width * .97,
            height: cell * .57,
          ),
          Radius.circular(cell * .14),
        ),
        Paint()..color = const Color(0xe6071321),
      );
    }
    if (m.casting) {
      final bounds = Rect.fromCircle(
        center: _stand(p, cell),
        radius: cell * 2.35,
      );
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * .13
        ..color = const Color(0x990b1016);
      canvas.drawOval(bounds, pen);
      canvas.drawArc(
        bounds,
        -math.pi / 2,
        2 * math.pi * m.castLeft / (7 * hz),
        false,
        pen..color = gold,
      );
      label(
        '${m.move} · ${(m.castLeft / hz).ceil()}s  ·  Bắn thêm ${m.core.hp - m.castGoal} để chặn',
        caption,
        .30,
        gold,
      );
    } else if (m.stagger > 0) {
      label(
        game.tick - m.blockAt < 3 * hz
            ? 'Chặn được! Nhận thêm 50%'
            : 'Choáng · Nhận thêm 50%',
        caption,
        .4,
        GcColors.core,
      );
      if (game.progress.reduced) return;
      for (var i = 0; i < 3; i++) {
        final a = game.tick * .14 + i * math.pi * 2 / 3;
        final c = p + Offset(math.cos(a) * 1.3, math.sin(a) * .3 - 2.3) * cell;
        final star = Path();
        for (var j = 0; j < 10; j++) {
          final v =
              c +
              Offset.fromDirection(
                a + j * math.pi / 5,
                cell * (j.isEven ? .28 : .12),
              );
          if (j == 0) {
            star.moveTo(v.dx, v.dy);
          } else {
            star.lineTo(v.dx, v.dy);
          }
        }
        canvas.drawPath(star..close(), Paint()..color = gold);
      }
    }
  }

  /// Đòn lớn giáng xuống, [u] từ 0 tới 1.
  void _impact(Canvas canvas, Mother m, Offset p, double cell, double u) {
    final fade = (2 - u * 2).clamp(0.0, 1.0), color = m.kind.color;
    // Cụm nổ thứ i trễ [wait] so với đòn.
    double after(double wait) => (u - wait) / (1 - wait);
    switch (m.kind) {
      case BossKind.eye:
        for (final slot in m.locked) {
          final to = Offset(
            (slotColumn(slot) - .5) * _width,
            (slotRow(slot) - .9) * _height,
          );
          _kit
            ..beam(canvas, p, to, cell * 1.1 * (1 - u * .5), color, fade)
            ..arc(canvas, p, to, cell * 1.3, game.tick ~/ 2 + slot, color, fade)
            ..put(
              canvas,
              'zap',
              u,
              to,
              cell * 2.6,
              turn: slot * 1.0,
              plus: true,
            )
            ..ring(canvas, to, cell * (1 + 2 * u), color, fade);
        }
      case BossKind.hound:
        for (var i = 0; i < 11; i++) {
          _flame(
            canvas,
            Offset((i + .5) * 7 * _width / 11, 13.3 * _height),
            cell * (.8 + 1.5 * math.sin(u * math.pi) * (1 - .3 * (i % 3) / 2)),
          );
        }
        for (var i = 0; i < 4; i++) {
          final t = after(i * .14);
          if (t < 0 || t >= 1) continue;
          _kit.boom(
            canvas,
            Offset((1 + (i * 3) % 7) * _width, 12.6 * _height),
            cell * 1.7,
            t,
            i * 7 + m.attackAt,
          );
        }
      case BossKind.giant:
        for (var i = 0; i < 14; i++) {
          final wait = (i % 5) * .09, fall = (u - wait) / .35;
          if (fall < 0) continue;
          final to = Offset(
            ((i * 5) % 14 + .5) * 7 * _width / 14,
            (11.6 + (i * 3 % 5) * .45) * _height,
          );
          if (fall < 1) {
            final head = to - Offset(cell * .5, cell * 5) * (1 - fall);
            _kit.tracer(
              canvas,
              head - Offset(cell * .15, cell * 1.5),
              head,
              cell * .6,
              color,
            );
            continue;
          }
          final t = after(wait + .35);
          if (t >= 1) continue;
          _kit.put(canvas, 'acid', t, to, cell * 2, turn: i * 1.0);
        }
      case BossKind.queen when m.mad:
        final t = after(.42);
        if (t < 0 || t >= 1) return;
        final at = Offset(p.dx, 12.8 * _height);
        _kit
          ..boom(canvas, at, cell * 2.8, t, m.attackAt)
          ..put(canvas, 'steel', t, at, cell * 6, turn: 1);
      case BossKind.queen:
        for (final side in const [-1.0, 1.0]) {
          final from = p + Offset(side * _width, cell * .4);
          _kit
            ..put(canvas, 'acid', u, from, cell * 3.6, turn: side)
            ..ring(canvas, from, cell * (1 + 3.4 * u), color, fade);
        }
    }
  }
}
