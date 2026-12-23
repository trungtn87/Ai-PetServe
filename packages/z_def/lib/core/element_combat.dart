part of 'game.dart';

class Enhancements {
  Enhancements(Progress p, TowerType t) {
    final m = p.mastery[t];
    if (m != null) {
      for (final i in m.selected) {
        skills.add(talents[t]![i].trait);
      }
      damage = max(0, m.level - 6);
    }
    for (final g in p.mounted[t] ?? const <Gem>[]) {
      // Nhân bậc bằng BigInt trước. Chỉ thu gọn khi đưa vào mô phỏng,
      // chừa đủ bit cho tổng 3 ô ngọc và phần thưởng của đặc tính.
      int scaled(int perRank) =>
          min(1 << 50, (g.rank * BigInt.from(perRank)).toInt());
      switch (g.kind) {
        case GemKind.damage:
          damage += scaled(4);
        case GemKind.speed:
          speed += scaled(3);
        case GemKind.range:
          range = min(10, range + scaled(1));
        case GemKind.pierce:
          pierce += scaled(2);
        case GemKind.splash:
          splash += scaled(5);
        case GemKind.hunter:
          prey[g.prey!] = (prey[g.prey!] ?? 0) + scaled(8);
      }
    }
    if (skills.contains(Trait.damage)) damage += 5;
    if (skills.contains(Trait.speed)) speed += 5;
  }
  int damage = 0, speed = 0, range = 0, pierce = 0, splash = 0;
  final prey = <RobotType, int>{};
  final skills = <Trait>{};
  int bonus(Robot r) {
    int n = r is BossPart ? 0 : prey[r.type] ?? 0;
    for (final skill in skills) {
      n += switch (skill) {
        Trait.armor when r.armor > 0 => 8,
        Trait.wounded when r.hp * 2 <= r.maxHp => 8,
        Trait.fresh when r.hp == r.maxHp && r.fraction == 0 => 8,
        Trait.slow when r.slowed => 10,
        Trait.burn when r.burnTicks > 0 => 10,
        Trait.wing when r.airborne => 8,
        Trait.crowd when r.type == RobotType.swarm => 8,
        Trait.boss when r is BossPart => 8,
        Trait.ground when !r.airborne => 5,
        Trait.shield when r.shield > 0 => 10,
        _ => 0,
      };
    }
    return n;
  }
}

extension FusionCombat on Game {
  void _zone(Tower t, Robot target) {
    for (
      int c = max(1, target.column - 1);
      c <= min(columns, target.column + 1);
      c++
    ) {
      for (
        int row = max(1, target.row - 1);
        row <= min(13, target.row + 1);
        row++
      ) {
        _fires[(c, row)] = (source: t, until: tick + 4 * hz);
      }
    }
  }

  void _vortex(Tower t, Robot target) {
    final snow = t.fusion == Fusion.snow;
    _trace(t, target);
    for (final r in robots) {
      if (r.hp <= 0 ||
          r.submerged ||
          (snow ? !_near(r, target, 1.35) : r.column != target.column)) {
        continue;
      }
      if (snow) {
        r.smoke = 45;
        r.smokeTicks = 3 * hz;
        r.slowed = true;
      } else {
        r.burning = t;
        if (r.burnTicks == 0) r.burnClock = 0;
        r.burnTicks = 4 * hz;
      }
      _hit(r, t.type.damage * t.factor * (snow && r.airborne ? 1.5 : .75), t);
    }
  }
}
