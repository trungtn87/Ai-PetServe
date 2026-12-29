part of 'board_painter.dart';

/// Thân trùm trên sân: to gấp rưỡi, nứt dần theo hồi, phá cửa vào và nổ dây
/// chuyền lúc chết. Cột trúng đòn vẫn như luật, chỉ hình là to hơn.
extension _BossBody on BoardPainter {
  /// Số lớp vết nứt: hồi 1 còn lành, hồi 2 một lớp, hồi 3 hai lớp.
  static int _wounds(Game game, Mother m) {
    if (m.core.hp <= 0) return 2;
    if (game.bossActs) return m.act - 1;
    final left = m.core.hp / m.core.maxHp;
    return left > .7
        ? 0
        : left > .35
        ? 1
        : 2;
  }

  /// Chân trùm đứng đúng ô của luật, phần to thêm nhô lên trên.
  Offset _stand(Offset c, double cell) =>
      c - Offset(0, cell * .4 * ((c.dy / _height - 1) / 2).clamp(0, 1));

  void _boss(
    Canvas canvas,
    Offset p,
    double cell,
    BossPart r,
    Paint paint,
    Color? tint,
  ) {
    final m = game.mother!;
    p = _stand(p, cell);
    bool alive(int column) =>
        m.pods.any((pod) => pod.column == column && pod.hp > 0);
    if (m.mad && !_still) {
      if (m.casting) p += Offset(cell * .05 * math.sin(_time * 1.3), 0);
      final age = _time - m.attackAt;
      if (age >= 0 && age < 21) {
        // Húc tới sát tường rồi lùi lại, đầu xe không đè lên tháp.
        p += Offset(0, (_height * 11.6 - p.dy) * math.sin(math.pi * age / 21));
      }
    }
    // Nữ chúa chồm lên lúc gọi quái, ba trùm kia lúc ra chiêu.
    final calls = m.kind == BossKind.queen && !m.mad;
    final age = _time - (calls ? fx?.calledAt ?? -hz : m.castAt);
    final long = calls ? BoardFx.callTicks : 16, art = _art;
    final wounds = _wounds(game, m);
    if (wounds == 2 && !_still && !FrameMeter.lite) {
      for (var i = 0; i < 3; i++) {
        final u = (_time / 34 + i / 3) % 1;
        _kit.put(
          canvas,
          'smoke',
          .25 + u * .7,
          p + Offset((i - 1) * 1.1 + u * .3, -.7 - u * 1.5) * cell,
          cell * (.9 + u * .9),
          turn: i * 2.0,
          alpha: .55 * (1 - u),
        );
      }
    }
    final drawn =
        art != null &&
        m.kind.paint(
          canvas,
          art,
          p,
          cell * BoardPainter._span(r) * (m.mad ? 1.06 : 1),
          mad: m.mad,
          exposed: m.act == 3 || m.phase == BossPhase.exposed,
          beat: _calm ~/ 4,
          paint: paint,
          shut: m.shut,
          split: m.split,
          left: alive(3),
          right: alive(5),
          roar: age >= 0 && age < long && !_still ? (age + 1) / (long + 1) : 0,
          cracks: wounds,
          pulse: _still ? .7 : .7 + .3 * math.sin(_time * .22),
        );
    if (!drawn) _plainRobot(canvas, p, cell, r, tint);
  }

  // Xác trùm rung và nổ lặt vặt trong 30 nhịp, rồi nổ lớn.
  static const _bang = 30;

  ({Mother mother, double age})? get _fallen {
    final m = game.mother, at = fx?.fellAt;
    if (m == null || at == null || m.core.hp > 0) return null;
    final age = _now - at;
    return age < 0 || age > BoardFx.fallTicks ? null : (mother: m, age: age);
  }

  void _fallenBody(Canvas canvas, Size size, double cell) {
    final f = _fallen, art = _art;
    if (f == null || art == null) return;
    final m = f.mother, age = f.age;
    if (age > (_still ? 14 : _bang + 3)) return;
    final u = (age / _bang).clamp(0.0, 1.0);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (_still) {
      paint.color = Color.fromRGBO(255, 255, 255, 1 - age / 14);
    } else {
      // Nóng dần lên trước vụ nổ lớn, không chớp.
      paint.colorFilter = ColorFilter.mode(
        Color.fromRGBO(255, 214, 150, .55 * u * u),
        BlendMode.srcATop,
      );
    }
    final p =
        _stand(BoardPainter.robotCenter(m.core, size), cell) +
        (_still
            ? Offset.zero
            : Offset(math.sin(age * 2.3), math.cos(age * 1.7) * .5) *
                  cell *
                  .07 *
                  (.3 + u));
    m.kind.paint(
      canvas,
      art,
      p,
      cell * BoardPainter._span(m.core) * (m.mad ? 1.06 : 1),
      mad: m.mad,
      exposed: true,
      split: true,
      left: false,
      right: false,
      beat: 0,
      paint: paint,
      cracks: 2,
      pulse: 1,
    );
  }

  void _fallenBlast(Canvas canvas, Size size, double cell) {
    final f = _fallen;
    if (f == null || _still) return;
    final p = _stand(BoardPainter.robotCenter(f.mother.core, size), cell);
    for (var i = 0; i < 8; i++) {
      final u = (f.age - i * 3.4) / 15;
      if (u < 0 || u >= 1) continue;
      final a = i * 2.4;
      _kit.boom(
        canvas,
        p + Offset(math.cos(a) * 1.5, math.sin(a) * 1.15 - .2) * cell,
        cell * (.9 + .12 * (i % 4)),
        u,
        i * 5 + 1,
      );
    }
    final u = (f.age - _bang) / (BoardFx.fallTicks - _bang);
    if (u < 0 || u >= 1) return;
    final color = f.mother.kind.tone(f.mother.mad);
    _glow(canvas, p, cell * 4.2, color, (1 - u * 2).clamp(0, .7));
    _kit
      ..put(canvas, 'acid', u, p, cell * 6, turn: 1.1, alpha: .9)
      ..boom(canvas, p, cell * 3.4, u, 3)
      ..ring(canvas, p, cell * (2 + 7 * math.sqrt(u)), color, 1 - u);
  }

  /// Cửa bị phá: khói và mảnh thép văng ra lúc trùm vừa bước vào sân.
  void _breach(Canvas canvas, double w, double h, double cell) {
    final m = game.mother;
    if (m == null || _still) return;
    final u = (_time - m.core.born) / 26;
    if (u < 0 || u >= 1) return;
    final c = Offset(3.5 * w, .7 * h);
    for (final side in const [-1.0, 1.0]) {
      _kit
        ..put(
          canvas,
          'smoke',
          u,
          c + Offset(side * (1 + u) * cell, 0),
          cell * 3.4,
          turn: side,
        )
        ..put(
          canvas,
          'steel',
          u,
          c + Offset(side * cell * .9, cell * u),
          cell * 4,
          turn: side * 2,
        );
    }
  }
}
