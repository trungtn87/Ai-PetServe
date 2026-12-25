part of 'game.dart';

/// Vệt sáng khi lõi phát tác, chỉ để vẽ.
typedef CoreFlash = ({BossKind kind, int tick, double x, double y});

/// Lõi trùm lắp trong tháp.
extension CoreBattle on Game {
  double _coreForce(Tower t) => CoreSlot.strength[t.core!.level - 1];

  /// Sát thương một giây của tháp khi bắn [r], mốc cho bọ của Nữ chúa.
  double _coreRate(Tower t, Robot r) =>
      t.factor *
      switch (t.type) {
        TowerType.ice => CoreSlot.chill * .6,
        TowerType.beam => t.type.damage * t.speedFactor * 1.5,
        // Quạt lốc thổi quái đất yếu hẳn nên bọ cũng cắn nhẹ hơn.
        TowerType.antiAir when !r.airborne => t.type.damage * t.rate * .25,
        _ => t.type.damage * t.rate,
      };

  void _coreStep() {
    for (final t in towers) {
      final core = t.core;
      if (core == null || t.offline > 0) continue;
      if (t.type == TowerType.ice && waveTick % hz == t.slot % hz) {
        final r = t.target(robots);
        if (r != null) _coreHit(r, CoreSlot.chill * t.factor, t);
      }
      if (core.kind != BossKind.queen ||
          (waveTick + t.slot * 7) % (8 * hz) != 4 * hz) {
        continue;
      }
      final prey = robots.where((r) => r.hp > 0 && t.covers(r)).toList()
        ..sort((a, b) => b.hp.compareTo(a.hp));
      final bite = CoreSlot.bite * _coreForce(t);
      _coring = true;
      for (final r in prey.take(3)) {
        _apply(r, (_coreRate(t, r) * bite * 1000).round(), t);
        _coreFlash(BossKind.queen, r);
      }
      _coring = false;
    }
  }

  /// Sau mỗi đòn trúng của tháp có lõi. Đòn do lõi gây ra không gọi lại.
  void _coreHit(Robot r, num damage, Tower t) {
    final core = t.core;
    if (core == null || _coring || core.kind == BossKind.queen) return;
    _coring = true;
    final force = _coreForce(t);
    switch (core.kind) {
      case BossKind.eye:
        if (++t.coreBeat % 4 == 0 && r.hp > 0) {
          _hit(r, damage * CoreSlot.crit * force, t);
          if (t.type != TowerType.beam) _coreFlash(BossKind.eye, r);
        }
      case BossKind.giant:
        if (r.hp > 0 && !r.submerged) {
          _apply(
            r,
            (damage * CoreSlot.acid * force * 1000).round(),
            t,
            poison: true,
          );
          if (++t.coreBeat % 6 == 0) _coreFlash(BossKind.giant, r);
        }
      case BossKind.hound:
        var left = 2;
        for (final o in [...robots]) {
          if (o == r || o.hp <= 0 || o.submerged) continue;
          if ((o.x - r.x).abs() > 1.5 || (o.y - r.y).abs() > 1.5) continue;
          _apply(o, (damage * CoreSlot.spill * force * 1000).round(), t);
          if (++t.coreBeat % 6 == 0) _coreFlash(BossKind.hound, o);
          if (--left == 0) break;
        }
      case BossKind.queen:
    }
    _coring = false;
  }

  void _coreFlash(BossKind kind, Robot r) {
    if (!effects) return;
    if (coreFlashes.length >= 24) coreFlashes.removeAt(0);
    coreFlashes.add((kind: kind, tick: tick, x: r.x, y: r.y));
  }
}
