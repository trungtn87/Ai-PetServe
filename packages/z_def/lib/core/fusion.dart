part of 'game.dart';

extension RecipePower on Fusion {
  double get power => switch (this) {
    Fusion.lava => 4.8,
    Fusion.snow => 1.6,
    Fusion.rain => 3.2,
    Fusion.light => 4.2,
    Fusion.twister => 1.6,
    Fusion.grove => .95,
    Fusion.toxicCloud => 3.5,
    Fusion.toxicSwamp => 2.6,
    Fusion.thornPoison => 1.6,
    Fusion.stormEye => 1.6,
    Fusion.fireMine => 2.3,
    Fusion.venomPack => 2,
  };
}

extension GiftDescription on TowerType {
  String get giftName => switch (this) {
    TowerType.gun => 'Đạn kèm',
    TowerType.cannon => 'Nổ',
    TowerType.ice => 'Lạnh',
    TowerType.antiAir => 'Gió',
    TowerType.beam => 'Xuyên',
    TowerType.coil => 'Điện',
    TowerType.mortar => 'Lửa',
    TowerType.spore => 'Độc',
    TowerType.vine => 'Trói',
    TowerType.swamp => 'Axit',
    TowerType.seer => 'Soi',
    TowerType.jar => 'Bẫy',
    TowerType.kennel => 'Chó',
  };

  String effectOn(TowerType base) => base == this
      ? switch (base) {
          TowerType.ice => 'Làm chậm thêm 12 điểm %',
          TowerType.seer => 'Sát thương ×1,7 và soi thêm 12 điểm %',
          _ => 'Sát thương ×1,7',
        }
      : switch (this) {
          TowerType.gun => 'Bắn kèm, ưu tiên một con khác.',
          TowerType.cannon => 'Nổ lan lên quái đất trong 1,1 ô.',
          TowerType.ice => 'Làm chậm quái đất quanh mục tiêu 2 giây.',
          TowerType.antiAir => 'Đẩy lùi quái, đánh mạnh Mắt bay.',
          TowerType.beam => 'Bắn xuyên cả cột trong tầm.',
          TowerType.coil => 'Sét nảy qua 4 con, mỗi lần còn 75%.',
          TowerType.mortar => 'Đốt vùng 3 × 3 trong 2 giây.',
          TowerType.spore => 'Thêm độc cho 3 con quanh mục tiêu.',
          TowerType.vine => 'Cứ 4 giây trói một con.',
          TowerType.swamp => 'Ăn mòn 4 giáp, xuyên màng nhầy.',
          TowerType.seer => 'Soi quái trong 1 ô suốt 1,5 giây.',
          TowerType.jar => 'Thả bình mỗi 2 giây, để dành 3 bình.',
          TowerType.kennel => 'Cứ 9 giây thả một chó máy.',
        };
}

String pairedName(TowerType base, TowerType? other) => other == null
    ? base.label
    : '${base.label} ${base == other ? "đôi" : other.giftName}';

Fusion? recipeFor(TowerType base, TowerType other) =>
    Fusion.values.where((f) => f.base == base && f.other == other).firstOrNull;

extension FreeFusion on Game {
  bool get fusionOpen => freeFusion && !legacyRules && _fusionPhase;

  bool _pairReady(Tower keep, Tower add) =>
      fusionOpen &&
      keep != add &&
      keep.readyToFuse &&
      add.readyToFuse &&
      !add.surged;

  bool canFuse(Tower keep, Tower add) =>
      _pairReady(keep, add) && towers.contains(keep) && towers.contains(add);

  bool fuse(int keep, int add) => issue(Order.fuse, keep, add);

  bool mergeWeakest() {
    if (!fusionOpen || towers.any((t) => t.battleLevel < 3)) return false;
    final ready = towers.where((t) => t.readyToFuse).toList();
    if (ready.length < 2) return false;
    final keep = ready.length == 2 && ready.any((t) => t.surged)
        ? ready.firstWhere((t) => t.surged)
        : ready.reduce((a, b) => a.damage >= b.damage ? a : b);
    ready.removeWhere((t) => t == keep || t.surged);
    if (ready.isEmpty) return false;
    return fuse(
      keep.slot,
      ready.reduce((a, b) => a.damage <= b.damage ? a : b).slot,
    );
  }

  void _merge(Tower keep, Tower add) {
    _scrap(add);
    towers.remove(add);
    add.consumed = true;
    _attach(keep, add);
    keep
      ..offline = hz
      ..mergedAt = tick
      ..mergedFrom = add.slot;
  }

  // Dùng chung khi ghép trực tiếp và dựng lại tháp ở đầu một lượt.
  void _attach(Tower keep, Tower add) {
    final f = recipeFor(keep.type, add.type);
    keep.absorbed = add.type;
    if (keep.doubled) return;

    // Nguồn riêng trong bảng đóng góp, không có lõi, nhánh đỉnh hay module.
    final gift =
        Tower(
            keep.slot,
            add.type,
            level: add.level,
            ammo: add.ammo,
            refinement: add.refinement,
            enhancements: add.enhancements,
            resistance: add.resistance,
            scale: add.scale,
            weather: add.weather,
            open: keep.open,
            battleModules: add.battleModules,
          )
          ..battleLevel = 3
          ..isGift = true;
    keep.gift = gift;
    history.add(gift);
    if (f == null || !progress.recipes.contains(f)) return;
    // Giữ định danh để mọi hiệu ứng trên sân và Siêu tháp đi theo.
    // Chốt điểm đã gây dưới tên cũ trước khi đổi công thức.
    final before = Tower(keep.slot, keep.type, level: keep.level)
      ..damage = keep.damage
      ..damageFraction = keep.damageFraction
      ..slowTicks = keep.slowTicks;
    history.add(before);
    final rare = preview(keep.slot, keep.type, fusion: f);
    keep
      ..damage = 0
      ..damageFraction = 0
      ..slowTicks = 0
      ..fusion = f
      ..level = max(keep.level, rare.level)
      ..ammo = max(keep.ammo, rare.ammo)
      ..apex = rare.apex;
    if (challenge?.id == ChallengeId.noMain && challenge?.main == f.name) {
      _failure ??= 'Đã ghép ${f.label}';
    }
  }

  void _chargeGifts() {
    for (final t in towers) {
      final g = t.gift;
      if (g == null || t.offline > 0 || t.skipsAttack) continue;
      t.sinceAttack++;
      if (g.type == TowerType.jar || g.type == TowerType.kennel) {
        final jar = g.type == TowerType.jar;
        final period = (jar ? 2 : 9) * hz;
        if (++t.pulse >= period) {
          if (jar ? waiting(g).length < 3 && _lay(g) : _run(g)) {
            t.pulse = 0;
          } else {
            t.pulse = period - 1;
          }
        }
      } else {
        t.stored = min(4 * hz, t.stored + 1);
      }
    }
    if (_giftFires.isEmpty) return;
    _giftFires.removeWhere((_, f) => f.until <= tick);
    for (final r in robots) {
      final f = _giftFires[(r.column, r.row)];
      if (f != null && _visible(f.source, r)) {
        _apply(r, (1000 * f.rate / hz).round(), f.source);
      }
    }
  }

  bool _visible(Tower g, Robot r) =>
      r.hp > 0 &&
      !r.submerged &&
      r.visibleTo(g.type) &&
      (!r.airborne || g.type.hitsAir);

  bool _inRange(Tower t, Robot r) {
    final pad = t.type == TowerType.beam ? 1 : 0;
    return r.column >= t.left - pad &&
        r.column <= t.right + pad &&
        (r.row >= t.top || r.distance + t.extraRange >= (t.top - 1) * units) &&
        (r.row <= t.bottom ||
            t.type == TowerType.mortar &&
                r.distance < t.bottom * units + t.extraRange);
  }

  Robot? _nearestGift(Tower t, [Robot? except]) {
    Robot? best;
    for (final r in robots) {
      if (r != except &&
          _visible(t.gift!, r) &&
          _inRange(t, r) &&
          (best == null || r.remaining < best.remaining)) {
        best = r;
      }
    }
    return best;
  }

  void _autoGift(Tower t) {
    if (t.stored == 0) return;
    final continuous = t.type == TowerType.beam || t.type == TowerType.ice;
    if (t.sinceAttack < (continuous ? hz ~/ 2 : hz)) return;
    var target = t.target(robots);
    if (target == null &&
        t.module == Module.split &&
        t.type == TowerType.beam) {
      final column = t.targetSide(robots);
      if (column != null) {
        target = robots
            .where((r) => r.column == column && _visible(t.gift!, r))
            .firstOrNull;
      }
    }
    if (continuous && target != null && _visible(t.gift!, target)) {
      _releaseGift(t, target);
      return;
    }
    if (t.sinceAttack < hz || target != null && _visible(t.gift!, target)) {
      return;
    }
    final fallback = _nearestGift(t);
    if (fallback != null) _releaseGift(t, fallback);
  }

  // Giáp là chi phí mỗi giây, cùng đơn vị thời gian với sức của quà.
  void _giftDamage(
    Tower g,
    Robot r,
    double rate,
    double seconds, {
    bool acid = false,
  }) {
    final raw = (rate * g.factor * seconds * 1000).clamp(0, 1 << 48).round();
    final armor = acid
        ? 0
        : (max(0, r.armor - (g.enhancements?.pierce ?? 0)) * seconds * 1000)
              .round();
    final defer = _beforeArmor(r, g);
    _apply(
      r,
      defer ? raw : max(0, raw - armor),
      g,
      poison: acid,
      armorCost: defer ? armor : 0,
    );
  }

  void _releaseGift(Tower t, Robot target, {Jar? jar}) {
    final g = t.gift!;
    if (t.stored == 0 || t.offline > 0 || t.skipsAttack) return;
    if (!_visible(g, target)) {
      if (t.sinceAttack < hz) return;
      final next = _nearestGift(t);
      if (next == null) return;
      target = next;
    }
    final seconds = t.stored / hz;
    final ticks = t.stored;
    t.stored = t.sinceAttack = 0;
    bool nearby(Robot r, double range) {
      final dx = r.column - (jar?.column ?? target.column),
          dy = r.y - (jar?.y ?? target.y);
      return dx * dx + dy * dy <= range * range && _visible(g, r);
    }

    if (g.type == TowerType.gun) target = _nearestGift(t, target) ?? target;
    if (effects) _trace(g, target);
    switch (g.type) {
      case TowerType.gun:
        _giftDamage(g, target, 33, seconds);
      case TowerType.cannon:
      case TowerType.swamp:
        final acid = g.type == TowerType.swamp;
        for (final r in robots) {
          if (!nearby(r, acid ? 0.8 : 1.1)) continue;
          if (acid) r.cracked = max(4, r.cracked);
          _giftDamage(g, r, acid ? 36 : 44, seconds, acid: acid);
        }
      case TowerType.ice:
        for (final r in robots) {
          if (!nearby(r, 1.2)) continue;
          r
            ..frostTicks = 2 * hz
            ..frostSource = g
            ..frost =
                (min(75, slow * (g.has(Trait.chill) ? 1.05 : 1) + 10) * .7)
                    .round();
        }
      case TowerType.antiAir:
        // Gió đẩy nhanh hơn tốc độ quái đi tới khi chồng vùng chậm.
        // Súng băng đôi còn có thể giữ quái ở mép vùng bắn nhiều phút.
        final acid = t.type == TowerType.swamp;
        final frost = target.chilling?.doubled == true && target.slowed;
        final control = acid || t.type == TowerType.ice || frost;
        _giftDamage(
          g,
          target,
          target.airborne
              ? 26
              : acid
              ? 11.2
              : 16,
          seconds,
        );
        if (target is BossPart ||
            target.type == RobotType.worm ||
            target.type == RobotType.nest ||
            _unstoppable ||
            tick < target.gustUntil) {
          return;
        }
        target.gustUntil = tick + (frost ? 26 * hz ~/ 10 : 2 * hz);
        final heavy = target.leader || target.type == RobotType.heavy;
        final back = units * (control ? 28 : 40) ~/ (heavy ? 200 : 100);
        if (target.path == null) {
          target.distance = max(0, target.distance - back);
          if (target.landing != null) target.glide();
        } else {
          target.follow(max(0, target.travel - back));
        }
      case TowerType.beam:
        for (final r in robots) {
          if (r.column == target.column && _inRange(t, r) && _visible(g, r)) {
            _giftDamage(g, r, 22, seconds);
          }
        }
      case TowerType.coil:
        final first = target;
        Robot? second;
        var power = 24.0;
        for (var i = 0; i < 4; i++) {
          if (i == 1) second = target;
          if (effects && i > 0) _trace(g, target);
          _giftDamage(g, target, power, seconds);
          if (i == 3) break;
          Robot? next;
          var best = 9.0;
          // Khi bằng khoảng cách thì lấy con sau cùng như đòn điện.
          // Quét ngược để dừng ngay khi đã có mục tiêu cùng vị trí.
          final x = target.column, y = target.y;
          for (int j = robots.length - 1; j >= 0; j--) {
            final r = robots[j];
            if (r == first || r == second || r == target) continue;
            final dx = r.column - x;
            if (dx * dx > best) continue;
            final dy = r.y - y;
            final d = dx * dx + dy * dy;
            if ((d < best || next == null && d == best) && _visible(g, r)) {
              best = d;
              next = r;
              if (d == 0) break;
            }
          }
          if (next == null) break;
          target = next;
          power *= .75;
        }
      case TowerType.mortar:
        final x = jar?.column ?? target.column, y = jar?.row ?? target.row;
        for (int c = x - 1; c <= x + 1; c++) {
          for (int row = y - 1; row <= y + 1; row++) {
            final key = (c, row);
            final old = _giftFires[key];
            // Một vùng duy nhất. Dồn phần chưa đốt của chính nguồn này
            // vào hai giây kế, tránh mất sức khi bắn nhanh.
            final left = old != null && old.source == g
                ? old.rate * max(0, old.until - tick) / hz
                : 0.0;
            _giftFires[key] = (
              source: g,
              until: tick + 2 * hz,
              rate: (left + 44 * g.factor * seconds) / 2,
            );
          }
        }
      case TowerType.spore:
        t.pulse += ticks;
        if (t.pulse >= hz) {
          final layers = t.pulse ~/ hz;
          t.pulse %= hz;
          for (final r in robots.where((r) => nearby(r, 1)).take(3)) {
            _poison(r, g, layers);
          }
        }
      case TowerType.vine:
        t.pulse += ticks;
        if (t.pulse >= 4 * hz) {
          t.pulse -= 4 * hz;
          target.bound = max(target.bound, target is BossPart ? hz ~/ 2 : hz);
          _giftDamage(g, target, 90, 1);
        }
      case TowerType.seer:
        for (final r in robots) {
          if (!nearby(r, 1)) continue;
          _mark(g, r, (g.sight * .6).round(), hz * 3 ~/ 2);
          _giftDamage(g, r, 10, seconds);
        }
      case TowerType.jar || TowerType.kennel:
        break;
    }
  }
}
