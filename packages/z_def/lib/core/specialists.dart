part of 'game.dart';

enum Combo {
  blast('Súng băng + Đại bác', 'Thêm 30% sát thương nổ lên quái chậm.'),
  ramp('Súng băng + Tia laser', 'Tích nhiệt nhanh gấp đôi lên quái chậm.'),
  burn('Đại bác (Đạn cháy) + Súng liên thanh', 'Quái đang cháy mất 3 giáp.'),
  ion(
    'Cột điện + Tia laser (Laser phá màng)',
    'Laser phá màng nhanh gấp đôi khi quái trúng điện.',
  );

  const Combo(this.label, this.detail);
  final String label, detail;
  static Set<Combo> available(
    Set<TowerType> towers,
    Map<TowerType, String>? modules,
  ) {
    bool has(TowerType a, TowerType b) =>
        towers.contains(a) && towers.contains(b);
    return {
      if (has(TowerType.ice, TowerType.cannon)) blast,
      if (has(TowerType.ice, TowerType.beam)) ramp,
      if (has(TowerType.cannon, TowerType.gun) &&
          (modules == null || modules[TowerType.cannon] == 'fire'))
        burn,
      if (has(TowerType.coil, TowerType.beam) &&
          (modules == null || modules[TowerType.beam] == 'ion'))
        ion,
    };
  }
}

extension SpecialCombat on Game {
  void _support() {
    for (final source in robots) {
      final repair = source.type == RobotType.engineer;
      if (!repair && source.type != RobotType.shielder) continue;
      if (source.frozen > 0 || ++source.supportClock < (repair ? hz : 6 * hz)) {
        continue;
      }
      source.supportClock = 0;
      for (final r in robots) {
        if (r == source || r.hp <= 0 || r is BossPart || !_near(source, r, 1)) {
          continue;
        }
        if (repair) {
          if (!r.canRepair) continue;
          r.hp += 8;
          if (r.hp > r.maxHp) {
            r.hp = r.maxHp;
            r.fraction = 0;
          }
        } else {
          r.shield += 30000;
        }
      }
    }
  }

  /// Mắt sấm trong trận thì sét nảy thêm vào con nó đang soi ở ngoài vùng.
  void _echo(Robot target, void Function(Robot) zap) {
    for (final r in robots) {
      if (r.hp > 0 &&
          !r.submerged &&
          r.markTicks > 0 &&
          r.marker?.fusion == Fusion.stormEye &&
          r.mark >= r.marker!.sight &&
          !_near(r, target, 1.5)) {
        zap(r);
        return;
      }
    }
  }

  /// Mắt sấm: giật con bị soi rồi nảy sang ba con gần nhất, yếu dần.
  void _thunder(Tower t, Robot target) {
    final used = {target};
    var from = target;
    var power = stormPower * t.factor;
    _hit(target, power, t);
    for (var i = 0; i < 3; i++) {
      Robot? next;
      var best = double.infinity;
      for (final r in robots) {
        if (r.hp <= 0 || r.submerged || used.contains(r)) continue;
        final dx = r.column - from.column, dy = r.y - from.y;
        final d = dx * dx + dy * dy;
        if (d <= 9 && d < best) {
          best = d;
          next = r;
        }
      }
      if (next == null) return;
      used.add(next);
      power *= .7;
      _trace(t, next);
      _hit(next, power, t);
      from = next;
    }
  }

  static const stormPower = 44.0;

  void _lightning(Tower t, Robot target) {
    final damage = t.type.damage * t.factor * (100 + t.charge) / 100;
    t.charge = 0;
    void zap(Robot r, [double scale = 1]) {
      _trace(t, r);
      if (r.shield > 0) r.charged = true;
      _hit(r, damage * scale, t);
      if (t.module == Module.surge) {
        r.frozen = max(
          r.frozen,
          ((3 + 6 * t.rank) * (t.has(Trait.stun) ? 1.1 : 1)).round(),
        );
      }
      if (t.module == Module.capacitor && r.hp == 0) {
        t.charge += ((5 + 5 * t.rank) * (t.has(Trait.charge) ? 1.1 : 1))
            .round();
      }
    }

    final radius = t.apex == Apex.storm || t.fusion == Fusion.rain ? 2 : 1;
    bool inside(Robot r) =>
        (r.column - target.column).abs() <= radius &&
        (r.row - target.row).abs() <= radius;
    for (final r in robots) {
      if (r.hp > 0 && !r.submerged && inside(r)) zap(r);
    }
    _echo(target, zap);
    if (t.battleLevel < 3 && t.apex != Apex.arc) return;
    final outside = robots
        .where((r) => r.hp > 0 && !r.submerged && !inside(r))
        .toList();
    var from = target;
    double distance(Robot r) =>
        (from.column - r.column).abs() + (from.y - r.y).abs();
    if (t.apex == Apex.arc) {
      var scale = 1.0;
      for (
        int i = 0;
        i < (t.fusion == Fusion.rain && target.wet ? 6 : 4) &&
            outside.isNotEmpty;
        i++
      ) {
        final next = outside.reduce(
          (a, b) => distance(a) <= distance(b) ? a : b,
        );
        outside.remove(next);
        scale *= .8;
        zap(next, scale);
        from = next;
      }
      if (t.battleLevel < 3) return;
      from = target;
    }
    outside.sort((a, b) {
      final diff = distance(a).compareTo(distance(b));
      return diff == 0 ? a.id.compareTo(b.id) : diff;
    });
    for (final r in outside.take(2)) {
      if (r.hp > 0) zap(r);
    }
  }
}
