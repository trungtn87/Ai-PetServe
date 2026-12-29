part of 'board_painter.dart';

/// Đòn đánh, vụ nổ và quái chết. Hình dán từ [FxKit], không vẽ nét.
extension _Shots on BoardPainter {
  bool get _still => game.progress.reduced;

  void _flame(Canvas canvas, Offset base, double tall, [double alpha = 1]) =>
      _kit.flame(
        canvas,
        base,
        tall * 1.25,
        _calm ~/ 3 + (base.dx / _width).round() * 2,
        alpha,
      );

  void _toxic(Canvas canvas, Offset p, double cell, double alpha) {
    for (var i = 0; i < 5; i++) {
      final a = i * 2.4 + _calm * .03;
      final d = cell * (.08 + .08 * i);
      _glow(
        canvas,
        p + Offset(math.cos(a) * d * 1.1, math.sin(a) * d * .7),
        cell * .42,
        i % 3 == 0 ? const Color(0xffd0f05a) : const Color(0xffb45cf0),
        alpha * .75,
      );
    }
  }

  /// Đòn vừa trúng hắt sáng xuống sàn, vẽ trước quái nên quái vẫn rõ.
  void _lamps(Canvas canvas, double w, double h, double cell) {
    if (_still || FrameMeter.lite) return;
    final shots = game.shots;
    for (final e in shots.skip(math.max(0, shots.length - 12))) {
      final age = (_time - e.tick) / 15;
      if (age < 0 || age > 1) continue;
      final heavy =
          e.type == TowerType.cannon ||
          e.type == TowerType.mortar ||
          e.type == TowerType.jar;
      if (heavy && age < _landing) continue;
      _glow(
        canvas,
        Offset((e.x - .5) * w, e.y.clamp(.35, BoardPainter._reach) * h),
        cell * (heavy ? 1.6 * math.max(1.0, e.radius) : 1.2),
        heavy || e.type == TowerType.gun
            ? const Color(0xffff9a3a)
            : GcColors.tower(e.type),
        (1 - age) *
            (heavy
                ? .7
                : e.type == TowerType.gun
                ? .25
                : .4),
      );
    }
  }

  // Đạn bay hết hai phần năm thời gian rồi chạm.
  static const _landing = 1 / 2.4;

  void _attack(Canvas canvas, double cell, Shot e, Offset start, Offset end) {
    final fx = _kit, time = _time;
    final age = ((time - e.tick) / 15).clamp(0.0, 1.0);
    final go = math.min(1.0, age / _landing);
    final after = ((age - _landing) / (1 - _landing)).clamp(0.0, .999);
    final landed = go == 1;
    final dim = fx.dim(end);
    final fade = ((1 - age) * 1.8).clamp(0.0, 1.0);
    final color = GcColors.tower(e.type);
    final way = end - start, direction = way.direction;
    final shell = e.type == TowerType.cannon || e.type == TowerType.mortar;
    Offset at(double u) =>
        Offset.lerp(start, end, u)! -
        Offset(0, shell ? cell * 5 * u * (1 - u) : 0);
    final head = at(go);
    final turn = go < .04 ? direction : (head - at(go - .04)).direction;

    void flash(double size) {
      if (_still || age > .22) return;
      fx.muzzle(
        canvas,
        start,
        shell ? (at(.06) - start).direction : direction,
        cell * size,
        e.tick,
        1 - age * 2,
      );
    }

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
          ..color = tint.withValues(alpha: (alpha * fade).clamp(0, 1)),
      );
    }

    switch (e.type) {
      case TowerType.gun:
        flash(.95);
        if (!landed) {
          final side = Offset.fromDirection(direction + math.pi / 2, cell);
          for (final (off, back) in const [(-.09, 0.0), (.09, .24)]) {
            final u = go - back;
            if (u <= 0) continue;
            final tip = at(u) + side * off;
            fx.tracer(
              canvas,
              tip -
                  Offset.fromDirection(
                    direction,
                    math.min(cell * 1.5, way.distance * u),
                  ),
              tip,
              cell * .38,
              const Color(0xffffc85a),
            );
          }
          break;
        }
        fx.put(
          canvas,
          'spark',
          _still ? .4 : after,
          end,
          cell * 1.25,
          turn: e.tick * 1.7,
          plus: true,
          alpha: (_still ? 1 - after : 1) * math.max(.45, dim),
        );
        _glow(
          canvas,
          end,
          cell * .45,
          const Color(0xffffd27a),
          (1 - after) * dim * .8,
        );
      case TowerType.cannon || TowerType.mortar:
        flash(1.4);
        if (landed) {
          fx.boom(
            canvas,
            end,
            cell *
                math.max(.9, e.radius) *
                (e.type == TowerType.cannon ? 1.2 : 1.35),
            after,
            e.tick + e.from,
            dim: dim,
            still: _still,
          );
          break;
        }
        for (var i = 1; i < (FrameMeter.lite ? 2 : 5); i++) {
          final u = go - i * .07;
          if (u <= 0) break;
          fx.put(
            canvas,
            'smoke',
            .4,
            at(u),
            cell * (.42 + .09 * i),
            turn: i * 1.1,
            alpha: .9 - i * .17,
          );
        }
        _glow(canvas, head, cell * .55, const Color(0xffff9a3a), .9);
        canvas.drawCircle(
          head,
          cell * .15,
          Paint()..color = const Color(0xff1d2128),
        );
        canvas.drawCircle(
          head - Offset(cell * .04, cell * .05),
          cell * .06,
          Paint()..color = const Color(0xffffe2a0),
        );
      case TowerType.ice:
        final side = Offset.fromDirection(direction + math.pi / 2, cell);
        for (final off in const [-.17, 0.0, .17]) {
          fx.art?.strip(
            canvas,
            'fx_beam',
            start,
            end + side * off,
            cell * (off == 0 ? .55 : .36),
            const Color(0xff4fb8f0),
            alpha: fade * .5,
          );
        }
        if (fx.art == null) line([start, end], .08, const Color(0xffbdf3ff), 1);
        fx.put(
          canvas,
          'ice',
          _still ? .45 : age,
          end,
          cell * 1.75,
          turn: e.tick * 1.3,
          alpha: fade * math.max(.5, dim),
        );
        _glow(canvas, end, cell * .7, const Color(0xff8fe4ff), .7 * fade * dim);
        _glow(canvas, start, cell * .36, const Color(0xffbff2ff), fade);
      case TowerType.antiAir:
        for (var i = 0; i < 3; i++) {
          final u = go - i * .12;
          if (u < 0) break;
          final p = at(u);
          final r = cell * (.44 - i * .09) * (landed ? 1 + after : 1);
          fx.put(
            canvas,
            'smoke',
            .45,
            p,
            r * 3.4,
            turn: (_still ? 0 : time * .5) + i * 2,
            alpha: fade * (.8 - i * .2),
            tint: Color.lerp(color, Colors.white, .4),
            plus: true,
          );
          if (i > 1) continue;
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate((_still ? 0.0 : time * .9) + i);
          final paint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = cell * (.08 - i * .02)
            ..color = (i == 0 ? Colors.white : color).withValues(
              alpha: fade * (1 - i * .3),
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
        const gold = Color(0xffffb020);
        final wide = cell * (.42 + .5 * e.intensity);
        fx.beam(canvas, start, end, wide, gold, fade);
        _glow(canvas, start, cell * .4, gold, fade);
        _glow(canvas, end, cell * (.5 + .3 * e.intensity), gold, fade * .8);
        _glow(canvas, end, cell * .24, Colors.white, fade);
        if (!_still) {
          fx.put(
            canvas,
            'spark',
            .3 + (time / 7) % 1 * .5,
            end,
            cell * 1.4,
            turn: game.tick * 1.3,
            plus: true,
            alpha: fade * dim,
          );
        }
      case TowerType.seer:
        fx.beam(canvas, start, end, cell * .4, _Effects._sight, fade);
        _glow(canvas, start, cell * .4, _Effects._sight, fade);
        _glow(canvas, end, cell * .5, _Effects._sight, fade * .9);
      case TowerType.coil:
        const violet = Color(0xff8a6cff);
        final jump = _still ? e.tick : game.tick ~/ 2 + e.tick;
        fx.arc(canvas, start, end, cell * 1.15, jump, violet, fade * dim);
        if (dim > .5 && !FrameMeter.lite) {
          fx.arc(canvas, start, end, cell * .8, jump + 3, violet, fade * .7);
        }
        fx.put(
          canvas,
          'zap',
          _still ? .3 : age,
          end,
          cell * 1.5,
          turn: e.tick * 1.1,
          plus: true,
          alpha: fade * dim * .9,
        );
        _glow(canvas, end, cell * .6, violet, fade * .6 * dim);
      case TowerType.spore:
        if (landed) {
          fx.put(
            canvas,
            'acid',
            _still ? .4 : after,
            end,
            cell * 1.7,
            turn: e.tick * 1.0,
            alpha: _still ? fade : 1,
          );
          _toxic(canvas, end, cell * (1 + after * .5), fade);
          break;
        }
        _toxic(canvas, head, cell * .7, fade);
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
      case TowerType.vine:
        // Móc bay tới rồi giữ dây căng cho tới khi mờ hẳn.
        line([start, head], .1, GcColors.edge, 1);
        line([start, head], .055, const Color(0xffb9c5d1), 1);
        canvas.save();
        canvas.translate(head.dx, head.dy);
        canvas.rotate(turn);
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
              ..color = tint.withValues(alpha: fade),
          );
        }
        canvas.restore();
        if (landed && !_still) {
          fx.put(canvas, 'spark', after, end, cell, plus: true, alpha: dim);
        }
      case TowerType.jar:
        fx.boom(
          canvas,
          end,
          cell * e.radius * 1.1,
          age.clamp(0, .999),
          e.tick + e.from,
          dim: dim,
          still: _still,
        );
        _toxic(canvas, end, cell * e.radius * (.7 + age * .4), fade * .8);
        fx.put(
          canvas,
          'acid',
          _still ? .4 : age,
          end,
          cell * e.radius * 2.2,
          turn: e.tick * 1.0,
          alpha: _still ? fade : 1,
        );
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
            Paint()..color = Colors.white.withValues(alpha: fade),
          );
          canvas.drawPath(
            jaw,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = color.withValues(alpha: fade),
          );
        }
        if (!_still) {
          fx.put(canvas, 'spark', age, end, cell, plus: true, alpha: dim);
        }
        _glow(canvas, end, cell * .5, color, fade * .6);
      case TowerType.swamp:
        fx.put(
          canvas,
          'acid',
          _still ? .4 : age,
          end + Offset(0, cell * .1),
          cell * 1.2,
          turn: e.tick * 1.3,
          alpha: _still ? fade : math.max(.5, dim),
        );
    }
    if (e.fusion case final f?) _fused(canvas, cell, f, start, head, end, fade);
  }

  /// Dấu của hệ thứ hai thêm vào đạn tháp ghép.
  void _fused(
    Canvas canvas,
    double cell,
    Fusion f,
    Offset start,
    Offset head,
    Offset end,
    double fade,
  ) {
    final second = GcColors.tower(f.other);
    switch (f) {
      case Fusion.toxicSwamp || Fusion.toxicCloud || Fusion.thornPoison:
        _toxic(canvas, head, cell * .6, fade);
      case Fusion.rain:
        for (var i = -1; i <= 1; i++) {
          final p = end + Offset(i * cell * .28, 0);
          _kit.tracer(
            canvas,
            p + Offset(.1 * cell, -.5 * cell),
            p,
            cell * .3,
            second,
            fade,
          );
        }
      case Fusion.light:
        for (final sign in [-1, 1]) {
          final d = Offset(sign * cell * .16, 0);
          _kit.beam(canvas, start + d, end + d, cell * .2, second, fade);
        }
      case Fusion.twister:
        for (var i = 0; i < 4; i++) {
          _flame(
            canvas,
            head +
                Offset.fromDirection(
                  (_still ? 0 : _time * .5) + i * 1.57,
                  cell * .32,
                ),
            cell * .4,
            fade,
          );
        }
      case Fusion.snow:
        for (var i = 0; i < 6; i++) {
          _flake(
            canvas,
            head + Offset.fromDirection(i * math.pi / 3, cell * .42),
            cell * .11,
            fade,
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
            Paint()..color = const Color(0xffd5dee7).withValues(alpha: fade),
          );
        }
      case Fusion.stormEye:
        // Tia sét giật hình, đứng yên một hình khi bật Giảm rung.
        final frame = end.dx.round() + (_still ? 0 : game.tick ~/ 3);
        _kit.arc(canvas, start, end, cell * .8, frame, second, fade * .8);
        _glow(canvas, end, cell * .7, second, fade);
      case Fusion.venomPack:
        _toxic(canvas, end, cell * .5, fade);
      case Fusion.fireMine || Fusion.lava:
        _flame(canvas, head + Offset(0, cell * .2), cell * .7, fade);
        _glow(canvas, head, cell * .6, second, fade * .7);
    }
  }

  static Offset _spot(Death d, double w, double h) =>
      Offset((d.column - .5) * w, d.y.clamp(.35, BoardPainter._reach) * h);

  static bool _scorched(TowerType? by) =>
      by == TowerType.cannon || by == TowerType.mortar || by == TowerType.jar;

  /// Bãi nhầy và vết cháy trên sàn của quái đã chết, mờ dần.
  void _splats(Canvas canvas, double w, double h, double cell) {
    for (final d in fx?.deaths ?? const <Death>[]) {
      final age = (_now - d.tick) / BoardFx.splatTicks;
      if (age < 0 || age > 1) continue;
      final c = _spot(d, w, h) + Offset(0, cell * .2);
      final size = math.min(1.0, .45 + age * 5) * d.size * cell * 1.15;
      if (_scorched(d.by)) {
        _art?.sprite(
          canvas,
          'fx_scorch',
          c,
          d.size * cell * 2,
          turn: d.id * .7,
          flat: .75,
          alpha: 1 - age,
        );
      }
      final alpha = (1 - age) * .9;
      if (_art?.sprite(
            canvas,
            'fx_goo',
            c,
            size,
            turn: d.id * 1.1,
            flat: .7,
            tint: const Color(0xff84c92a),
            alpha: alpha,
          ) !=
          true) {
        canvas.drawOval(
          Rect.fromCenter(center: c, width: size * .8, height: size * .42),
          Paint()..color = const Color(0xff7fcf2e).withValues(alpha: alpha),
        );
      }
    }
  }

  /// Quái nổ tung thành nhầy theo màu tháp hạ nó, tia năng lượng bay về ô năng
  /// lượng phía trên.
  void _deaths(Canvas canvas, Size size, double w, double h, double cell) {
    if (_still) return;
    final all = fx?.deaths ?? const <Death>[];
    for (final (i, d) in all.indexed) {
      final age = _now - d.tick;
      if (age < 0) continue;
      final c = _spot(d, w, h), big = d.size * cell, t = age / 16;
      if (t < 1) {
        final tint = d.by == null ? GcColors.energy : GcColors.tower(d.by!);
        _kit.put(canvas, 'acid', t, c, big * 2.1, turn: d.id * 1.3);
        // Đông quá thì chỉ những vụ mới nhất có vòng sáng, để không giật.
        if (i >= all.length - 12) {
          _kit.ring(
            canvas,
            c,
            big * (.4 + 1.5 * math.sqrt(t)),
            tint,
            (.8 - t * 1.6).clamp(0, 1),
          );
          _glow(canvas, c, big * .85, tint, (1 - t * 2).clamp(0, 1));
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
    final age = _time - f.strikeAt;
    if (age < 0 || age > 26) return;
    for (final row in [f.strikeRow, f.strikeSecond].nonNulls) {
      for (var c = 1; c <= columns; c++) {
        final u = (age - (c - 1) * 1.3) / 17;
        if (u < 0 || u >= 1) continue;
        _kit.boom(
          canvas,
          Offset((c - .5) * w, (row - .5) * h),
          cell * 1.05,
          u,
          c * 7 + f.strikeAt,
          still: _still,
        );
      }
    }
  }

  // Quái to và lì mới cần luôn thấy máu. Trận vắng thì con nào cũng hiện.
  static const _thin = 14;
  bool _showsHealth(Robot r) =>
      game.robots.length < _thin ||
      r.leader ||
      r is BossPart ||
      r.role != null ||
      switch (r.type) {
        RobotType.heavy ||
        RobotType.breaker ||
        RobotType.worm ||
        RobotType.nest => true,
        _ => switch (r.herd) {
          Herd.eater || Herd.crab || Herd.lava => true,
          _ => false,
        },
      } ||
      (selected != null && game.at(selected!)?.focus == r.id);

  /// Mỗi con một số gộp, nhiều nhất năm số lớn nhất, không số nào đè số nào.
  void _numbers(Canvas canvas, Size size, double cell) {
    final sums = <Robot, (int, int, int)>{};
    for (final n in game.numbers) {
      final old = sums[n.target];
      sums[n.target] = (
        n.amount + (old?.$1 ?? 0),
        math.max(n.tick, old?.$2 ?? 0),
        n.modifier != 0 ? n.modifier : old?.$3 ?? 0,
      );
    }
    final top = sums.entries.toList()
      ..sort((a, b) {
        final by = b.value.$1.compareTo(a.value.$1);
        return by != 0 ? by : a.key.id.compareTo(b.key.id);
      });
    final placed = <Rect>[];
    for (final MapEntry(:key, :value) in top) {
      if (placed.length == 5) break;
      final (amount, tick, modifier) = value;
      final age = _time - tick;
      final label = amount < 1000
          ? (amount / 1000).toStringAsFixed(1)
          : '${(amount / 1000).round()}';
      final pop = _still ? 1.0 : 1 + math.max(0, .3 - age.clamp(0, 9) * .1);
      final big =
          cell *
          pop *
          (amount >= 200000
              ? .5
              : amount >= 50000
              ? .44
              : .36);
      final spot =
          _movingCenter(key, size) - Offset(0, cell * (.78 + age * .025));
      final box = Size(big * .68 * label.length + 4, big);
      final p = Offset(
        spot.dx.clamp(box.width / 2, size.width - box.width / 2),
        math.max(spot.dy, box.height),
      );
      // Vướng số khác thì nhích lên hoặc xuống một dòng, vẫn vướng thì bỏ.
      final free = [0.0, -1.1, 1.1]
          .map((k) => p + Offset(0, k * big))
          .where((q) => q.dy >= box.height / 2)
          .where(
            (q) => !placed.any(
              Rect.fromCenter(
                center: q,
                width: box.width,
                height: box.height,
              ).overlaps,
            ),
          )
          .firstOrNull;
      if (free == null) continue;
      placed.add(
        Rect.fromCenter(center: free, width: box.width, height: box.height),
      );
      _text(
        canvas,
        label,
        free,
        big,
        modifier > 0
            ? GcColors.energy
            : modifier < 0
            ? const Color(0xffc3cbd3)
            : Colors.white,
        bold: true,
        outline: true,
        opacity: ((20 - age) / 7).clamp(0, 1),
      );
    }
  }

  /// Số quái hạ liền nhau, nằm giữa mép trên cùng hàng với tên bản đồ.
  void _combo(Canvas canvas, Size size) {
    final f = fx;
    if (f == null || f.combo < BoardFx.comboFrom || _still) return;
    if (game.mother != null || game.mission != null) return;
    final age = _now - f.comboAt;
    if (age < 0 || age > BoardFx.comboGap) return;
    _text(
      canvas,
      'Hạ liền ${f.combo}',
      Offset(size.width / 2, 15),
      15 * (1 + math.max(0.0, .2 - age * .05)),
      GcColors.energy,
      bold: true,
      outline: true,
      opacity: (2 - age * 2 / BoardFx.comboGap).clamp(0.0, 1.0),
    );
  }
}
