part of 'game.dart';

class SporeCloud {
  SporeCloud(this.source, this.column, this.y, this.born);
  final Tower source;
  final int column, born;
  double y;
}

extension GardenBattle on Game {
  int get _nestCount =>
      robots.where((r) => r.type == RobotType.nest && r.hp > 0).length;

  void _enter(Robot r) {
    if (r.type == RobotType.nest) {
      if (_nestCount >= 2) return;
      var row = 6 + _gardenRng.nextInt(5);
      // Ổ trứng không rơi vào rãnh hay khối thép.
      if (layout.moatRow(row)) row = row == 7 ? 6 : 9;
      r.distance = (row - 1) * units;
      if (layout.rock(r.column, row)) r.column = _freeColumn(r, row);
    }
    robots.add(r);
    if (r.type != RobotType.worm) return;
    final total = r.maxHp;
    r.hp = r.maxHp = total ~/ 5 + total % 5;
    var previous = r;
    for (int i = 1; i < 5; i++) {
      final segment = Robot(
        _robotId++,
        RobotType.worm,
        r.column,
        born: tick,
        health: total ~/ 5,
        mutation: r.mutation,
        step: r.step,
      )..ahead = previous;
      robots.add(segment);
      previous = segment;
    }
  }

  void _age(Robot r) {
    r.age++;
    if (scenario.weather == Weather.wind &&
        r.airborne &&
        r.age % (5 * hz) == 0 &&
        _windRng.nextInt(10) < 3) {
      r.column += r.column == 1
          ? 1
          : r.column == columns
          ? -1
          : _windRng.nextInt(2) * 2 - 1;
    }
    switch (r.type) {
      case RobotType.nest:
        if (r.age % (6 * hz) != 0) return;
        for (int i = 0; i < 3; i++) {
          _reinforcements.add(
            Robot(
              _robotId++,
              RobotType.larva,
              r.column,
              born: tick + 1,
              summoned: true,
              hpPercent: scenario.robotHp,
            )..distance = r.distance,
          );
        }
      case RobotType.larva:
        if (r.age != 8 * hz) return;
        r.type = _gardenRng.nextInt(10) < 7
            ? RobotType.soldier
            : RobotType.heavy;
        final hp = (r.type.hp * scenario.robotHp / 100).round();
        r.hp = max(1, (hp * r.hp / r.maxHp).round());
        r.maxHp = hp;
      case RobotType.moth:
        if (r.age % (4 * hz) != 0) return;
        r.pollenAt = tick;
        for (final t in towers) {
          final dx = t.column - r.column, dy = slotRow(t.slot) - 1 - r.y;
          if (dx * dx + dy * dy <= 4) t.pollen = 3 * hz;
        }
      default:
        break;
    }
  }

  void _poison(Robot r, Tower t, [int layers = 1]) {
    if (r.hp <= 0 || r.submerged) return;
    if (r.poisonTicks == 0) r.poisonClock = 0;
    r.poisonTicks = 4 * hz;
    // Giữ nguồn mỗi lớp để chia đúng sát thương, kháng và thông thạo.
    for (var i = 0; i < layers; i++) {
      if (r.poison.length == 5) r.poison.removeAt(0);
      r.poison.add(t);
    }
  }

  void _poisonTick(Robot r) {
    if (++r.poisonClock == hz) {
      r.poisonClock = 0;
      for (final t in r.poison) {
        _hit(r, TowerType.spore.damage * t.factor, t, true);
        if (r.hp <= 0) return;
      }
    }
    if (--r.poisonTicks == 0) r.poison.clear();
  }

  void _spreadPoison(Robot dead) {
    final source = dead.poison.last;
    final radius = source.apex == Apex.colony ? 2.0 : 1.0;
    var best = radius * radius;
    Robot? next;
    for (final r in robots) {
      if (r.hp <= 0 || r.submerged) continue;
      final dx = r.column - dead.column, dy = r.y - dead.y;
      final d = dx * dx + dy * dy;
      if (d < best || next == null && d == best) {
        best = d;
        next = r;
      }
    }
    if (next != null) _poison(next, source, 2);
  }

  void _mud() {
    // Axit chỉ tác dụng trong vùng, không ghi đè thời gian Khói mù hoặc Bão lạnh.
    for (final r in robots) {
      r.mud = 0;
    }
    for (final t in towers) {
      if (t.type != TowerType.swamp || t.offline > 0) continue;
      for (final r in robots) {
        if (r.hp <= 0 || !t.covers(r)) continue;
        if (r.type == RobotType.digger) r.surfaced = true;
        r.mud = max(r.mud, t.mudStrength);
        t.slowTicks++;
      }
    }
  }

  void _gardenAttack(Tower t, Robot target) {
    _trace(t, target);
    if (t.type == TowerType.vine) {
      // Trùm bị trói 22,5 nhịp, làm tròn thành 23.
      final duration = t.bindSeconds * hz * (target is BossPart ? .5 : 1);
      target.bound = max(target.bound, duration.round());
      _hit(target, t.type.damage * t.factor, t);
    } else if (t.fusion == Fusion.toxicCloud) {
      final cloud = SporeCloud(t, target.column, target.y, tick);
      clouds.add(cloud);
      _cloudPulse(cloud);
    } else {
      for (final r in robots) {
        if (r.hp <= 0 || !t.covers(r)) continue;
        if (t.type == TowerType.spore) {
          if (r.column == target.column) _poison(r, t);
        } else {
          // Có thể vừa bước vào axit trong nhịp di chuyển này.
          if (r.type == RobotType.digger) r.surfaced = true;
          r.slowed = true;
          if (t.fusion == Fusion.toxicSwamp) _poison(r, t);
          _hit(r, t.type.damage * t.factor, t);
        }
      }
    }
  }

  void _cloudPulse(SporeCloud cloud) {
    for (final r in robots) {
      if (r.column == cloud.column && (r.y - cloud.y).abs() <= 1.5) {
        _poison(r, cloud.source, 2);
      }
    }
  }

  void _drift() {
    clouds.removeWhere((c) => tick - c.born >= 4 * hz);
    for (final cloud in clouds) {
      cloud.y = max(0, cloud.y - 1 / hz);
      if ((tick - cloud.born) % hz == 0) _cloudPulse(cloud);
    }
  }

  /// Quái đi đất gặp khối thép thì rẽ sang cột trống gần nhất.
  void _steer(Robot r) {
    if (r is BossPart || r.airborne || r.submerged) return;
    if (r.type == RobotType.nest) return;
    if (!layout.rock(r.column, r.row)) return;
    final next = _freeColumn(r, r.row);
    if (next == r.column) return;
    r.shiftFrom = r.column;
    r.shiftTick = tick;
    r.column = next;
  }

  int _freeColumn(Robot r, int row) {
    // Đốt Giun khổng lồ đi theo đường của đốt trước.
    if (r.ahead case final a? when !layout.rock(a.column, row)) {
      return a.column;
    }
    if (layout.push case final step?) {
      var c = r.column;
      while (c >= 1 && c <= columns && layout.rock(c, row)) {
        c += step;
      }
      if (c >= 1 && c <= columns) return c;
    }
    for (var d = 1; d < columns; d++) {
      final options = [
        for (final c in [r.column - d, r.column + d])
          if (c >= 1 && c <= columns && !layout.rock(c, row)) c,
      ];
      if (options.isEmpty) continue;
      return options.length == 1
          ? options.single
          : options[_mapRng.nextInt(options.length)];
    }
    return r.column;
  }
}
