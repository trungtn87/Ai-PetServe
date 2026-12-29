part of 'board_painter.dart';

extension _MissionArt on BoardPainter {
  void _missionArt(Canvas canvas, Mission m, Size size, double cell) {
    void sprite(String frame, Offset center, [double scale = 2.35]) {
      if (_art?.draw(canvas, frame, center, cell * scale) != true) {
        canvas.drawCircle(center, cell * .45, Paint()..color = GcColors.energy);
      }
    }

    if (m.maxHealth > 0) {
      final truck = m.kind == MissionKind.truck;
      if (truck && game.wave < 2) return;
      final p = _glide(
        m,
        Offset((m.x - .5) * _width, m.y.clamp(.35, 12.3) * _height),
        _width,
        _height,
      );
      final moving = game.fighting && game.waveTick < Mission.leg;
      final name = !truck
          ? 'driller'
          : m.failed
          ? 'truck'
          : switch (m.direction) {
              -1 => 'truckl',
              1 => 'truckr',
              _ => 'truck',
            };
      final frame = !truck
          ? _calm ~/ 5 % 4
          : moving
          ? _calm ~/ 5 % 2
          : 0;
      sprite('${name}_${m.failed ? "x" : frame}', p);
      if (!m.failed) {
        final ratio = m.health / m.maxHealth;
        final tint = ratio >= .3
            ? const Color(0xff8bec57)
            : _calm % 16 < 10
            ? const Color(0xffff4848)
            : const Color(0xffffaaaa);
        _bar(canvas, p - Offset(0, cell * .82), cell * 1.17, 6, ratio, tint);
      }
      return;
    }
    if (m.wreck case final wreck? when _now - m.destroyedAt < hz) {
      sprite('hive_x', BoardPainter.robotCenter(wreck, size));
    }
    final r = m.target;
    if (r == null) return;
    final p = _movingCenter(r, size);
    final hive = r.role == MissionRole.hive;
    final carrying = r.role == MissionRole.carrier;
    if (hive) {
      sprite('hive_${_calm ~/ 6 % 4}', p);
      final remaining = Mission.incubation - (game.tick - r.born);
      final ratio = remaining / Mission.incubation;
      final color = ratio < .3 ? GcColors.enemy : const Color(0xffc0f96a);
      canvas.drawArc(
        Rect.fromCircle(center: p, radius: cell * .9),
        -math.pi / 2,
        2 * math.pi * ratio,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      _text(
        canvas,
        'Nở sau ${(remaining / hz).ceil()}s',
        Offset(p.dx.clamp(cell, size.width - cell), p.dy + cell),
        cell * .3,
        GcColors.text,
        bold: true,
        outline: true,
      );
    } else {
      sprite('${carrying ? "thiefc" : "thief"}_${_calm ~/ 4 % 8}', p, 2.2);
      _text(
        canvas,
        carrying ? 'Đang ôm lõi!' : 'Kẻ trộm',
        Offset(p.dx.clamp(cell * 1.12, size.width - cell * 1.12), p.dy - cell),
        cell * .3,
        carrying ? GcColors.energy : GcColors.text,
        bold: true,
        outline: true,
      );
    }
    _bar(
      canvas,
      p - Offset(0, cell * (hive ? 1.08 : .73)),
      cell * 1.05,
      5,
      r.hp / r.maxHp,
    );
  }

  void _missionBar(Canvas canvas, Mission m, Size size) {
    final (total, done, detail, color) = switch (m.kind) {
      MissionKind.truck => (
        m.waves - 1,
        math.max(0, game.wave - 1),
        'Xe còn ${m.percent}%',
        GcColors.pulse,
      ),
      MissionKind.drill => (
        m.waves,
        game.durations.length,
        'Máy còn ${m.percent}%',
        GcColors.pulse,
      ),
      MissionKind.hive => (3, m.destroyed, '', const Color(0xffbcf066)),
      MissionKind.thief => (3, 3 - m.lost, '', GcColors.energy),
    };
    final progress = switch (m.kind) {
      MissionKind.truck => 'Chặng $done/$total · $detail',
      MissionKind.drill => 'Mẻ $done/$total · $detail',
      MissionKind.hive => 'Đã phá $done/3',
      MissionKind.thief => 'Còn $done/3 lõi',
    };
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTWH(6, 34, size.width - 12, 34),
      const Radius.circular(9),
    );
    canvas.drawRRect(panel, Paint()..color = const Color(0xf8121d2a));
    canvas.drawRRect(
      panel,
      Paint()
        ..color = color.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    _text(
      canvas,
      '${m.kind.label} · $progress',
      Offset(size.width / 2, 46),
      math.min(13, size.width / 27),
      Colors.white,
      bold: true,
    );
    final width = (size.width - 36) / total;
    for (int i = 0; i < total; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(20 + i * width, 58, width - 4, 5),
          const Radius.circular(3),
        ),
        Paint()..color = i < done ? color : const Color(0xff3b4957),
      );
    }
  }
}
