part of 'board_painter.dart';

/// Đầu súng xoay của tháp có nòng: bệ đứng yên, đầu quay theo hướng đạn.
/// Tranh dựng sẵn chín góc từ chĩa thẳng lên, qua trái, tới chĩa thẳng xuống.
/// Góc lẻ xoay thêm một chút, bên phải thì lật gương.
abstract final class Turret {
  static const mount = 'turret_mount';
  static const _step = math.pi / 8, _views = 9;

  /// Sàn nhìn chếch nên một hàng ô trên màn ngắn hơn ngoài thật.
  static const _slant = .788, _rise = .616;

  /// Đầu nòng cách tâm bệ và cao bao nhiêu, tính theo ô.
  static const _guns = {
    TowerType.gun: (.68, .62),
    TowerType.cannon: (.63, .65),
    TowerType.mortar: (.25, .8),
    TowerType.beam: (.32, .9),
    TowerType.spore: (.6, .5),
    TowerType.vine: (.7, .62),
    TowerType.antiAir: (.08, .6),
  };
  static const _fused = {
    Fusion.snow: (.08, .6),
    Fusion.twister: (.08, .6),
    Fusion.fireMine: (.2, .75),
    Fusion.thornPoison: (.5, .85),
    Fusion.light: (.42, .85),
  };

  static Set<String> sheets(Iterable<TowerType> towers) => {
    for (final t in towers)
      if (_guns.containsKey(t)) ...{mount, 'turret_${t.name}'},
  };
  static Set<String> fused(Fusion f) => {
    if (_fused.containsKey(f)) ...{mount, 'turret_${f.name}'},
  };

  static (double, double)? _tip(TowerType type, Fusion? fusion) =>
      fusion == null ? _guns[type] : _fused[fusion];
  static bool turns(TowerType type, Fusion? fusion) =>
      _tip(type, fusion) != null;

  /// Hướng quay để nòng chĩa từ tâm bệ tới điểm lệch ([dx], [dy]) trên màn.
  /// 0 là thẳng lên, dương là sang phải.
  static double toward(double dx, double dy) => math.atan2(dx, -dy / _slant);

  /// Quay một phần [rate] từ [from] tới [to] theo đường gần nhất.
  static double swing(double from, double to, double rate) {
    final turn = (to - from + math.pi) % (2 * math.pi) - math.pi;
    return (from + turn * rate + math.pi) % (2 * math.pi) - math.pi;
  }

  static Offset _way(double yaw) =>
      Offset(math.sin(yaw), -math.cos(yaw) * _slant);

  /// Đầu nòng so với tâm ô, nơi đạn bay ra.
  static Offset? muzzle(
    TowerType type,
    Fusion? fusion,
    double yaw,
    double cell,
  ) {
    final tip = _tip(type, fusion);
    if (tip == null) return null;
    return (_way(yaw) * tip.$1 - Offset(0, tip.$2 * _rise - .1)) * cell * 1.06;
  }

  /// Vẽ bệ và đầu súng. Trả về false khi tranh chưa nạp để vẽ tranh liền khối.
  static bool draw(
    Canvas canvas,
    ZArt art,
    Offset c,
    double cell,
    TowerType type, {
    required double yaw,
    required Paint paint,
    int tier = 0,
    Fusion? fusion,
    double kick = 0,
  }) {
    if (!turns(type, fusion)) return false;
    final level = fusion == null ? tier.clamp(0, 3) : 0;
    final name = 'turret_${fusion?.name ?? '${type.name}$level'}';
    final far = yaw.abs(), view = (far / _step).round().clamp(0, _views - 1);
    if (!art.ready('${name}_$view') || !art.ready('${mount}_$level')) {
      return false;
    }
    final at = c - Offset(0, cell * .3), width = cell * 2.12;
    art.draw(canvas, '${mount}_$level', at, width, paint: paint);
    final head = at - _way(yaw) * (cell * .09 * kick);
    canvas
      ..save()
      ..translate(head.dx, head.dy);
    if (yaw > 0) canvas.scale(-1, 1);
    canvas.rotate(view * _step - far);
    art.draw(canvas, '${name}_$view', Offset.zero, width, paint: paint);
    canvas.restore();
    return true;
  }
}

extension _Turrets on BoardPainter {
  /// Hướng nòng của tháp ở ô [slot]; null khi tháp không có nòng để xoay.
  double? _yaw(int slot) {
    final t = game.at(slot);
    if (t == null || !Turret.turns(t.type, t.fusion)) return null;
    return fx?.yaw[slot] ?? 0;
  }

  /// Nơi đạn rời tháp ở ô [slot], so với tâm ô.
  Offset _nozzle(int slot, double cell) {
    final yaw = _yaw(slot), t = game.at(slot);
    return (yaw == null || t == null
            ? null
            : Turret.muzzle(t.type, t.fusion, yaw, cell)) ??
        Offset(_bend(slot) * cell * .6, -cell * .5);
  }
}
