part of 'board_painter.dart';

(BattleMap, double, double, Zone, bool, int)? _laneKey;
ui.Picture? _lanePicture;

/// Bản đồ, vùng hiệu ứng, đạn và thời tiết của trận.
extension _Effects on BoardPainter {
  void _glow(
    Canvas canvas,
    Offset c,
    double radius,
    Color color, [
    double alpha = 1,
  ]) {
    final tint = color.withValues(alpha: (color.a * alpha).clamp(0, 1));
    final glow = _art?.glow;
    if (glow == null) {
      canvas.drawCircle(
        c,
        radius * .6,
        Paint()..color = tint.withValues(alpha: tint.a * .5),
      );
      return;
    }
    canvas.drawImageRect(
      glow,
      const Rect.fromLTWH(0, 0, 64, 64),
      Rect.fromCircle(center: c, radius: radius),
      Paint()..colorFilter = ColorFilter.mode(tint, BlendMode.modulate),
    );
  }

  void _flake(Canvas canvas, Offset c, double r, [double alpha = 1]) {
    final paint = Paint()
      ..color = const Color(0xffe6faff).withValues(alpha: alpha)
      ..strokeWidth = math.max(1.4, r * .2)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final d = Offset.fromDirection(i * math.pi / 3 + r, r);
      canvas.drawLine(c - d, c + d, paint);
    }
  }

  /// Khối thép và rãnh axit của bản đồ, vẽ dưới quái và tháp.
  void _map(Canvas canvas, double w, double h, double cell) {
    if (game.scenario.lanes case final lanes?) {
      _lanes(canvas, lanes, w, h, cell);
      return;
    }
    final layout = game.scenario.layout;
    if (layout == MapLayout.straight) return;
    if (layout == MapLayout.moat) {
      final c = Offset(columns * w / 2, 6.5 * h);
      if (_art?.draw(
            canvas,
            'channel_${_calm ~/ 6 % 4}',
            c,
            7.3 * w,
            paint: Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = const ColorFilter.mode(
                Color(0x737cc21a),
                BlendMode.srcATop,
              ),
          ) !=
          true) {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: columns * w, height: h * .8),
          Paint()..color = const Color(0xff8fd43a),
        );
      }
    }
    if (_yardReady) {
      _once(canvas, layout, w, h, (c) => _yard(c, layout.rock, w, h));
      return;
    }
    for (var row = 1; row < wallRow; row++) {
      for (var c = 1; c <= columns; c++) {
        if (!layout.rock(c, row)) continue;
        final rect = Rect.fromLTWH((c - 1) * w, (row - 1) * h, w, h);
        if (_art?.draw(
              canvas,
              'block_0',
              rect.center - Offset(0, cell * .12),
              cell * 1.74,
              paint: _tinted,
            ) ==
            true) {
          continue;
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(2), const Radius.circular(8)),
          Paint()..color = GcColors.stone,
        );
      }
    }
  }

  /// Đường đi và khối thép của bản đồ nhiều đường. Không đổi trong trận nên
  /// chỉ dựng một lần rồi dùng lại.
  void _lanes(Canvas canvas, LaneMap map, double w, double h, double cell) {
    _once(canvas, map, w, h, (c) => _drawLanes(c, map, w, h, cell));
  }

  /// Phần đứng yên của bản đồ, ghi một lần rồi dán lại.
  void _once(
    Canvas canvas,
    BattleMap map,
    double w,
    double h,
    void Function(Canvas canvas) draw,
  ) {
    final ready = _yardReady || _art?.picture('base') != null;
    final key = (map, w, h, zone, ready, game.positions.length);
    if (_laneKey != key) {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder));
      _lanePicture?.dispose();
      _lanePicture = recorder.endRecording();
      _laneKey = key;
    }
    canvas.drawPicture(_lanePicture!);
  }

  void _drawLanes(Canvas canvas, LaneMap map, double w, double h, double cell) {
    final road = Paint()..color = const Color(0x2ee1e8f5);
    for (final c in map.cells) {
      canvas.drawRect(
        Rect.fromLTWH((c.column - 1) * w, (c.row - 1) * h, w, h),
        road,
      );
    }
    final many = map.lanes.length;
    for (final (i, lane) in map.lanes.indexed) {
      final shift = (i - (many - 1) / 2) * cell * .08;
      final points = [
        Offset((lane.first.column - .5) * w, 0),
        for (final c in lane) Offset((c.column - .5) * w, (c.row - .5) * h),
        Offset((lane.last.column - .5) * w, 13 * h),
      ];
      final path = Path()..moveTo(points.first.dx + shift, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx + shift, p.dy + shift);
      }
      final paint = Paint()
        ..color = laneColors[i].withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.6, cell * .055)
        ..strokeCap = StrokeCap.round;
      for (final m in path.computeMetrics()) {
        for (var at = 0.0; at < m.length; at += cell * .42) {
          canvas.drawPath(m.extractPath(at, at + cell * .22), paint);
        }
      }
    }
    if (_yardReady) {
      _yard(canvas, map.rock, w, h);
      return;
    }
    final block = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(zone.block, BlendMode.modulate);
    for (var row = 1; row < wallRow; row++) {
      for (var c = 1; c <= columns; c++) {
        if (!map.rock(c, row) || game.positions.contains(slotAt(c, row))) {
          continue;
        }
        final rect = Rect.fromLTWH((c - 1) * w, (row - 1) * h, w, h);
        if (_art?.draw(
              canvas,
              'block_0',
              rect.center - Offset(0, cell * .06),
              cell * 1.74,
              paint: block,
            ) ==
            true) {
          continue;
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(6)),
          Paint()..color = GcColors.deck,
        );
      }
    }
  }

  /// Chiêu của ba trùm mới.
  void _bossMoves(Canvas canvas, double w, double h, double cell) {
    final m = game.mother;
    if (m == null || m.kind == BossKind.queen) return;
    final still = game.progress.reduced;
    Offset at(double column, double y) => Offset((column - .5) * w, y * h);
    final mouth = at(4, m.core.y + .6);
    final burst = _time - m.burstAt;
    if (burst >= 0 && burst < 16 && !still) {
      final u = burst / 16;
      final c = m.kind == BossKind.giant
          ? at(m.burstColumn.toDouble(), m.core.y - .4)
          : at(4, m.core.y);
      _glow(canvas, c, cell * (1.2 + u * 1.6), m.kind.color, 1 - u);
      _kit
        ..put(
          canvas,
          m.kind == BossKind.giant ? 'acid' : 'zap',
          u,
          c,
          cell * 4.4,
          turn: 1.3,
          plus: m.kind != BossKind.giant,
        )
        ..ring(canvas, c, cell * (1 + 4 * u), m.kind.color, 1 - u);
    }
    final age = _time - m.castAt;
    if (age < 0 || age >= 18) return;
    final u = age / 18;
    for (final target in m.targets) {
      if (m.kind == BossKind.giant) {
        final to = Offset(
          (slotColumn(target) - .5) * w,
          (slotRow(target) - .5) * h,
        );
        final p =
            Offset.lerp(mouth, to, u)! -
            Offset(0, math.sin(u * math.pi) * cell * 1.6);
        _toxic(canvas, p, cell * .8, 1);
        _glow(canvas, p, cell * .7, m.kind.color, .9);
        if (_art?.sprite(
              canvas,
              'fx_goo',
              p,
              cell * .8,
              turn: u * 5,
              tint: m.kind.color,
            ) !=
            true) {
          canvas.drawCircle(p, cell * .24, Paint()..color = m.kind.color);
        }
      } else {
        // Luồng lửa từ miệng xuống tường, loe dần.
        final x = target.toDouble(), top = m.core.y + 1, bottom = 13.0;
        final reach = (bottom - top) * math.min(1, u * 2);
        final fade = (2 - u * 2).clamp(0.0, 1.0);
        if (still) {
          _glow(canvas, at(x, bottom), cell, const Color(0xffff7a1a), fade);
          continue;
        }
        _kit.jet(
          canvas,
          (v, i) => (
            at(x + math.sin(i * 2.4) * .16 * v, top + reach * v),
            cell * (.7 + v * 1.1) * (.4 + .6 * fade),
          ),
          7,
          _time * .06,
        );
        final head = at(x, top + reach);
        _glow(canvas, head, cell, const Color(0xffff7a1a), fade);
      }
    }
  }

  void _bolt(Canvas canvas, Offset c, double r, [double alpha = 1]) {
    final path = Path()
      ..moveTo(c.dx + r * .2, c.dy - r)
      ..lineTo(c.dx - r * .7, c.dy + r * .2)
      ..lineTo(c.dx - r * .1, c.dy + r * .2)
      ..lineTo(c.dx - r * .3, c.dy + r)
      ..lineTo(c.dx + r * .7, c.dy - r * .3)
      ..lineTo(c.dx + r * .1, c.dy - r * .3)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .3
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xff5a3a00).withValues(alpha: alpha),
    );
    canvas.drawPath(
      path,
      Paint()..color = GcColors.energy.withValues(alpha: alpha),
    );
  }

  /// Vũng axit của Bể axit.
  void _zones(Canvas canvas, double w, double h, double cell) {
    for (final t in game.towers) {
      if (t.type != TowerType.swamp || t.offline > 0) continue;
      final rect = Rect.fromLTRB(
        (t.left - 1) * w,
        (t.top - 1) * h,
        t.right * w,
        t.bottom * h,
      );
      final poison = t.fusion != null;
      final pool = RRect.fromRectAndRadius(
        rect.deflate(3),
        Radius.circular(cell * .4),
      );
      canvas.drawRRect(
        pool,
        Paint()
          ..color = poison ? const Color(0x807a35b8) : const Color(0x80a8c81e),
      );
      canvas.drawRRect(
        pool,
        Paint()
          ..color = poison ? GcColors.mutation : const Color(0xffe4f46a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      for (var i = 0; i < t.width * 4; i++) {
        final phase = ((_calm + i * 17) % 45) / 45;
        final p = Offset(
          rect.left + rect.width * ((i * .37 + .13) % 1),
          rect.top + rect.height * ((i * .61 + .2) % 1),
        );
        canvas.drawCircle(
          p,
          cell * (.05 + .1 * phase),
          Paint()
            ..color = (poison ? GcColors.mutation : const Color(0xfff2ff9a))
                .withValues(alpha: (1 - phase) * .8),
        );
      }
    }
  }

  void _fires(Canvas canvas, double w, double h, double cell) {
    for (final (c, row) in game.fireCells) {
      final center = Offset((c - .5) * w, (row - .5) * h);
      if (game.stoneAt(c, row)) {
        for (var i = 0; i < 5; i++) {
          final base =
              center + Offset((i - 2) * w * .2, (i.isEven ? .28 : .08) * h);
          final tall = cell * (i.isEven ? .46 : .6);
          final spike = Path()
            ..moveTo(base.dx - tall * .2, base.dy)
            ..lineTo(base.dx, base.dy - tall)
            ..lineTo(base.dx + tall * .2, base.dy)
            ..close();
          canvas.drawPath(spike, Paint()..color = const Color(0xffd5dee7));
          canvas.drawPath(
            Path()
              ..moveTo(base.dx, base.dy - tall)
              ..lineTo(base.dx + tall * .2, base.dy)
              ..lineTo(base.dx, base.dy)
              ..close(),
            Paint()..color = const Color(0xff7d8a97),
          );
        }
        continue;
      }
      _glow(canvas, center, cell * .9, const Color(0xffff6a1c), .8);
      for (var i = -1; i <= 1; i++) {
        final flick = 1 + .15 * math.sin(_calm * .45 + i * 2 + c);
        _flame(
          canvas,
          center + Offset(i * w * .27, h * (i == 0 ? .34 : .22)),
          cell * (i == 0 ? .66 : .46) * flick,
        );
      }
    }
  }

  /// Bình độc nằm chờ trên đường, bay vòng cung từ tháp ra lúc mới thả.
  void _jars(Canvas canvas, double w, double h, double cell) {
    for (final j in game.jars) {
      final spot = Offset(
        (j.column - .5) * w,
        j.y.clamp(.35, BoardPainter._reach) * h,
      );
      final fly = game.progress.reduced
          ? 1.0
          : ((_time - j.born) / Gadgets.fuse).clamp(0.0, 1.0);
      final from = Offset(
        (j.source.column - .5) * w,
        (slotRow(j.source.slot) - 1) * h,
      );
      final p =
          Offset.lerp(from, spot, fly)! - Offset(0, cell * 4 * fly * (1 - fly));
      if (fly == 1) {
        final pulse = game.progress.reduced
            ? .5
            : .5 + .5 * math.sin((_calm + j.born) * .25);
        _glow(canvas, p, cell * .55, GcColors.pulse, .3 + .3 * pulse);
      }
      if (_art?.draw(canvas, 'bottle_0', p, cell * 1.05) == true) continue;
      canvas.drawCircle(p, cell * .2, Paint()..color = GcColors.edge);
      canvas.drawCircle(p, cell * .15, Paint()..color = GcColors.pulse);
    }
  }

  /// Chó máy đang ở ngoài chuồng.
  void _dogs(Canvas canvas, double w, double h, double cell) {
    for (final d in game.dogs) {
      final p = _glide(
        d,
        Offset((d.x - .5) * w, d.y.clamp(.35, BoardPainter._reach + .6) * h),
        w,
        h,
      );
      final biting = d.state == DogState.bite;
      final color = GcColors.tower(TowerType.kennel);
      canvas.drawOval(
        Rect.fromCenter(
          center: p + Offset(cell * .05, cell * .24),
          width: cell * .85,
          height: cell * .36,
        ),
        Paint()..color = const Color(0x55080c14),
      );
      if (d.fierce) _glow(canvas, p, cell * .8, color, .8);
      final lunge = biting && !game.progress.reduced
          ? math.sin(_time * .8) * cell * .06
          : 0.0;
      final frame = biting ? 0 : _calm ~/ 2 % 6;
      final name = d.state == DogState.back ? 'dogb_$frame' : 'dog_$frame';
      if (_art?.draw(canvas, name, p - Offset(0, lunge), cell * 1.75) == true) {
        continue;
      }
      canvas.drawOval(
        Rect.fromCenter(center: p, width: cell * .5, height: cell * .7),
        Paint()..color = GcColors.edge,
      );
      canvas.drawOval(
        Rect.fromCenter(center: p, width: cell * .4, height: cell * .6),
        Paint()..color = color,
      );
    }
  }

  static const _sight = Color(0xffff5fb0);

  /// Vòng ngắm quanh con đang bị Tháp mắt thần soi.
  void _marked(Canvas canvas, Offset p, double radius, double alpha) {
    final turn = game.progress.reduced ? 0.0 : _calm * .04;
    for (final (width, color) in [(4.5, GcColors.edge), (2.2, _sight)]) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width
        ..color = color.withValues(alpha: alpha);
      final box = Rect.fromCircle(center: p, radius: radius);
      for (var i = 0; i < 4; i++) {
        final a = turn + i * math.pi / 2;
        canvas.drawArc(box, a + .3, .97, false, paint);
        final d = Offset.fromDirection(a);
        canvas.drawLine(p + d * radius * .82, p + d * radius * 1.16, paint);
      }
    }
  }

  void _clouds(Canvas canvas, double w, double h, double cell) {
    for (final c in game.clouds) {
      for (final dy in [-1.0, 0.0, 1.0]) {
        _toxic(canvas, Offset((c.column - .5) * w, (c.y + dy) * h), cell, .85);
      }
    }
  }

  /// Vá tường sáng dọc tường, Xung điện lan từ tường lên hết sàn.
  void _skill(Canvas canvas, Size size, double cell) {
    final f = fx;
    final age = f == null ? 99 : _time - f.skillAt;
    if (age < 0 || age > 20) return;
    final u = age / 20;
    final wall = size.height * 13 / wallRow;
    if (f!.skill == Skill.repair) {
      final color = GcColors.pulse;
      canvas.drawRect(
        Rect.fromLTRB(0, wall - cell * .3, size.width, size.height),
        Paint()..color = color.withValues(alpha: (1 - u) * .35),
      );
      for (var i = 0; i < columns; i++) {
        final c = Offset(
          (i + .5) * size.width / columns,
          wall + cell * (.4 - u * .9),
        );
        final arm = cell * .16;
        final paint = Paint()
          ..color = color.withValues(alpha: 1 - u)
          ..strokeWidth = cell * .1
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(c - Offset(arm, 0), c + Offset(arm, 0), paint);
        canvas.drawLine(c - Offset(0, arm), c + Offset(0, arm), paint);
      }
    } else if (f.skill == Skill.emp) {
      final y = wall * (1 - u);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (final (width, color, a) in [
        (cell * .5, GcColors.slow, .25),
        (cell * .12, Colors.white, .9),
      ]) {
        paint
          ..strokeWidth = width
          ..color = color.withValues(alpha: a * (1 - u * .6));
        final path = Path()..moveTo(0, y);
        for (var i = 1; i <= 14; i++) {
          path.lineTo(size.width * i / 14, y + (i.isOdd ? -1 : 1) * cell * .16);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  void _wrap(Canvas canvas, Offset p, double cell) {
    for (var i = -1; i <= 1; i++) {
      final rect = Rect.fromCenter(
        center: p + Offset(0, i * cell * .16),
        width: cell * .76,
        height: cell * .26,
      );
      for (final (width, color) in [
        (cell * .11, GcColors.edge),
        (cell * .065, const Color(0xffb9c5d1)),
      ]) {
        canvas.drawArc(
          rect,
          0,
          math.pi,
          false,
          Paint()
            ..color = color
            ..strokeWidth = width
            ..style = PaintingStyle.stroke,
        );
      }
    }
    canvas.drawCircle(
      p + Offset(0, cell * .14),
      cell * .09,
      Paint()..color = const Color(0xffffc21f),
    );
  }

  /// Thời tiết phủ trên trận. Mọi lớp đều nhạt để quái, đạn và số vẫn rõ.
  void _weather(Canvas canvas, Size size, double cell) {
    if (game.progress.reduced) return;
    final rect = Offset.zero & size;
    final time = _time;
    double at(int i, int step, double length) => (i * step) % length;
    switch (game.scenario.weather) {
      case Weather.clear:
        break;
      case Weather.fog:
        // Dải mờ ở xa cùng các đám sương trôi ngang chậm.
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x8ce6edf4), Color(0x00dce8ec)],
              stops: [0, .5],
            ).createShader(rect),
        );
        for (var i = 0; i < 9; i++) {
          final span = size.width + cell * 6;
          final x =
              (at(i, 149, span) + time * (.35 + .1 * (i % 3))) % span -
              cell * 3;
          _glow(
            canvas,
            Offset(x, size.height * (.04 + .055 * i)),
            cell * (1.7 + .3 * (i % 3)),
            const Color(0xffe9f0f6),
            .3 - .02 * i,
          );
        }
      case Weather.sun:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment.topRight,
              radius: 1.7,
              colors: [Color(0x59ffdb67), Color(0x0affed94)],
            ).createShader(rect),
        );
        // Bốn luồng nắng chéo, sáng tối nhẹ theo nhịp thở.
        for (var i = 0; i < 4; i++) {
          final x = size.width * (.35 + .24 * i);
          final wide = cell * (.5 + .25 * (i % 2));
          final beam = Path()
            ..moveTo(x, 0)
            ..lineTo(x + wide, 0)
            ..lineTo(x + wide * 2 - size.height * .42, size.height)
            ..lineTo(x - wide - size.height * .42, size.height)
            ..close();
          canvas.drawPath(
            beam,
            Paint()
              ..color = const Color(
                0xffffe9a3,
              ).withValues(alpha: .07 + .03 * math.sin(time * .03 + i * 1.7)),
          );
        }
      case Weather.rain:
        canvas.drawRect(rect, Paint()..color = const Color(0x24122c4a));
        final near = Paint()
          ..color = const Color(0xa6cdeeff)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.7;
        final far = Paint()
          ..color = const Color(0x5cbfe2f7)
          ..strokeWidth = 1.1;
        for (var i = 0; i < 64; i++) {
          final front = i.isEven;
          final p = Offset(
            (at(i, 71, size.width) - time * 2) % size.width,
            (at(i, 139, size.height) + time * (front ? 11 : 7)) % size.height,
          );
          canvas.drawLine(
            p,
            p + Offset(-.1, front ? .44 : .26) * cell,
            front ? near : far,
          );
        }
        // Giọt chạm sàn thành vòng nước loang.
        for (var i = 0; i < 16; i++) {
          final t = ((time + i * 7) % 24) / 24;
          final turn = (time + i * 7) ~/ 24;
          final c = Offset(
            at(i + turn * 5, 97, size.width),
            at(i + turn * 3, 173, size.height * .9),
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: c,
              width: cell * (.1 + .42 * t),
              height: cell * (.05 + .2 * t),
            ),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = const Color(0xffcdeeff).withValues(alpha: (1 - t) * .6),
          );
        }
      case Weather.wind:
        // Luồng gió uốn cong cuốn theo mảnh vụn.
        final path = Path();
        for (var i = 0; i < 11; i++) {
          final span = size.width + cell * 4;
          final x = (at(i, 137, span) + time * (5 + i % 3)) % span - cell * 2;
          final y = at(i, 79, size.height) + 10 * math.sin(time * .05 + i);
          final l = cell * (1.1 + .3 * (i % 4));
          path
            ..moveTo(x, y)
            ..quadraticBezierTo(x + l * .5, y - cell * .22, x + l, y);
          if (i % 3 == 0) {
            path.quadraticBezierTo(
              x + l + cell * .34,
              y + cell * .22,
              x + l + cell * .02,
              y + cell * .26,
            );
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.8
            ..color = const Color(0x7ae9f1f7),
        );
        for (var i = 0; i < 12; i++) {
          final x = (at(i, 101, size.width) + time * (6 + i % 4)) % size.width;
          final y =
              (at(i, 57, size.height) + 16 * math.sin(time * .08 + i * 2)) %
              size.height;
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(time * .15 + i);
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: cell * .13,
              height: cell * .06,
            ),
            Paint()..color = const Color(0xb3b7a98c),
          );
          canvas.restore();
        }
    }
  }

  /// Trụ hai bên mỗi cổng và thanh máu từng cổng trên mép tường thép.
  void _gates(Canvas canvas, Size size, double w, double h) {
    final gates = game.layout.gates;
    final walls = game.gateWalls, maxima = game.gateMaxWalls;
    final thick = 5 + (game.maxWall - wallHp) / 100;
    final top = 13 * h - thick / 2;
    for (final (i, g) in gates.indexed) {
      final left = (g.left - 1) * w, width = (g.right - g.left + 1) * w;
      final ratio = maxima[i] == 0 ? 0.0 : walls[i] / maxima[i];
      final track = Rect.fromLTWH(left + 3, top, width - 6, thick);
      canvas.drawRRect(
        RRect.fromRectAndRadius(track.inflate(1.5), const Radius.circular(5)),
        Paint()..color = GcColors.edge,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, top, track.width * ratio, thick),
          const Radius.circular(4),
        ),
        Paint()..color = ratio < .35 ? GcColors.enemy : GcColors.core,
      );
      if (gates.length == 1) continue;
      for (final x in [left + 2, left + width - 2]) {
        final post = Rect.fromCenter(
          center: Offset(x, 13 * h),
          width: w * .14,
          height: h * .5,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(post, const Radius.circular(3)),
          Paint()..color = GcColors.edge,
        );
        for (var k = 0; k < 3; k++) {
          canvas.drawRect(
            Rect.fromLTWH(
              post.left + 1.5,
              post.top + post.height * (k / 3) + 2,
              post.width - 3,
              post.height / 6,
            ),
            Paint()..color = const Color(0xffffc21f),
          );
        }
      }
    }
  }
}
