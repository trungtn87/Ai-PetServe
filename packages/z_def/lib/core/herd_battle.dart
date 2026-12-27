part of 'game.dart';

extension HerdBattle on Game {
  void _herdStep() {
    _slugs.clear();
    _crabs.clear();
    _eaters.clear();
    for (final r in robots) {
      if (r.prone && tick >= r.wakeAt) {
        machine?._sample = -1;
        r
          ..wakeAt = 0
          ..revived = true
          ..hp = (r.maxHp + 1) ~/ 2
          ..fraction = 0
          ..slayer = null;
      }
      if (r.hp <= 0) continue;
      final age = tick - r.born;
      final herd = r.herd;
      if (herd == null) continue;
      if (age == 0) encountered.add(herd);
      switch (herd) {
        case Herd.slug:
          _slugs.add(r);
        case Herd.crab:
          if (r.iceBlock > 0) _crabs.add(r);
        case Herd.eater:
          _eaters.add(r);
        case Herd.chain:
          if (age != 0) continue;
          final other = _unpaired;
          if (other != null && other.hp > 0 && tick - other.born < 6 * hz) {
            other.partner = r;
            r.partner = other;
            r.secondLink = true;
            _unpaired = null;
          } else {
            _unpaired = r;
          }
        case Herd.spider:
          if (age % (8 * hz) != 4 * hz || towers.isEmpty) continue;
          final t = towers.reduce(
            (a, b) => (a.column - r.x).abs() <= (b.column - r.x).abs() ? a : b,
          );
          t.offline = max(t.offline, 2 * hz);
          t.webUntil = tick + 2 * hz;
        default:
          break;
      }
    }
  }

  bool _behind(Robot r, Robot front, double width, int length) =>
      front.hp > 0 &&
      (r.x - front.x).abs() < width &&
      r.y < front.y &&
      front.y - r.y <= length;

  double _herdSpeed(Robot r) {
    double pace = 1;
    if (r.herd == Herd.skater) {
      pace = (tick - r.born) % (3 * hz) < 2 * hz ? 0 : 3;
    }
    if (r.herd == Herd.lava) {
      if (r.slowed) {
        r.rolling = 0;
      } else {
        pace += min(1.5, r.rolling++ / (6 * hz));
      }
    }
    if (r.enraged) pace *= 1.5;
    if (r.herd != Herd.slug) {
      for (final slug in _slugs) {
        if (_behind(r, slug, .8, 5)) return pace * 1.35;
      }
    }
    return pace;
  }

  bool _interceptable(Tower? t) =>
      t != null &&
      t.type != TowerType.mortar &&
      t.type != TowerType.coil &&
      t.type != TowerType.jar;

  // Cua cũng có thể che một quái thường có giáp.
  bool _beforeArmor(Robot r, Tower? t) =>
      r.herd != null ||
      (_crabs.isNotEmpty &&
          _interceptable(t) &&
          _crabs.any((c) => c.iceBlock > 0 && _behind(r, c, .6, 4)));

  int _herdDamage(Robot r, int amount, Tower? t, ZoneMachine? device) {
    final h = r.herd;
    if (h != null) {
      if (t != null) amount = (amount * h.factor(t.type)).round();
      if ((h == Herd.lava || h == Herd.chain) && (r.slowed || r.frozen > 0)) {
        amount = amount * 17 ~/ 10;
      }
      if ((h == Herd.spider || h == Herd.ghost) && r.markTicks > 0) {
        amount = amount * 14 ~/ 10;
      }
    }
    if (_crabs.isNotEmpty && _interceptable(t)) {
      for (final crab in _crabs) {
        if (crab.iceBlock > 0 && _behind(r, crab, .6, 4)) {
          final block = min(crab.iceBlock, amount * 7 ~/ 10);
          crab.iceBlock -= block;
          amount -= block;
          break;
        }
      }
    }
    if (h == Herd.crab && r.iceBlock > 0) {
      final power = t?.type == TowerType.mortar ? 2 : 1;
      final block = min(r.iceBlock, amount * power);
      r.iceBlock -= block;
      amount -= (block + power - 1) ~/ power;
    }
    final other = r.partner;
    if (other != null && other.hp > 0) {
      final half = amount ~/ 2;
      _direct(other, half, t, device: device);
      amount -= half;
    }
    return amount;
  }

  // Nổ và phần chuyển qua xích đã tính xong hệ số, bỏ qua cả giáp và khiên.
  void _direct(
    Robot r,
    int amount,
    Tower? source, {
    bool blast = false,
    ZoneMachine? device,
  }) {
    final dealt = min(amount, r.hp * 1000 - r.fraction);
    source?.credit(dealt);
    if (device != null) device.damage += dealt;
    if (dealt > 0) _quietSince = null;
    r.fraction += dealt;
    r.hp -= r.fraction ~/ 1000;
    r.fraction %= 1000;
    if (r.hp == 0) {
      r.slayer = source?.type;
      _defeated(
        r,
        source,
        blast: blast,
        acid: device?.kind == MachineKind.acid,
      );
    }
  }

  void _onFallen(Robot r, {bool blast = false}) {
    r.deathSeen = true;
    final partner = r.partner;
    if (partner != null) {
      partner
        ..enraged = true
        ..partner = null;
      r.partner = null;
    }
    for (final eater in _eaters) {
      if (eater.hp <= 0 ||
          eater.meals >= 5 ||
          (r.x - eater.x).abs() > 2 ||
          (r.y - eater.y).abs() > 2) {
        continue;
      }
      final growth =
          (eater.originalHp * ++eater.meals / 5).round() +
          eater.originalHp -
          eater.maxHp;
      eater.hp += growth;
      eater.maxHp += growth;
    }
    if (!blast && r.herd == Herd.bomb) {
      for (final other in robots) {
        if (other.hp <= 0 || other is BossPart || other == r) continue;
        final dx = r.x - other.x, dy = r.y - other.y;
        if (dx * dx + dy * dy < 1.7) {
          _direct(other, r.maxHp * 400, null, blast: true);
        }
      }
    }
  }
}
