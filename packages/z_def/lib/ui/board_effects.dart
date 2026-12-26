part of 'board_painter.dart';

(LaneMap, double, double, Zone, bool, int)? _laneKey;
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

  void _puff(Canvas canvas, Offset c, double radius, Color color, double a) {
    canvas.drawCircle(c, radius, Paint()..color = color.withValues(alpha: a));
    canvas.drawCircle(
      c - Offset(radius * .2, radius * .25),
      radius * .5,
      Paint()..color = Colors.white.withValues(alpha: a * .3),
    );
  }

  void _flame(Canvas canvas, Offset base, double tall, [double alpha = 1]) {
    for (final (k, color) in const [
      (1.0, Color(0xffff6a1c)),
      (.6, Color(0xffffd24a)),
    ]) {
      final t = tall * k;
      canvas.drawPath(
        Path()
          ..moveTo(base.dx, base.dy - t)
          ..quadraticBezierTo(
            base.dx + t * .55,
            base.dy - t * .2,
            base.dx,
            base.dy + t * .12,
          )
          ..quadraticBezierTo(
            base.dx - t * .55,
            base.dy - t * .2,
            base.dx,
            base.dy - t,
          ),
        Paint()..color = color.withValues(alpha: .92 * alpha),
      );
    }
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
    final ready = _art?.picture('base') != null;
    final key = (map, w, h, zone, ready, game.positions.length);
    if (_laneKey != key) {
      final recorder = ui.PictureRecorder();
      _drawLanes(Canvas(recorder), map, w, h, cell);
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

  /// Bãi nhầy trên sàn của quái đã chết, mờ dần.
  void _splats(Canvas canvas, double w, double h, double cell) {
    for (final d in fx?.deaths ?? const <Death>[]) {
      final age = (_now - d.tick) / BoardFx.splatTicks;
      if (age < 0 || age > 1) continue;
      final c = _spot(d, w, h) + Offset(0, cell * .2);
      final spread = math.min(1.0, .5 + age * 4) * d.size * cell;
      final paint = Paint()
        ..color = const Color(0xff7fcf2e).withValues(alpha: (1 - age) * .6);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: spread * .8, height: spread * .42),
        paint,
      );
      for (var i = 0; i < 5; i++) {
        final a = d.id * 1.7 + i * 1.3;
        final p = c + Offset(math.cos(a) * .52, math.sin(a) * .28) * spread;
        canvas.drawOval(
          Rect.fromCenter(
            center: p,
            width: spread * (.12 + .05 * (i % 3)),
            height: spread * (.08 + .03 * (i % 3)),
          ),
          paint,
        );
      }
    }
  }

  static Offset _spot(Death d, double w, double h) =>
      Offset((d.column - .5) * w, d.y.clamp(.35, BoardPainter._reach) * h);

  /// Quái nổ thành khói nhầy, tia năng lượng bay về ô năng lượng phía trên.
  void _deaths(Canvas canvas, Size size, double w, double h, double cell) {
    if (game.progress.reduced) return;
    final all = fx?.deaths ?? const <Death>[];
    for (final (i, d) in all.indexed) {
      final age = _now - d.tick;
      final c = _spot(d, w, h);
      // Đông quá thì chỉ những vụ mới nhất có tia, để không giật.
      if (age < 11 && i >= all.length - 12) _shatter(canvas, c, d, age, cell);
      if (age < 14) {
        final u = age / 14, reach = cell * d.size * (.2 + u * .55);
        for (var i = 0; i < 7; i++) {
          final a = d.id + i * .9;
          _puff(
            canvas,
            c + Offset(math.cos(a), math.sin(a) * .8 - u * .4) * reach,
            cell * d.size * (.2 - .12 * u),
            i.isEven ? const Color(0xff8fe03a) : const Color(0xff9fb06a),
            (1 - u) * .85,
          );
        }
      }
      if (game is! AreaGame && age >= 4 && age < 24 && d.size > .5) {
        final u = (age - 4) / 20;
        final goal = Offset(size.width * .74, -h * .7);
        final p =
            Offset.lerp(c, goal, u * u)! -
            Offset(0, math.sin(u * math.pi) * cell * .8);
        _glow(canvas, p, cell * .34, GcColors.energy, .7 * (1 - u * .4));
        _bolt(canvas, p, cell * .24, 1 - u * .4);
      }
    }
  }

  /// Vụ nổ theo màu của tháp hạ quái: lóe, vòng loang và các tia bắn ra.
  void _shatter(Canvas canvas, Offset c, Death d, int age, double cell) {
    final u = age / 11, size = cell * d.size;
    final color = d.by == null ? GcColors.energy : GcColors.tower(d.by!);
    final light = Color.lerp(color, Colors.white, .55)!;
    _glow(canvas, c, size * (.7 + u * .5), color, 1 - u);
    canvas.drawCircle(
      c,
      size * (.25 + u * .65),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * .12 * (1 - u)
        ..color = light.withValues(alpha: 1 - u),
    );
    final ray = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size * .09 * (1 - u * .7);
    for (var i = 0; i < 9; i++) {
      final a = d.id * 1.3 + i * .698;
      final reach = size * (i.isEven ? .95 : .7) * math.sqrt(u);
      final dir = Offset.fromDirection(a);
      ray.color = (i.isEven ? light : color).withValues(alpha: 1 - u);
      canvas.drawLine(
        c + dir * (reach * .55),
        c + dir * (reach + size * .12),
        ray,
      );
    }
  }

  /// Chữ đếm số quái vừa hạ liền nhau.
  void _combo(Canvas canvas, Size size, double cell) {
    final f = fx;
    if (f == null || f.combo < BoardFx.comboFrom || game.progress.reduced) {
      return;
    }
    final age = _now - f.comboAt;
    if (age < 0 || age > BoardFx.comboGap) return;
    final pop = 1 + math.max(0.0, .25 - age * .06);
    final alpha = (2 - age * 2 / BoardFx.comboGap).clamp(0.0, 1.0);
    _text(
      canvas,
      'Hạ liền ${f.combo}!',
      Offset(size.width / 2, size.height * .15),
      cell * .52 * pop,
      GcColors.energy.withValues(alpha: alpha),
      bold: true,
      outline: true,
    );
  }

  /// Chiêu của ba trùm mới.
  void _bossMoves(Canvas canvas, double w, double h, double cell) {
    final m = game.mother;
    if (m == null || m.kind == BossKind.queen) return;
    final still = game.progress.reduced;
    Offset at(double column, double y) => Offset((column - .5) * w, y * h);
    final mouth = at(4, m.core.y + .6);
    final burst = game.tick - m.burstAt;
    if (burst >= 0 && burst < 16 && !still) {
      final u = burst / 16;
      final c = m.kind == BossKind.giant
          ? at(m.burstColumn.toDouble(), m.core.y - .4)
          : at(4, m.core.y);
      _glow(canvas, c, cell * (1.2 + u * 1.6), m.kind.color, 1 - u);
      canvas.drawCircle(
        c,
        cell * (.5 + u * 2.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * .2 * (1 - u)
          ..color = m.kind.color.withValues(alpha: 1 - u),
      );
    }
    final age = game.tick - m.castAt;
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
        _glow(canvas, p, cell * .7, m.kind.color, .9);
        canvas.drawCircle(p, cell * .24, Paint()..color = m.kind.color);
      } else {
        // Luồng lửa từ miệng xuống tường, loe dần.
        final x = target.toDouble(), top = m.core.y + .7, bottom = 13.0;
        final head = at(x, math.min(bottom, top + (bottom - top) * u * 2));
        final from = at(x, top);
        final fade = (2 - u * 2).clamp(0.0, 1.0);
        for (final (k, color) in const [
          (.5, Color(0x99ff5a1a)),
          (.3, Color(0xccffa030)),
          (.13, Color(0xfffff0b0)),
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(from.dx - cell * k * .4, from.dy)
              ..lineTo(head.dx - cell * k, head.dy)
              ..lineTo(head.dx + cell * k, head.dy)
              ..lineTo(from.dx + cell * k * .4, from.dy)
              ..close(),
            Paint()..color = color.withValues(alpha: color.a * fade),
          );
        }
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
          : ((game.tick - j.born) / Gadgets.fuse).clamp(0.0, 1.0);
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
      final p = Offset(
        (d.x - .5) * w,
        d.y.clamp(.35, BoardPainter._reach + .6) * h,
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
          ? math.sin(game.tick * .8) * cell * .06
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

  void _toxic(Canvas canvas, Offset p, double cell, double alpha) {
    for (var i = 0; i < 8; i++) {
      final a = i * 2.4 + _calm * .03;
      final d = cell * (.06 + .055 * i);
      _glow(
        canvas,
        p + Offset(math.cos(a) * d * 1.1, math.sin(a) * d * .7),
        cell * .36,
        i % 3 == 0 ? const Color(0xffd0f05a) : const Color(0xffb45cf0),
        alpha * .7,
      );
    }
  }

  /// Bom nổ lần lượt dọc hàng được gọi Không kích.
  void _strike(Canvas canvas, Size size, double w, double h, double cell) {
    final rows = [game.strikeRow, game.secondRow].nonNulls;
    for (final row in rows) {
      canvas.drawRect(
        Rect.fromLTWH(0, (row - 1) * h, size.width, h),
        Paint()..color = GcColors.enemyFast.withValues(alpha: .28),
      );
    }
    final f = fx;
    if (f == null) return;
    final age = game.tick - f.strikeAt;
    if (age < 0 || age > 24) return;
    for (final row in [f.strikeRow, f.strikeSecond].nonNulls) {
      for (var c = 1; c <= columns; c++) {
        final u = (age - (c - 1) * 1.3) / 15;
        if (u < 0 || u > 1) continue;
        _blast(
          canvas,
          Offset((c - .5) * w, (row - .5) * h),
          cell * .8,
          u,
          const Color(0xffffa030),
          particles: c.isOdd,
        );
      }
    }
  }

  /// Cầu lửa của thẻ Mưa sao băng: vệt rơi chéo rồi nổ tại chỗ.
  void _meteors(Canvas canvas, double w, double h, double cell) {
    final battle = game;
    if (battle is! SiegeGame) return;
    _sky(canvas, battle, w, h, cell);
    for (final m in battle.meteors) {
      final age = game.tick - m.tick;
      if (age < 0 || age > 18) continue;
      final u = age / 18, c = Offset((m.column - .5) * w, (m.row - .5) * h);
      canvas.drawCircle(
        c,
        cell * (.35 + u * .65),
        Paint()
          ..color = const Color(0xffff8a2a).withValues(alpha: (1 - u) * .5),
      );
      _flame(canvas, c, cell * (.9 - u * .4), 1 - u);
      if (age > 6 || game.progress.reduced) continue;
      canvas.drawLine(
        c + Offset(cell * 1.4, -cell * 3.2) * (1 - age / 6),
        c,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = cell * .22
          ..color = const Color(0xffffd24a).withValues(alpha: .8 - age / 9),
      );
    }
  }

  /// Sấm rền, Bão tuyết và sóng đẩy lùi của bộ Thành trì.
  void _sky(Canvas canvas, SiegeGame g, double w, double h, double cell) {
    final still = game.progress.reduced;
    final frost = (game.tick - g.frostAt) / 24;
    if (frost >= 0 && frost < 1) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w * columns, h * 13),
        Paint()
          ..color = const Color(0xff9fe4ff).withValues(alpha: (1 - frost) * .3),
      );
      if (!still) {
        for (var i = 0; i < 26; i++) {
          final x = (i * .618 % 1) * w * columns;
          final y = ((i * .381 + frost * .7) % 1) * h * 13;
          canvas.drawCircle(
            Offset(x, y),
            cell * (.05 + .03 * (i % 3)),
            Paint()..color = Colors.white.withValues(alpha: 1 - frost),
          );
        }
      }
    }
    final wave = (game.tick - g.waveAt) / 16;
    if (wave >= 0 && wave < 1) {
      final y = h * (13 - wave * 6);
      for (final (k, a) in const [(1.0, .25), (.3, .8)]) {
        canvas.drawRect(
          Rect.fromLTWH(0, y - cell * k * .5, w * columns, cell * k),
          Paint()
            ..color = const Color(0xff50dcb4).withValues(alpha: a * (1 - wave)),
        );
      }
    }
    for (final (i, b) in g.bolts.indexed) {
      final age = (game.tick - b.tick) / 9;
      if (age < 0 || age >= 1) continue;
      final end = Offset((b.column - .5) * w, (b.row - .5) * h);
      final rng = math.Random(b.column * 31 + i + (still ? 0 : game.tick));
      final path = Path()..moveTo(end.dx + cell * .6, -cell);
      for (var k = 1; k < 8; k++) {
        final p = Offset.lerp(Offset(end.dx + cell * .6, -cell), end, k / 8)!;
        path.lineTo(p.dx + (rng.nextDouble() - .5) * cell * .5, p.dy);
      }
      path.lineTo(end.dx, end.dy);
      for (final (width, color, a) in const [
        (.22, Color(0xff78beff), .45),
        (.07, Colors.white, 1.0),
      ]) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * width
            ..strokeJoin = StrokeJoin.round
            ..color = color.withValues(alpha: a * (1 - age)),
        );
      }
      _glow(canvas, end, cell * .9, const Color(0xff9fd4ff), 1 - age);
    }
  }

  /// Vá tường sáng dọc tường, Xung điện lan từ tường lên hết sàn.
  void _skill(Canvas canvas, Size size, double cell) {
    final f = fx;
    final age = f == null ? 99 : game.tick - f.skillAt;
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

  void _blast(
    Canvas canvas,
    Offset c,
    double radius,
    double u,
    Color color, {
    bool particles = true,
  }) {
    final ease = 1 - math.pow(1 - u, 3).toDouble();
    _glow(canvas, c, radius * (.5 + ease * .7), color, 1 - u);
    _glow(canvas, c, radius * (.3 + ease * .3), const Color(0xfffff6c8), 1 - u);
    canvas.drawOval(
      Rect.fromCenter(
        center: c,
        width: radius * 2 * (.3 + ease * .7),
        height: radius * 1.5 * (.3 + ease * .7),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 + radius * .1 * (1 - u)
        ..color = const Color(0xfffff0b8).withValues(alpha: 1 - u),
    );
    if (!particles || game.progress.reduced) return;
    for (var i = 0; i < 6; i++) {
      final d = Offset.fromDirection(i * math.pi / 3 + .4, radius * ease);
      final p = c + Offset(d.dx, d.dy * .75 - radius * .2 * ease);
      _puff(
        canvas,
        p,
        radius * .16 * (1.2 - u),
        const Color(0xff8a939c),
        (1 - u) * .7,
      );
      canvas.drawCircle(
        c + d * .7,
        radius * .06 * (1 - u) + 1,
        Paint()..color = color.withValues(alpha: 1 - u),
      );
    }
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
    final after = ((age - .625) / .375).clamp(0.0, 1.0);
    final landed = progress == 1;
    final shell = e.type == TowerType.cannon || e.type == TowerType.mortar;
    Offset at(double u) =>
        Offset.lerp(start, end, u)! -
        Offset(0, shell ? cell * 6 * u * (1 - u) : 0);
    final head = at(progress);
    final angle = progress < .04
        ? (end - start).direction
        : (head - at(progress - .04)).direction;

    void line(List<Offset> points, double width, Color tint, double alpha) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = cell * width
          ..color = tint.withValues(alpha: (alpha * opacity).clamp(0, 1)),
      );
    }

    void star(double size) => canvas.drawPath(
      _burst(end, cell * size * (.5 + after), 6, e.tick * 1.0),
      Paint()..color = const Color(0xfffffbd0).withValues(alpha: 1 - after),
    );

    switch (e.type) {
      case TowerType.gun:
        if (landed) {
          star(.34);
          break;
        }
        for (final back in [0.0, .16]) {
          final u = progress - back;
          if (u < 0) continue;
          final p = at(u);
          final tail = Offset.fromDirection(angle, cell * .75);
          final side = Offset.fromDirection(angle + math.pi / 2, cell * .07);
          canvas.drawPath(
            Path()
              ..moveTo(p.dx - tail.dx, p.dy - tail.dy)
              ..lineTo(p.dx + side.dx, p.dy + side.dy)
              ..lineTo(p.dx - side.dx, p.dy - side.dy)
              ..close(),
            Paint()..color = const Color(0xb3ffe98a),
          );
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(angle);
          canvas.scale(cell / 52);
          final slug = Path()
            ..moveTo(14, 0)
            ..lineTo(3, -5)
            ..lineTo(-8, -5)
            ..lineTo(-8, 5)
            ..lineTo(3, 5)
            ..close();
          canvas.drawPath(slug, Paint()..color = const Color(0xfffff0a0));
          canvas.drawPath(
            slug,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = const Color(0xffb8780a),
          );
          canvas.restore();
        }
      case TowerType.cannon || TowerType.mortar:
        final fire = e.type == TowerType.mortar;
        if (landed) {
          _blast(
            canvas,
            end,
            cell * math.max(.8, e.radius),
            after,
            fire ? const Color(0xffff7a1c) : const Color(0xffffb13a),
            particles: particles,
          );
          break;
        }
        for (var i = 1; i <= 4; i++) {
          final u = progress - i * .06;
          if (u < 0) break;
          if (fire) {
            _glow(
              canvas,
              at(u),
              cell * (.34 - i * .05),
              const Color(0xffff8a2a),
              .8 - i * .15,
            );
          } else {
            _puff(
              canvas,
              at(u),
              cell * (.1 + .03 * i),
              const Color(0xffa3adb7),
              .5 - i * .1,
            );
          }
        }
        if (fire) _glow(canvas, head, cell * .5, const Color(0xffffab3a));
        canvas.drawCircle(
          head,
          cell * (fire ? .19 : .2),
          Paint()
            ..color = fire ? const Color(0xff7a2f1a) : const Color(0xff2a313b),
        );
        canvas.drawCircle(
          head - Offset(cell * .05, cell * .06),
          cell * (fire ? .11 : .07),
          Paint()
            ..color = fire ? const Color(0xffffcf4a) : const Color(0xffaebac6),
        );
      case TowerType.ice:
        final dir = Offset.fromDirection((end - start).direction + math.pi / 2);
        canvas.drawPath(
          Path()
            ..moveTo(start.dx, start.dy)
            ..lineTo((end + dir * cell * .34).dx, (end + dir * cell * .34).dy)
            ..lineTo((end - dir * cell * .34).dx, (end - dir * cell * .34).dy)
            ..close(),
          Paint()
            ..color = const Color(0xffbdf3ff).withValues(alpha: .3 * opacity),
        );
        line([start, end], .06, const Color(0xffeafcff), .7);
        for (var i = 0; i < 6; i++) {
          final u = (i / 6 + _calm * .035) % 1;
          final p =
              Offset.lerp(start, end, u)! +
              dir * cell * .3 * u * math.sin(i * 2.3);
          _flake(canvas, p, cell * (.06 + .07 * u), opacity);
        }
        _glow(canvas, end, cell * .5, const Color(0xffa8ecff), .8 * opacity);
      case TowerType.antiAir:
        for (var i = 0; i < 3; i++) {
          final u = progress - i * .1;
          if (u < 0) break;
          final p = at(u);
          final r = cell * (.42 - i * .09) * (landed ? 1 + after : 1);
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(game.tick * .9 + i);
          final paint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = cell * (.09 - i * .02)
            ..color = (i == 0 ? Colors.white : color).withValues(
              alpha: opacity * (1 - i * .25),
            );
          for (var arm = 0; arm < 3; arm++) {
            canvas.rotate(math.pi * 2 / 3);
            canvas.drawArc(
              Rect.fromCircle(center: Offset.zero, radius: r),
              0,
              1.3,
              false,
              paint,
            );
          }
          canvas.restore();
        }
      case TowerType.beam:
        final k = .08 + .1 * e.intensity;
        line([start, end], k * 2.6, color, .35);
        line([start, end], k, color, 1);
        line([start, end], k * .4, Colors.white, .95);
        _glow(canvas, start, cell * .34, color, opacity);
        _glow(canvas, end, cell * (.45 + .3 * e.intensity), color, opacity);
        _glow(canvas, end, cell * .24, Colors.white, opacity);
      case TowerType.coil:
        final cross = Offset.fromDirection(
          (end - start).direction + math.pi / 2,
          cell,
        );
        for (final strand in [0, 1]) {
          final points = [
            start,
            for (var i = 1; i < 9; i++)
              Offset.lerp(start, end, i / 9)! +
                  cross *
                      (.24 *
                          math.sin(
                            i * 12.9 +
                                strand * 5 +
                                (game.progress.reduced ? 0 : game.tick ~/ 2) *
                                    4.1 +
                                e.tick,
                          )),
            end,
          ];
          if (strand == 0) line(points, .2, color, .35);
          line(points, strand == 0 ? .075 : .035, color, .95);
          if (strand == 0) line(points, .03, Colors.white, 1);
        }
        _glow(canvas, end, cell * .7, color, opacity * .9);
        if (!game.progress.reduced) {
          _glow(canvas, end, cell * .34, Colors.white, opacity);
        }
      case TowerType.spore:
        _toxic(canvas, head, cell * (landed ? 1 + after * .5 : .7), opacity);
        if (!landed) {
          canvas.drawCircle(
            head,
            cell * .13,
            Paint()..color = const Color(0xff8a35c9),
          );
          canvas.drawCircle(
            head - Offset(cell * .04, cell * .04),
            cell * .05,
            Paint()..color = const Color(0xffeaff9a),
          );
        }
      case TowerType.vine:
        // Móc bay tới rồi giữ dây căng cho tới khi mờ hẳn.
        line([start, head], .1, GcColors.edge, 1);
        line([start, head], .055, const Color(0xffb9c5d1), 1);
        canvas.save();
        canvas.translate(head.dx, head.dy);
        canvas.rotate(angle);
        canvas.scale(cell / 52);
        final hook = Path()
          ..moveTo(-6, 0)
          ..lineTo(6, 0)
          ..moveTo(12, -9)
          ..quadraticBezierTo(16, 0, 4, 0)
          ..moveTo(12, 9)
          ..quadraticBezierTo(16, 0, 4, 0);
        for (final (width, tint) in const [
          (7.0, GcColors.edge),
          (4.0, Color(0xffffc21f)),
        ]) {
          canvas.drawPath(
            hook,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = width
              ..color = tint.withValues(alpha: opacity),
          );
        }
        canvas.restore();
      case TowerType.seer:
        line([start, end], .16, _sight, .3);
        line([start, end], .05, const Color(0xffffc4e2), .9);
        _glow(canvas, start, cell * .4, _sight, opacity);
        _glow(canvas, end, cell * .5, _sight, opacity * .9);
      case TowerType.jar:
        _blast(
          canvas,
          end,
          cell * e.radius,
          age.clamp(0, 1),
          const Color(0xff9be23a),
          particles: particles,
        );
        _toxic(canvas, end, cell * e.radius * (.7 + age * .4), opacity * .8);
      case TowerType.kennel:
        // Hai hàm răng khép lại ở chỗ cắn.
        final shut = (1 - (age * 4).clamp(0.0, 1.0)) * cell * .3;
        for (final side in const [-1.0, 1.0]) {
          final jaw = Path();
          for (var i = 0; i < 4; i++) {
            final x = end.dx + (i - 1.5) * cell * .17;
            final y = end.dy + side * (shut + cell * .1);
            jaw
              ..moveTo(x - cell * .08, y + side * cell * .1)
              ..lineTo(x, y - side * cell * .1)
              ..lineTo(x + cell * .08, y + side * cell * .1)
              ..close();
          }
          canvas.drawPath(
            jaw,
            Paint()..color = Colors.white.withValues(alpha: opacity),
          );
          canvas.drawPath(
            jaw,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = color.withValues(alpha: opacity),
          );
        }
        _glow(canvas, end, cell * .5, color, opacity * .7);
      case TowerType.swamp:
        canvas.drawOval(
          Rect.fromCenter(
            center: end + Offset(0, cell * .2),
            width: cell * (.4 + age),
            height: cell * (.2 + age * .5),
          ),
          Paint()
            ..color = const Color(0xffe4f46a).withValues(alpha: opacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        for (var i = 0; i < 4; i++) {
          final x = (i - 1.5) * cell * .22;
          canvas.drawCircle(
            end + Offset(x, cell * (.2 - math.sin(age * math.pi) * .4)),
            cell * .06,
            Paint()..color = const Color(0xffd2f03a).withValues(alpha: opacity),
          );
        }
    }
    if (e.fusion case final f?) {
      _fused(canvas, cell, f, start, head, end, opacity, line);
    }
  }

  /// Dấu của hệ thứ hai thêm vào đạn tháp ghép.
  void _fused(
    Canvas canvas,
    double cell,
    Fusion f,
    Offset start,
    Offset head,
    Offset end,
    double opacity,
    void Function(List<Offset>, double, Color, double) line,
  ) {
    final second = GcColors.tower(f.other);
    switch (f) {
      case Fusion.toxicSwamp || Fusion.toxicCloud || Fusion.thornPoison:
        _toxic(canvas, head, cell * .6, opacity);
      case Fusion.rain:
        for (var i = -1; i <= 1; i++) {
          final p = end + Offset(i * cell * .28, 0);
          line([p, p + Offset(-.08 * cell, .42 * cell)], .06, second, 1);
        }
      case Fusion.light:
        for (final sign in [-1, 1]) {
          final d = Offset(sign * cell * .14, 0);
          line([start + d, end + d], .045, second, .9);
        }
      case Fusion.twister:
        for (var i = 0; i < 4; i++) {
          _flame(
            canvas,
            head + Offset.fromDirection(game.tick * .5 + i * 1.57, cell * .3),
            cell * .3,
            opacity,
          );
        }
      case Fusion.snow:
        for (var i = 0; i < 6; i++) {
          _flake(
            canvas,
            head + Offset.fromDirection(i * math.pi / 3, cell * .42),
            cell * .11,
            opacity,
          );
        }
      case Fusion.grove:
        for (var i = -1; i <= 1; i++) {
          canvas.drawPath(
            _polygon(
              head + Offset(i * cell * .24, 0),
              cell * .15,
              3,
              -math.pi / 2,
            ),
            Paint()..color = const Color(0xffd5dee7).withValues(alpha: opacity),
          );
        }
      case Fusion.stormEye:
        // Tia sét gấp khúc, đứng yên một hình khi bật Giảm rung.
        final rng = math.Random(
          end.dx.round() + (game.progress.reduced ? 0 : game.tick ~/ 3),
        );
        final bolt = [
          start,
          for (var i = 1; i < 8; i++)
            Offset.lerp(start, end, i / 8)! +
                Offset(rng.nextDouble() - .5, rng.nextDouble() - .5) *
                    cell *
                    .45,
          end,
        ];
        line(bolt, .07, second, .9);
        line(bolt, .03, Colors.white, .9);
        _glow(canvas, end, cell * .7, second, opacity);
      case Fusion.venomPack:
        _toxic(canvas, end, cell * .5, opacity);
      case Fusion.fireMine || Fusion.lava:
        _flame(canvas, head + Offset(0, cell * .2), cell * .55, opacity);
        _glow(canvas, head, cell * .6, second, opacity * .7);
    }
  }

  static Path _burst(Offset c, double r, int points, double turn) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final p =
          c +
          Offset.fromDirection(
            turn + i * math.pi / points,
            i.isOdd ? r * .38 : r,
          );
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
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
    final time = game.tick;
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
