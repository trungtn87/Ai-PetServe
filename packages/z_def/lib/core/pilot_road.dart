part of 'pilot.dart';

/// Một ván gồm bốn cảnh, mỗi cảnh 28 giây: 22 giây đánh rồi 6 giây thở.
const sceneSeconds = 28, _busy = 22;

enum Scene {
  flood('Bầy tràn'),
  convoy('Đoàn xe'),
  canyon('Hẻm thép'),
  raid('Không kích'),
  thief('Kẻ trộm'),
  wall('Tường khiên'),
  rocks('Mưa đá'),
  chief('Đầu đàn');

  const Scene(this.label);
  final String label;

  static Scene? of(FloorRule rule) => switch (rule) {
    FloorRule.swarm => flood,
    FloorRule.air => raid,
    FloorRule.armor => wall,
    FloorRule.hail => rocks,
    FloorRule.elite => chief,
    _ => null,
  };

  static List<Scene> pick(FloorRule rule, SeededRng rng) {
    final all = [...values];
    rng.shuffle(all);
    final must = of(rule);
    final four = all.take(4).toList();
    if (must != null && !four.contains(must)) four[rng.nextInt(4)] = must;
    return four;
  }
}

extension Road on PilotRun {
  int get act => rank == null
      ? math.min(3, tick ~/ (sceneSeconds * pilotHz))
      : math.min(3, felled);
  Scene get scene => script[act];

  /// Nhịp thứ mấy trong cảnh, tính từ [from] giây rồi cứ [gap] giây một lần.
  bool _beat(double gap, double from) {
    final t = tick % (sceneSeconds * pilotHz) - (from * pilotHz).round();
    return t >= 0 && t % (gap * pilotHz).round() == 0;
  }

  void _road() {
    final t = tick % (sceneSeconds * pilotHz);
    // Đứng ì một chỗ quá lâu thì có khối thép nặng rơi đúng cột đó.
    if ((x - _spot).abs() > .9) {
      _spot = x;
      _since = tick;
    } else if (tick - _since >= 7 * pilotHz) {
      _since = tick;
      prey.add(PreyUnit(_id++, Prey.block, x, _entry, 1, elite: true));
    }
    if (t >= _busy * pilotHz) return;
    if (rank != null
        ? _beat(6, 2) && t < 10 * pilotHz
        : rule == FloorRule.gates
        ? _beat(6, 4)
        : _beat(9, 6)) {
      _offer();
    }
    if (_beat(100, 1)) _prop(Prey.crate, _column(), gift: _loot());
    if (_beat(8, 2)) _prop(Prey.drum, _column());
    if (rule == FloorRule.hail && scene != Scene.rocks && _beat(8, 5)) {
      _rock(_rng.nextInt(3));
    }
    if (_beat(2.4, .5)) _squad(act);
    switch (scene) {
      case Scene.flood when _beat(2.2, 1):
        final c = _column();
        for (var i = 0; i < 12; i++) {
          _spawn(
            Prey.swarm,
            c + (_rng.nextDouble() - .5) * 3,
            _rng.nextDouble() * 2,
          );
        }
      case Scene.convoy when _beat(7, 1):
        final c = const [1.3, 3.5, 5.7][_rng.nextInt(3)];
        for (var i = 0; i < 4; i++) {
          _spawn(i == 1 && act > 1 ? Prey.heavy : Prey.breaker, c, i * 1.7);
          _prop(Prey.drum, c, behind: i * 1.7 + .85);
        }
      case Scene.canyon when _beat(5, 1):
        // Khe không bao giờ trùng cột máy đang đứng.
        final mine = (x / (pilotWidth / 3)).floor().clamp(0, 2);
        final gap = (mine + 1 + _rng.nextInt(2)) % 3;
        for (var i = 0; i < 3; i++) {
          if (i != gap) _prop(Prey.block, 1.2 + i * 2.3);
        }
        for (var i = 0; i < 4; i++) {
          _spawn(
            Prey.runner,
            1.2 + gap * 2.3 + _rng.nextDouble() - .5,
            1.5 + i * .8,
          );
        }
      case Scene.raid when _beat(3.2, .6):
        for (var i = 0; i < 5; i++) {
          _spawn(Prey.flying, .9 + i * 1.3, (i - 2).abs() * .5);
        }
        if (_beat(6.4, .6)) {
          _spawn(Prey.moth, 1.4, 1.5);
          _spawn(Prey.moth, 5.6, 2);
        }
      case Scene.thief:
        if (_beat(100, 1)) _prop(Prey.thief, 3.5, gift: _loot());
        if (_beat(4, 2)) {
          for (var i = 0; i < 4; i++) {
            _spawn(Prey.soldier, 1 + i * 1.6);
          }
        }
      case Scene.wall when _beat(6, 1):
        final weak = _rng.nextInt(4);
        for (var i = 0; i < 4; i++) {
          _spawn(i == weak ? Prey.soldier : Prey.shielder, 1 + i * 1.65);
        }
      case Scene.rocks:
        if (_beat(3, 1)) {
          // Luôn chừa ít nhất một cột trong ba.
          final free = _rng.nextInt(3);
          _rock((free + 1) % 3);
          if (act > 1) _rock((free + 2) % 3);
        }
        if (_beat(4, 2)) {
          for (var i = 0; i < 3; i++) {
            _spawn(Prey.runner, _column(), i * .8);
          }
        }
      case Scene.chief when _beat(100, 1):
        prey.add(
          PreyUnit(
            _id++,
            Prey.heavy,
            pilotWidth / 2,
            _entry,
            _health(Prey.heavy) * (1.6 + .6 * act),
            elite: true,
          ),
        );
      default:
        break;
    }
  }

  void _squad(int act) {
    final themed = rule.theme(seconds);
    final pool = themed.isNotEmpty && _rng.nextInt(10) < 4
        ? themed
        : switch (act) {
            0 => const [Prey.swarm, Prey.soldier],
            1 => const [Prey.soldier, Prey.runner, Prey.flying],
            _ => const [Prey.soldier, Prey.shielder, Prey.breaker, Prey.moth],
          };
    final kind = pool[_rng.nextInt(pool.length)], c = _column();
    final n = switch (kind) {
      Prey.swarm => 8,
      Prey.soldier || Prey.runner || Prey.flying => 3,
      _ => 1,
    };
    for (var i = 0; i < n; i++) {
      _spawn(
        kind,
        kind == Prey.swarm
            ? c + (_rng.nextDouble() - .5) * 2
            : c + (i - 1) * 1.1,
        i * .35,
      );
    }
  }

  void _prop(Prey kind, double x, {double behind = 0, MechGift? gift}) =>
      prey.add(
        PreyUnit(
          _id++,
          kind,
          x.clamp(.8, pilotWidth - .8),
          _entry - behind,
          _health(kind),
          gift: gift,
        ),
      );

  void _rock(int column) => hazards.add(
    Hazard(
      BossKind.giant,
      const [1.2, 3.5, 5.8][column],
      1.5,
      shown: tick,
      from: tick + 78,
      to: tick + 94,
      rock: true,
    ),
  );

  /// Kẻ trộm lượn ngang ở nửa trên, hết giờ thì chuồn.
  double _flee(PreyUnit e) {
    e.x = pilotWidth / 2 + math.sin((tick + e.id * 40) / 50) * 2.6;
    if (tick % (sceneSeconds * pilotHz) == 21 * pilotHz) e.hp = 0;
    return e.y < 4.5 ? 1.3 : 0;
  }

  /// Đồ vỡ: thùng nổ lan, hộp và kẻ trộm trả món, bộ phận trùm rơi món.
  void _broke(PreyUnit e) {
    switch (e.kind) {
      case Prey.drum:
        _spark(SparkKind.blast, e.x, e.y, radius: 1.9);
        for (final q in [...prey]) {
          final dx = q.x - e.x, dy = q.y - e.y;
          if (q.hp <= 0 || dx * dx + dy * dy >= 1.9 * 1.9) continue;
          _hit(q, e.maxHp * 2.6);
        }
      case Prey.crate || Prey.thief || Prey.pod:
        boxes++;
        _spark(SparkKind.blast, e.x, e.y);
        _take(e.gift ?? _loot(), e.x, e.y);
      default:
        _spark(SparkKind.splat, e.x, e.y, radius: e.radius);
    }
  }

  /// Đứng thẳng cửa thì cửa hút 70% hỏa lực chính để lên bậc.
  double _charge() {
    for (final g in gates) {
      if (g.taken != null || g.y < .3) continue;
      for (var i = 0; i < 2; i++) {
        if ((x - GiftGate.door[i]).abs() > .9 || g.full(i)) continue;
        g.load[i]++;
        return .3;
      }
    }
    return 1;
  }

  void _guard(PreyUnit e) {
    if (!armed && e.y > 1.5) {
      armed = true;
      for (final side in const [-1.0, 1.0]) {
        prey.add(PreyUnit(_id++, Prey.pod, side, e.y, e.maxHp * .25));
      }
    }
    for (final q in prey) {
      if (q.kind != Prey.pod) continue;
      q.x = (e.x + q.lane * 1.9).clamp(.7, pilotWidth - .7);
      q.y = e.y + .4;
    }
    if (raging || e.hp > e.maxHp * rageAt) return;
    raging = true;
    _spark(SparkKind.roar, e.x, e.y);
  }

  void _lay(PreyUnit e) {
    for (final c in const [1.3, 3.5, 5.7]) {
      prey.add(PreyUnit(_id++, Prey.egg, c, 6.5, _health(Prey.egg)));
    }
  }

  void _hatch(PreyUnit e) {
    if (++e.age < 3.5 * pilotHz) return;
    e.hp = 0;
    for (var i = 0; i < 5; i++) {
      prey.add(
        PreyUnit(
          _id++,
          Prey.swarm,
          (e.x + (i - 2) * .4).clamp(.6, pilotWidth - .6),
          e.y + (i % 2) * .4,
          _health(Prey.swarm),
        ),
      );
    }
  }
}
