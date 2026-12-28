part of 'game.dart';

enum ZoneMachine {
  press('Máy ép', 'Dập hàng 6–8, mất 60% máu.', 6, 8, 60),
  vent(
    'Van khí lạnh',
    'Đóng băng hàng 5–11 trong 4 giây, mất 15% máu.',
    5,
    11,
    15,
  ),
  acid(
    'Van axit',
    'Ngập hàng 8–10 trong 6 giây, mất 8% máu mỗi giây và 4 giáp.',
    8,
    10,
    8,
    6,
  ),
  chute(
    'Máng gang',
    'Đốt cột đông nhất từ hàng 3–13 trong 5 giây, mất 5% máu mỗi giây.',
    3,
    13,
    5,
    5,
  ),
  cocoon(
    'Kén nổ',
    'Hất lùi 2 ô ở hai cột mỗi bên từ hàng 3–13, mất 5% máu.',
    3,
    13,
    5,
  );

  const ZoneMachine(
    this.label,
    this.rule,
    this.top,
    this.bottom,
    this.percent, [
    this.seconds = 0,
  ]);
  final String label, rule;
  final int top, bottom, percent, seconds;
  String get hint => '$label · $rule Càng đông càng mạnh.';
  static ZoneMachine? at(int chapter) =>
      chapter < 6 ? null : values[BossKind.zone(chapter)];
}

class MachineState {
  MachineState(this.game, this.kind);
  final Game game;
  final ZoneMachine kind;
  static const recharge = 20 * hz;
  int get rechargeTicks =>
      game.doctrines.contains(Doctrine.mechanic) ? 14 * hz : recharge;
  int charges = 0, chargeTicks = 0, runs = 0, dealt = 0, freezeTicks = 0;
  int elapsed = 0, duration = 0, lockedPower = 0;
  bool get running => elapsed < duration;
  bool get ready =>
      game.fighting &&
      charges > 0 &&
      (kind.seconds > 0 ? !running : runs == 0 || elapsed >= hz) &&
      power > 0;

  // Một ảnh chụp cho lệnh, nút và sân. Hủy khi có lệnh hạ quái giữa hai nhịp.
  final _targets = <Robot>[];
  int _tick = -1, _power = 0, _column = 1;
  int get power {
    _scan();
    return _power;
  }

  int get column {
    _scan();
    return _column;
  }

  final _scores = List.filled(columns + 1, 0);
  final slides = <Robot, ({double x, double y})>{};

  bool _eligible(Robot r) =>
      r.hp > 0 &&
      !r.prone &&
      !r.submerged &&
      r.row >= kind.top &&
      r.row <= kind.bottom &&
      (!r.airborne || kind == ZoneMachine.vent || kind == ZoneMachine.cocoon);

  static bool _small(Robot r) =>
      r.type == RobotType.swarm || r.type == RobotType.larva;
  void _scan() {
    if (_tick == game.tick) return;
    _tick = game.tick;
    _targets.clear();
    _power = 0;
    if (kind == ZoneMachine.chute && !running) {
      _scores.fillRange(0, _scores.length, 0);
      for (final r in game.robots) {
        if (!_eligible(r)) continue;
        // Nửa điểm là đơn vị nhỏ nhất. Ở khúc cua có thể chạm hai cột.
        final weight = r is BossPart
            ? 2
            : r.leader
            ? 8
            : _small(r)
            ? 1
            : r.type.hp >= 150
            ? 4
            : 2;
        for (
          int c = max(1, (r.x - .6).ceil());
          c <= min(columns, (r.x + .6).floor());
          c++
        ) {
          _scores[c] += weight;
        }
      }
      _column = 1;
      for (int c = 2; c <= columns; c++) {
        if (_scores[c] > _scores[_column]) _column = c;
      }
    }
    for (final r in game.robots) {
      if (!_eligible(r)) continue;
      if (kind == ZoneMachine.chute && (r.x - _column).abs() > .600000001) {
        continue;
      }
      if (kind == ZoneMachine.cocoon && r.column > 2 && r.column < 6) continue;
      _targets.add(r);
      _power += r is BossPart
          ? (r.core ? 100 : 0)
          : r.leader
          ? 50
          : _small(r)
          ? 5
          : 10;
    }
    _power = min(150, _power);
  }

  bool _activate() {
    if (!ready) return false;
    charges--;
    runs++;
    lockedPower = power;
    elapsed = 0;
    duration = switch (kind) {
      ZoneMachine.press || ZoneMachine.cocoon => 21,
      ZoneMachine.vent => 4 * hz * lockedPower ~/ 100,
      _ => kind.seconds * hz,
    };
    if (kind.seconds == 0) _pulse();
    return true;
  }

  void _step() {
    // Quái có thể vừa vào sân hoặc mọc lại sau khi màn hình đọc sức.
    _tick = -1;
    if (charges < 3 && ++chargeTicks == rechargeTicks) {
      chargeTicks = 0;
      charges++;
    }
    if (runs == 0) return;
    if (running && kind.seconds > 0) _pulse();
    elapsed++;
    if (elapsed == duration) slides.clear();
  }

  void _pulse() {
    _scan();
    for (final r in _targets) {
      if (r.hp <= 0) continue;
      if (r is BossPart &&
          (kind == ZoneMachine.vent || kind == ZoneMachine.cocoon)) {
        continue;
      }
      if (kind == ZoneMachine.vent) {
        final added = max(0, (r.leader ? duration ~/ 2 : duration) - r.frozen);
        freezeTicks += added;
        r.frozen += added;
      } else if (kind == ZoneMachine.acid) {
        r.cracked = max(4, r.cracked);
      } else if (kind == ZoneMachine.cocoon) {
        _push(r);
      }
      // Phần nghìn máu. Lấy hiệu hai mốc để không mất phần lẻ mỗi nhịp.
      final amount = r.maxHp * kind.percent * lockedPower;
      final divisor =
          10 *
          (r is BossPart
              ? 30
              : r.leader
              ? 4
              : 1);
      final damage = kind.seconds == 0
          ? amount ~/ divisor
          : amount * (elapsed + 1) ~/ (divisor * hz) -
                amount * elapsed ~/ (divisor * hz);
      game._apply(r, damage, null, transferred: true, machineSource: this);
    }
  }

  void _push(Robot r) {
    if (r.type == RobotType.worm || r.type == RobotType.nest) return;
    if (game.effects && !game.progress.reduced) slides[r] = (x: r.x, y: r.y);
    final delta =
        units *
        lockedPower *
        (r.leader || r.type == RobotType.heavy ? 1 : 2) ~/
        100;
    if (r.path != null) {
      r.follow(max(0, r.travel - delta));
    } else {
      r.distance = max(0, r.distance - delta);
      if (r.landing != null) r.glide();
    }
  }
}

extension MachineOrder on Game {
  bool activateMachine() => issue(Order.machine);

  bool useMachine() {
    final m = machine;
    if (m == null || !m.ready) return false;
    final urgent =
        m.charges == 3 ||
        wave == scenario.waves.length ||
        robots.any((r) => r.hp > 0 && r.remaining < 3 * units);
    final last =
        _next == _pending.length && m._targets.length >= robots.length - 1;
    return urgent && (m.power >= 60 || last) && activateMachine();
  }
}
