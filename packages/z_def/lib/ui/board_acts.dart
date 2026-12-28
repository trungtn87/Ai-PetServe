part of 'board_painter.dart';

extension _BossDisplay on BoardPainter {
  void _acts(Canvas canvas, Size size, Mother m, Offset p, double cell) {
    final age = game.tick - m.attackAt;
    if (age >= 0 && age < 21 && !game.progress.reduced) {
      _impact(canvas, m, p, cell, age / 21);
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
      final bounds = Rect.fromCircle(center: p, radius: cell * 1.82);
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
        final c = p + Offset(math.cos(a) * .86, math.sin(a) * .22 - 1.4) * cell;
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

  void _impact(Canvas canvas, Mother m, Offset p, double cell, double u) {
    final ink = Paint()..color = m.kind.color.withValues(alpha: 1 - u);
    switch (m.kind) {
      case BossKind.eye:
        for (final slot in m.locked) {
          final to = Offset(
            (slotColumn(slot) - .5) * _width,
            (slotRow(slot) - .9) * _height,
          );
          canvas.drawLine(p, to, ink..strokeWidth = cell * .18);
          canvas.drawLine(
            p,
            to,
            Paint()
              ..color = Colors.white
              ..strokeWidth = 2,
          );
        }
      case BossKind.hound:
        for (var i = 0; i < 16; i++) {
          _flame(
            canvas,
            Offset((i + .5) * 7 * _width / 16, 13.4 * _height),
            cell * (1 + math.sin(u * math.pi)),
          );
        }
      case BossKind.giant:
        for (var i = 0; i < 24; i++) {
          final bottom = Offset(
            ((i * 7) % 24 + .5) * 7 * _width / 24,
            (9 + 4.5 * u - (i % 4) * .3) * _height,
          );
          canvas.drawLine(
            bottom - Offset(cell * .2, cell * .6),
            bottom,
            ink..strokeWidth = cell * .12,
          );
        }
      case BossKind.queen:
        if (m.mad) return;
        for (final side in [-1, 1]) {
          final from = p + Offset(side * _width, 0);
          for (var i = 0; i < 12; i++) {
            canvas.drawCircle(
              from + Offset.fromDirection(math.pi * i / 6, 2 * cell * u),
              cell * .16,
              ink,
            );
          }
        }
    }
  }
}
