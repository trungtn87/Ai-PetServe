part of 'board_painter.dart';

/// Tháp nghiêng về mục tiêu, quái nghiêng theo hướng đi và ngã xuống khi chết.
/// Chỉ là dáng vẽ, chỗ đứng và tầm bắn vẫn theo luật.
extension _Lean on BoardPainter {
  /// Độ xô ngang của tháp ở ô [slot]. Vùng thả bẫy và chuồng chó không ngắm.
  double _bend(int slot) {
    if (_still) return 0;
    return switch (game.at(slot)?.type) {
      null || TowerType.swamp || TowerType.jar || TowerType.kennel => 0,
      _ => fx?.aim[slot] ?? 0,
    };
  }

  double _tilt(Robot r) {
    if (_still || r.submerged || r.frozen > 0) return 0;
    final a = fx?.tilt[r.id] ?? 0;
    return a.abs() < .012 ? 0 : a;
  }

  static const _down = 7, _gone = 26;

  /// Xác quái đổ nghiêng xuống sàn rồi mờ dần, nằm dưới chân con còn sống.
  void _bodies(Canvas canvas, double w, double h, double cell) {
    final art = _art;
    if (_still || art == null) return;
    final all = fx?.deaths ?? const <Death>[];
    // Đông quá thì chỉ những con mới nhất có xác.
    for (final d in all.skip(math.max(0, all.length - 16))) {
      final age = _now - d.tick, r = d.who;
      if (age < 0 || age >= _gone || r is BossPart || r.role != null) continue;
      if (d.size <= .5 || r.submerged) continue;
      final fall = Curves.easeInQuad.transform((age / _down).clamp(0, 1));
      final fade = ((_gone - age) / 12).clamp(0.0, 1.0);
      final side = d.id.isEven ? 1.0 : -1.0;
      final size = cell * BoardPainter._span(r);
      final at =
          _Shots._spot(d, w, h) +
          Offset(
            -side * size * .16 * fall,
            cell * .3 -
                math.sin((age / _down).clamp(0, 1) * math.pi) * cell * .22,
          );
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(1, 1 - .22 * fall)
        ..rotate(side * 1.45 * fall);
      art.draw(
        canvas,
        '${r.leader
            ? zone.chiefFrame
            : r.type == RobotType.worm && !r.head
            ? 'wormb'
            : _skin(r)}_0',
        Offset(0, -size * .3),
        size,
        paint: Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = ColorFilter.mode(
            Color.fromRGBO(150, 142, 152, fade),
            BlendMode.modulate,
          ),
      );
      canvas.restore();
    }
  }
}
