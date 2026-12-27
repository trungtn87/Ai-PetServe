part of 'game.dart';

enum MachineKind {
  press('Máy ép', 'Dập hàng 6–8, mất 60% máu.', 6, 8, .8),
  vent(
    'Van khí lạnh',
    'Đông cứng hàng 5–11 trong 4 giây, mất 15% máu.',
    5,
    11,
    4,
  ),
  acid(
    'Van axit',
    'Ngập hàng 8–10 trong 6 giây, mất 11% máu mỗi giây và 4 giáp.',
    8,
    10,
    6,
  ),
  chute(
    'Máng gang',
    'Đốt cột đông nhất từ hàng 3 trong 5 giây, mất 6% máu mỗi giây.',
    3,
    13,
    5,
  ),
  cocoon(
    'Kén nổ',
    'Từ hàng 3, hất lùi 2 ô ở cột 1–2 và 6–7, mất 5% máu.',
    3,
    13,
    .7,
  );

  const MachineKind(
    this.label,
    this.effect,
    this.first,
    this.last,
    this.seconds,
  );
  final String label, effect;
  final int first, last;
  final double seconds;
  bool get continuous => this == acid || this == chute;
  bool get hitsAir => this == vent || this == cocoon;
  String get guide => '$label · $effect Càng đông càng mạnh.';
  static MachineKind at(int level) => values[BossKind.zone(chapterOf(level))];
}

class ZoneMachine {
  ZoneMachine(this.game, this.kind);
  final Game game;
  final MachineKind kind;
  static const interval = 20 * hz;
  int charge = 0, uses = 0, damage = 0, freezeTicks = 0;
  int active = 0, duration = 0, _delay = 0, _power = 0;
  int get stored => charge ~/ interval;
  final shifts = <Robot, (double, double)>{};
  int _column = 1, _sample = -1, _strength = 0;
  final _targets = <Robot>[];
  final _scores = List<int>.filled(columns, 0);

  int get column {
    _scan();
    return _column;
  }

  int get strength {
    _scan();
    return _strength;
  }

  bool get ready => game.fighting && stored > 0 && _delay == 0 && strength > 0;

  bool _eligible(Robot r) =>
      r.hp > 0 &&
      !r.prone &&
      !r.submerged &&
      (kind.hitsAir || !r.airborne) &&
      r.row >= kind.first &&
      r.row <= kind.last;

  static bool _small(Robot r) =>
      r.type == RobotType.swarm || r.type == RobotType.larva;

  void _scan() {
    if (_sample == game.tick) return;
    _sample = game.tick;
    _targets.clear();
    _strength = 0;
    final pick = kind == MachineKind.chute && active == 0;
    if (pick) _scores.fillRange(0, columns, 0);
    for (final r in game.robots) {
      if (!_eligible(r)) continue;
      if (kind == MachineKind.cocoon && r.column > 2 && r.column < 6) continue;
      if (pick) {
        // Điểm nhân đôi để không làm tròn quái nhỏ ở mép hai cột.
        final score = r is BossPart
            ? 2
            : r.leader
            ? 8
            : _small(r)
            ? 1
            : r.type.hp >= 150
            ? 4
            : 2;
        for (int c = 1; c <= columns; c++) {
          if ((r.x - c).abs() <= .60000001) _scores[c - 1] += score;
        }
      }
      _targets.add(r);
    }
    if (kind == MachineKind.chute) {
      if (pick) _column = _scores.indexOf(_scores.reduce(max)) + 1;
      _targets.removeWhere((r) => (r.x - _column).abs() > .60000001);
    }
    for (final r in _targets) {
      _strength += r is BossPart
          ? (r.core ? 100 : 0)
          : r.leader
          ? 50
          : _small(r)
          ? 5
          : 10;
    }
    _strength = min(150, _strength);
  }

  void decide() {
    if (!ready) return;
    final urgent =
        stored == 3 ||
        game.wave == game.scenario.waves.length ||
        game.robots.any((r) => r.remaining < 3 * units);
    final last =
        game._next == game._pending.length &&
        _targets.length + 1 >= game.robots.length;
    if (urgent && (strength >= 60 || last)) game.issue(Order.machine);
  }

  bool _run() {
    if (!ready) return false;
    charge -= interval;
    uses++;
    _power = strength;
    duration = active =
        (kind.seconds * hz * (kind == MachineKind.vent ? _power / 100 : 1))
            .round();
    _delay = kind.continuous ? active : hz;
    shifts.clear();
    if (!kind.continuous) _hit();
    return true;
  }

  double displayColumn = 4;
  void _step() {
    if (game.effects && kind == MachineKind.chute) {
      displayColumn +=
          (column - displayColumn) * (game.progress.reduced ? 1 : .32);
    }
    if (charge < interval * 3) charge++;
    if (_delay > 0) _delay--;
    if (active == 0) return;
    if (kind.continuous) {
      _scan();
      _hit();
    }
    if (--active == 0) shifts.clear();
  }

  void _hit() {
    for (final r in _targets) {
      if (r.hp <= 0 || (r is BossPart && kind.hitsAir)) continue;
      final rate = switch (kind) {
        MachineKind.press => .60,
        MachineKind.vent => .15,
        MachineKind.acid => .11 / hz,
        MachineKind.chute => .06 / hz,
        MachineKind.cocoon => .05,
      };
      final scale = r is BossPart
          ? 2 / 60
          : r.leader
          ? .25
          : 1.0;
      final amount = (r.maxHp * 10 * _power * scale * rate).round();
      if (kind == MachineKind.acid) r.cracked = max(4, r.cracked);
      game._apply(r, amount, null, transferred: true, source: this);
      if (r.hp <= 0) continue;
      if (kind == MachineKind.vent) {
        final hold = r.leader ? (duration / 2).round() : duration;
        freezeTicks += max(0, hold - r.frozen);
        r.frozen = max(r.frozen, hold);
      }
      if (kind == MachineKind.cocoon &&
          r.type != RobotType.worm &&
          r.type != RobotType.nest) {
        final back =
            (units *
                _power *
                (r.leader || r.type == RobotType.heavy ? 1 : 2)) ~/
            100;
        if (game.effects && !game.progress.reduced) shifts[r] = (r.x, r.y);
        if (r.path != null) {
          r.follow(max(0, r.travel - back));
        } else {
          r.distance = max(0, r.distance - back);
          if (r.landing != null) r.glide();
        }
      }
    }
  }
}
