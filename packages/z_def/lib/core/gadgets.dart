part of 'game.dart';

/// Bình độc nằm chờ trên đường. Hàng tính như [Robot.y].
class Jar {
  Jar(this.source, this.column, this.y, this.born);
  final Tower source;
  final int column, born;
  final double y;
  int get row => y.floor() + 1;
}

enum DogState { run, bite, back }

/// Chó máy chạy ra cắn rồi về chuồng. Tọa độ cùng thang với [Robot.x] và
/// [Robot.y].
class Dog {
  Dog(this.home, this.prey) : x = home.column.toDouble(), y = kennelY(home);
  final Tower home;
  Robot prey;
  double x, y;
  DogState state = DogState.run;

  /// Nhịp cắn còn lại của lượt này.
  int left = 0;

  /// Bùng sức: lượt này cắn mạnh gấp đôi.
  bool fierce = false;
  final held = <Robot>[];
  static double kennelY(Tower t) => slotRow(t.slot) - 1.5;
}

/// Luật của ba tháp giai đoạn 17: Tháp mắt thần, Máy thả bình độc, Chuồng chó
/// máy.
extension Gadgets on Game {
  void _mark(Tower t, Robot r, int power, int ticks) {
    if (r.hp <= 0) return;
    // Hai tháp soi cùng một con thì chỉ tính mức cao hơn.
    if (r.markTicks > 0 && r.marker != t && r.mark > power) return;
    r.mark = power;
    r.markTicks = max(ticks, r.marker == t ? r.markTicks : 0);
    r.marker = t;
    r.gap = t.module == Module.gap ? const [0, 3, 5, 8][t.rank] : 0;
  }

  bool _watch(Tower t) {
    // Tháp thứ hai soi con khác để không phí.
    final target =
        t.target(robots.where((r) => r.markTicks < 3 || r.marker == t)) ??
        t.target(robots);
    if (target == null) return false;
    if (t.gift != null) _releaseGift(t, target);
    _stare(t, target);
    if (t.battleLevel == 3) {
      final second = t.target(
        robots.where((r) => r != target && r.markTicks < 3),
      );
      if (second != null) _stare(t, second);
    }
    return true;
  }

  void _stare(Tower t, Robot r) {
    _trace(t, r);
    // Soi giữ tới lượt nhìn sau.
    final ticks = t.period + 2;
    _mark(t, r, t.sight, ticks);
    if (t.apex == Apex.halo) {
      for (final other in robots) {
        if (other != r &&
            other.hp > 0 &&
            !other.submerged &&
            _near(other, r, 1)) {
          _mark(t, other, t.sight ~/ 2, ticks);
        }
      }
    }
    if (t.fusion == Fusion.stormEye) {
      _thunder(t, r);
    } else {
      _hit(r, t.type.damage * t.factor, t);
    }
  }

  Iterable<Jar> waiting(Tower t) => jars.where((j) => j.source == t);

  bool _steps(Robot r) =>
      r.hp > 0 &&
      !r.airborne &&
      !r.submerged &&
      r.type != RobotType.nest &&
      (r is! BossPart || r.core);

  /// Chỗ quái sắp giẫm tới, chừng một ô rưỡi phía trước.
  ({int column, double y}) _ahead(Robot r) {
    if (r.path case final cells?) {
      final i = min(cells.length - 1, (r.travel + units * 3 ~/ 2) ~/ units);
      return (column: cells[i].column, y: cells[i].row - .5);
    }
    return (
      column: r.column,
      y: min(end.toDouble(), r.distance + units * 1.5) / units,
    );
  }

  bool _taken(int column, double y) =>
      jars.any((j) => j.column == column && (j.y - y).abs() < 1);

  bool _lay(Tower t) {
    final r = t.target(
      robots.where((r) {
        if (!_steps(r)) return false;
        final spot = _ahead(r);
        return !_taken(spot.column, spot.y);
      }),
    );
    final spot = r == null ? _guard(t) : _ahead(r);
    if (spot == null) return false;
    jars.add(Jar(t, spot.column, spot.y, tick));
    return true;
  }

  /// Chưa có quái trong tầm thì đặt sẵn trên đường, gần tháp trước.
  ({int column, double y})? _guard(Tower t) {
    final spots = <({int column, double y})>[
      if (scenario.lanes case final map?)
        for (final lane in map.lanes)
          for (final c in lane) (column: c.column, y: c.row - .5)
      else
        for (var c = 1; c <= columns; c++)
          for (var row = t.top; row <= t.bottom; row++)
            if (!layout.rock(c, row)) (column: c, y: row - .5),
    ];
    final middle = (t.top + t.bottom) / 2;
    ({int column, double y})? best;
    var least = double.infinity;
    for (final s in spots) {
      final row = s.y + .5;
      if (s.column < t.left ||
          s.column > t.right ||
          row < t.top ||
          row > t.bottom ||
          _taken(s.column, s.y)) {
        continue;
      }
      final d = (s.column - t.column).abs() * 1.5 + (row - middle).abs();
      if (d < least) {
        least = d;
        best = s;
      }
    }
    return best;
  }

  bool _drop(Tower t) {
    var room = t.stock - waiting(t).length;
    if (room <= 0) return false;
    var laid = false;
    for (var i = 0; i < (t.battleLevel == 3 ? 2 : 1) && room > 0; i++) {
      if (!_lay(t)) break;
      laid = true;
      room--;
    }
    if (laid) t.firedAt = tick;
    return laid;
  }

  /// Bùng sức: thả ngay ba bình trước mũi quái, quá số để dành cũng được.
  void _scatter(Tower t) {
    for (var i = 0; i < 3; i++) {
      _lay(t);
    }
    t.firedAt = tick;
  }

  /// Nhịp cho bình chạm đất rồi mới nổ được.
  static const fuse = 8;

  void _trip() {
    final hit = <Jar>[
      for (final j in jars)
        if (tick - j.born >= fuse &&
            robots.any(
              (r) =>
                  _steps(r) &&
                  (!j.source.isGift || r.visibleTo(j.source.type)) &&
                  (r.x - j.column).abs() <= .6 &&
                  (r.y - j.y).abs() <= .5,
            ))
          j,
    ];
    if (hit.isEmpty) return;
    jars.removeWhere(hit.contains);
    for (final j in hit) {
      _shatter(j);
    }
  }

  double blast(Tower t) =>
      (1.2 + (t.module == Module.wideBlast ? .2 * t.rank : 0)) *
      (t.has(Trait.splash) ? 1.08 : 1);

  void _shatter(Jar j) {
    final t = j.source, reach = blast(t);
    if (effects) {
      if (shots.length >= 48) shots.removeAt(0);
      shots.add((
        fusion: t.fusion,
        intensity: 1,
        tick: tick,
        from: t.slot,
        radius: reach,
        column: j.column,
        x: j.column.toDouble(),
        y: j.y,
        type: t.type,
      ));
    }
    if (t.gift != null) {
      final r = robots
          .where(
            (r) =>
                _steps(r) &&
                (r.x - j.column).abs() <= .6 &&
                (r.y - j.y).abs() <= .5,
          )
          .firstOrNull;
      if (r != null) _releaseGift(t, r, jar: j);
    }
    if (t.fusion == Fusion.fireMine) {
      for (var c = max(1, j.column - 1); c <= min(columns, j.column + 1); c++) {
        for (var row = max(1, j.row - 1); row <= min(13, j.row + 1); row++) {
          _fires[(c, row)] = (source: t, until: tick + 3 * hz);
        }
      }
    }
    for (final r in robots) {
      if (r.hp <= 0 ||
          r.airborne ||
          r.submerged ||
          t.isGift && !r.visibleTo(t.type)) {
        continue;
      }
      final dx = r.column - j.column, dy = r.y - j.y;
      if (dx * dx + dy * dy > reach * reach) continue;
      _hit(r, t.type.damage * t.factor, t);
      if (r.hp <= 0) continue;
      _poison(r, t, t.apex == Apex.dense ? 5 : 2);
      if (t.module == Module.glue) {
        r.smokeTicks = 3 * hz;
        r.smoke = 10 + 10 * t.rank;
        r.slowed = true;
      }
    }
  }

  static const _stride = 6 / hz, _bite = hz ~/ 2;

  bool _launchDog(Tower t, {bool fierce = false}) {
    final target = t.target(robots.where(_steps));
    if (target == null) return false;
    dogs.add(Dog(t, target)..fierce = fierce);
    if (t.fusion == Fusion.venomPack) {
      // Con thứ hai đi mồi khác, không có thì cùng mồi.
      final other = t.target(robots.where((r) => _steps(r) && r != target));
      dogs.add(Dog(t, other ?? target)..fierce = fierce);
    }
    t.firedAt = tick;
    return true;
  }

  bool _run(Tower t) => !dogs.any((d) => d.home == t) && _launchDog(t);

  /// Bùng sức: chó đang ngoài thì cắn mạnh lên, đang sạc thì ra ngay.
  void _unleash(Tower t) {
    final out = dogs
        .where((d) => d.home == t && d.state != DogState.back)
        .toList();
    if (out.isNotEmpty) {
      for (final d in out) {
        d.fierce = true;
      }
      return;
    }
    dogs.removeWhere((d) => d.home == t);
    _launchDog(t, fierce: true);
  }

  /// Hết đợt thì chó về chuồng, đợt sau đã sạc đầy.
  void _kennel() {
    for (final d in dogs) {
      d.home.reload = 0;
    }
    dogs.clear();
  }

  /// Bán tháp thì thu cả bình và chó của nó.
  void _scrap(Tower t) {
    jars.removeWhere((j) => j.source == t);
    dogs.removeWhere((d) => d.home == t);
    _giftFires.removeWhere((_, f) => f.source == t);
  }

  void _hunt() {
    dogs.removeWhere((d) {
      switch (d.state) {
        case DogState.run:
          if (!_steps(d.prey) || !d.prey.visibleTo(d.home.type)) {
            final next = d.home.target(robots.where(_steps));
            if (next == null) {
              d.state = DogState.back;
              break;
            }
            d.prey = next;
          }
          if (_go(d, d.prey.x, d.prey.y, .5)) {
            d.state = DogState.bite;
            d.left = (d.home.gripSeconds * hz).round();
            _grab(d);
          }
        case DogState.bite:
          d.held.removeWhere(
            (r) => !_steps(r) || d.home.isGift && !r.visibleTo(d.home.type),
          );
          if (d.held.isEmpty) _grab(d);
          if (d.held.isEmpty || --d.left <= 0) {
            d.held.clear();
            d.state = DogState.back;
            break;
          }
          if (d.left % _bite == 0) _chew(d);
        case DogState.back:
          if (_go(d, d.home.column.toDouble(), Dog.kennelY(d.home), .1)) {
            // Về tới nơi mới bắt đầu sạc.
            d.home.reload = d.home.nextReload();
            return true;
          }
      }
      for (final r in d.held) {
        // Trùm quá to nên chỉ bị cắn, không bị giữ.
        if (r is! BossPart) r.bound = max(r.bound, 2);
      }
      return false;
    });
  }

  /// Chạy một nhịp về phía ([x], [y]). Trả về true khi đã tới.
  bool _go(Dog d, double x, double y, double near) {
    final dx = x - d.x, dy = y - d.y, far = sqrt(dx * dx + dy * dy);
    if (far <= near + _stride) {
      if (near < .2) {
        d.x = x;
        d.y = y;
      }
      return true;
    }
    d.x += dx / far * _stride;
    d.y += dy / far * _stride;
    return false;
  }

  void _grab(Dog d) {
    double away(Robot r) =>
        (r.x - d.x) * (r.x - d.x) + (r.y - d.y) * (r.y - d.y);
    // Hai chó cùng chuồng không tranh nhau một con.
    final taken = {
      for (final o in dogs)
        if (o != d && o.home == d.home) ...o.held,
    };
    final around =
        robots
            .where(
              (r) =>
                  _steps(r) &&
                  r.visibleTo(d.home.type) &&
                  away(r) <= 1.7 &&
                  !taken.contains(r),
            )
            .toList()
          ..sort((a, b) {
            final n = away(a).compareTo(away(b));
            return n != 0 ? n : a.id.compareTo(b.id);
          });
    d.held.addAll(around.take(d.home.jaws));
  }

  void _chew(Dog d) {
    final t = d.home;
    if (t.gift != null) _releaseGift(t, d.held.first);
    for (final r in d.held) {
      if (r.hp <= 0) continue;
      _hit(r, t.type.damage * t.factor * (d.fierce ? 2 : 1), t);
      if (t.fusion == Fusion.venomPack) _poison(r, t);
      if (t.module == Module.fangs && r.hp > 0) {
        r.burning = t;
        r.burnRank = t.rank;
        if (r.burnTicks == 0) r.burnClock = 0;
        r.burnTicks = 4 * hz;
      }
    }
    if (effects) _trace(t, d.held.first);
  }
}
