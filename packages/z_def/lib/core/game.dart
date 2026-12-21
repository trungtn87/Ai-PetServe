import 'dart:math';

import 'config.dart';
import 'rng.dart';

enum Phase { prepare, battle, rest, won, lost }

enum Order { start, build, sell, move, aim, overload, strike }

typedef Command = ({
  int tick,
  Order order,
  int column,
  int argument,
  int? target,
});
typedef Shot = ({int tick, int from, int column, double y, TowerType type});

// Tọa độ dọc tính bằng 1/1500 ô để cả tốc độ chậm 40% cũng chính xác.
const units = hz * 10 * 5;
const end = (wallRow - 1) * units;

class Robot {
  Robot(this.id, this.type, this.column) : hp = type.hp;
  final int id, column;
  final RobotType type;
  int hp, distance = 0, frozen = 0;
  bool slowed = false;
  int get row => min(wallRow - 1, distance ~/ units + 1);
  double get y => distance / units;
}

class Tower {
  Tower(this.column, this.type);
  final TowerType type;
  int column;
  Priority priority = Priority.nearest;
  int? focus;
  int reload = 0, offline = 0, cooldown = 0, boost = 0;
  int damage = 0, slowTicks = 0;
  bool sold = false;

  bool covers(Robot r) => type.covers(column, r.column, r.row);
  Robot? target(Iterable<Robot> robots) {
    Robot? best;
    for (final r in robots) {
      if (r.hp <= 0 || !covers(r)) continue;
      if (priority == Priority.focus && r.id == focus) return r;
      if (best == null || _prefer(r, best)) best = r;
    }
    return best;
  }

  bool _prefer(Robot a, Robot b) {
    final rank = switch (priority) {
      Priority.strongest => a.hp - b.hp,
      Priority.weakest => b.hp - a.hp,
      Priority.danger => a.type.dps - b.type.dps,
      _ => 0,
    };
    return rank != 0 ? rank > 0 : a.distance > b.distance;
  }
}

/// Cột và hàng đếm từ 1. Tick toàn ván gồm cả nghỉ, trừ chuẩn bị và tạm dừng.
class Game {
  Game(this.scenario, {required this.seed, this.effects = false})
    : _rng = SeededRng(seed);
  final Scenario scenario;
  final int seed;
  final bool effects;
  final SeededRng _rng;
  final towers = <Tower>[], history = <Tower>[];
  final robots = <Robot>[];
  final commands = <Command>[];
  final shots = <Shot>[];
  final durations = <int>[];
  final _pending = <Spawn>[];
  int _next = 0, _robotId = 0, _health = wallHp * hz;
  int tick = 0, waveTick = 0, wave = 0, rest = 0, airCooldown = 0;
  int? strikeRow;
  double energy = 150;
  bool freeMove = false;
  Phase phase = Phase.prepare;

  bool get over => phase == Phase.won || phase == Phase.lost;
  bool get fighting => phase == Phase.battle;
  int get wall => max(0, (_health + hz - 1) ~/ hz);
  Tower? at(int column) => towers.where((t) => t.column == column).firstOrNull;

  bool start() => issue(Order.start);
  bool build(int column, TowerType type) =>
      issue(Order.build, column, type.index);
  bool move(int from, int to) => issue(Order.move, from, to);
  bool sell(int column) => issue(Order.sell, column);
  bool aim(int column, Priority priority, [int? target]) =>
      issue(Order.aim, column, priority.index, target);
  bool overload(int column) => issue(Order.overload, column);
  bool strike(int row) => issue(Order.strike, 0, row);

  /// Chỉ ghi lệnh hợp lệ. Bot, giao diện và bản phát lại đi cùng đường.
  bool issue(Order order, [int column = 0, int argument = 0, int? target]) {
    if (over) return false;
    final tower = at(column);
    switch (order) {
      case Order.start:
        if (fighting) return false;
        _begin();
      case Order.build:
        if (!slots.contains(column) || tower != null) return false;
        final type = TowerType.values[argument];
        if (energy < type.cost) return false;
        energy -= type.cost;
        final built = Tower(column, type);
        towers.add(built);
        history.add(built);
      case Order.sell:
        if (tower == null) return false;
        energy += tower.type.cost / 2;
        tower.sold = true;
        towers.remove(tower);
      case Order.move:
        if (tower == null || !slots.contains(argument) || column == argument) {
          return false;
        }
        final other = at(argument);
        if (fighting) {
          if (other != null || energy < moveCost || tower.offline > 0) {
            return false;
          }
          energy -= moveCost;
          tower.offline = 2 * hz;
        } else if (phase == Phase.rest && freeMove) {
          freeMove = false;
          other?.column = column;
        } else {
          return false;
        }
        tower.column = argument;
      case Order.aim:
        if (tower == null || tower.type == TowerType.ice) return false;
        final priority = Priority.values[argument];
        if (priority == Priority.focus &&
            !robots.any((r) => r.id == target && r.hp > 0)) {
          return false;
        }
        tower.priority = priority;
        tower.focus = priority == Priority.focus ? target : null;
      case Order.overload:
        if (!fighting ||
            tower == null ||
            tower.cooldown > 0 ||
            tower.offline > 0 ||
            energy < overloadCost) {
          return false;
        }
        if (tower.type != TowerType.gun && !robots.any(tower.covers)) {
          return false;
        }
        energy -= overloadCost;
        tower.cooldown = 20 * hz;
        switch (tower.type) {
          case TowerType.gun:
            tower.boost = 6 * hz;
            tower.reload = min(tower.reload, 3);
          case TowerType.cannon:
            for (var i = 0; i < 3; i++) {
              _fire(tower);
            }
            _cleanup();
          case TowerType.ice:
            for (final r in robots.where(tower.covers)) {
              r.frozen = 2 * hz;
            }
        }
      case Order.strike:
        if (!fighting ||
            airCooldown > 0 ||
            argument < 1 ||
            argument >= wallRow) {
          return false;
        }
        airCooldown = 40 * hz;
        strikeRow = argument;
        for (final r in robots.where((r) => r.row == argument)) {
          _hit(r, 80);
        }
        _cleanup();
    }
    commands.add((
      tick: tick,
      order: order,
      column: column,
      argument: argument,
      target: target,
    ));
    return true;
  }

  void _begin() {
    waveTick = 0;
    rest = 0;
    freeMove = false;
    phase = Phase.battle;
    _next = 0;
    _pending.clear();
    for (final spawn in scenario.waves[wave++]) {
      _pending.add((
        tick: spawn.tick + _rng.nextInt(4),
        column: spawn.column,
        type: spawn.type,
      ));
    }
    _pending.sort((a, b) {
      final time = a.tick.compareTo(b.tick);
      if (time != 0) return time;
      final lane = a.column.compareTo(b.column);
      return lane != 0 ? lane : a.type.index.compareTo(b.type.index);
    });
  }

  int _weakColumn() {
    final weakest = <int>[];
    var low = 1 << 30;
    for (var c = 1; c <= columns; c++) {
      var power = 0;
      for (final t in towers) {
        if (t.offline == 0 && t.type.covers(t.column, c, wallRow - 1)) {
          power += switch (t.type) {
            TowerType.gun => t.boost > 0 ? 80 : 40,
            TowerType.cannon => 25,
            TowerType.ice => 0,
          };
        }
      }
      if (power < low) {
        low = power;
        weakest.clear();
      }
      if (power == low) weakest.add(c);
    }
    return weakest[_rng.nextInt(weakest.length)];
  }

  void step() {
    if (phase == Phase.prepare || over) return;
    if (phase == Phase.rest) {
      tick++;
      if (--rest == 0) _begin();
      return;
    }
    while (_next < _pending.length && _pending[_next].tick <= waveTick) {
      final spawn = _pending[_next++];
      robots.add(
        Robot(
          _robotId++,
          spawn.type,
          spawn.type == RobotType.runner ? _weakColumn() : spawn.column,
        ),
      );
    }
    for (final r in robots) {
      r.slowed = false;
      if (r.frozen > 0) {
        r.frozen--;
        continue;
      }
      if (r.distance == end) {
        _health -= r.type.dps;
        continue;
      }
      for (final t in towers) {
        if (t.type == TowerType.ice && t.offline == 0 && t.covers(r)) {
          r.slowed = true;
          t.slowTicks++;
          break;
        }
      }
      r.distance = min(
        end,
        r.distance + r.type.speedTenths * (r.slowed ? 3 : 5),
      );
    }
    tick++;
    waveTick++;
    if (wall == 0) {
      phase = Phase.lost;
      return;
    }
    if (waveTick % hz == 0) energy += 4;
    if (airCooldown > 0) airCooldown--;
    if (airCooldown <= 40 * hz - 10) strikeRow = null;
    if (effects) shots.removeWhere((e) => tick - e.tick > 9);
    for (final t in towers) {
      if (t.type != TowerType.ice &&
          t.offline == 0 &&
          t.reload == 0 &&
          _fire(t)) {
        t.reload = t.boost > 0 ? t.type.period ~/ 2 : t.type.period;
      }
      if (t.reload > 0) t.reload--;
      if (t.offline > 0) t.offline--;
      if (t.cooldown > 0) t.cooldown--;
      if (t.boost > 0) t.boost--;
    }
    _cleanup();
    // Hết 70 giây, robot còn sống tạm dừng cùng bàn và đánh tiếp đợt sau.
    final cleared = _next == _pending.length && robots.isEmpty;
    if ((cleared && waveTick >= minWaveTicks) || waveTick >= maxWaveTicks) {
      shots.clear();
      strikeRow = null;
      durations.add(waveTick);
      if (wave == scenario.waves.length) {
        phase = Phase.won;
      } else {
        phase = Phase.rest;
        rest = scenario.restSeconds * hz;
        freeMove = true;
      }
    }
  }

  bool _fire(Tower t) {
    final target = t.target(robots);
    if (target == null) return false;
    if (effects) {
      shots.add((
        tick: tick,
        from: t.column,
        column: target.column,
        y: target.y,
        type: t.type,
      ));
    }
    if (t.type == TowerType.cannon) {
      for (final r in robots) {
        final dx = r.column - target.column;
        final dy = r.y - target.y;
        if (dx * dx + dy * dy <= splash * splash) _hit(r, t.type.damage, t);
      }
    } else {
      _hit(target, t.type.damage, t);
    }
    return true;
  }

  void _hit(Robot r, int damage, [Tower? t]) {
    if (r.hp <= 0) return;
    final dealt = min(r.hp, damage - r.type.armor);
    r.hp -= dealt;
    if (t != null) t.damage += dealt;
    if (r.hp == 0) energy += scenario.rewards[r.type]!;
  }

  void _cleanup() {
    robots.removeWhere((r) => r.hp <= 0);
    for (final tower in towers) {
      if (tower.focus != null && !robots.any((r) => r.id == tower.focus)) {
        tower.focus = null;
        tower.priority = Priority.nearest;
      }
    }
  }
}
