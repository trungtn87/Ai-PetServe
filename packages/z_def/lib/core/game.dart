import 'dart:math';

import 'config.dart';
import 'rng.dart';
import 'progress.dart';

enum Phase { prepare, battle, rest, won, lost }

enum Order { start, build, sell, move, aim, overload, strike, repair, emp }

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
  // Phần sát thương lẻ giữ theo phần nghìn máu.
  int fraction = 0, movementRemainder = 0;
  bool slowed = false, touched = false;
  int get row => min(wallRow - 1, distance ~/ units + 1);
  double get y => distance / units;
}

class Tower {
  Tower(this.slot, this.type)
    : priority = type == TowerType.antiAir ? Priority.air : Priority.nearest;
  int slot;
  int get column => slotColumn(slot);
  final TowerType type;
  Priority priority;
  int? focus;
  int reload = 0, offline = 0, cooldown = 0, boost = 0;
  int damage = 0, slowTicks = 0;
  final exposure = <int, int>{};
  int damageFraction = 0;
  bool sold = false;

  bool covers(Robot r) =>
      (r.type != RobotType.flying ||
          (type != TowerType.cannon && type != TowerType.ice)) &&
      type.covers(column, r.column, r.row);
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
    int danger(Robot r) => r.type == RobotType.breaker ? 100 : r.type.dps;
    final rank = switch (priority) {
      Priority.strongest => a.hp - b.hp,
      Priority.weakest => b.hp - a.hp,
      Priority.danger => danger(a) - danger(b),
      Priority.air =>
        (a.type == RobotType.flying ? 1 : 0) -
            (b.type == RobotType.flying ? 1 : 0),
      _ => 0,
    };
    return rank != 0 ? rank > 0 : a.distance > b.distance;
  }
}

/// Cột và hàng đếm từ 1. Tick toàn ván gồm cả nghỉ, trừ chuẩn bị và tạm dừng.
class Game {
  Game(
    this.scenario, {
    required this.seed,
    this.effects = false,
    this.rules = const CombatRules(),
    Loadout? loadout,
    Progress? progress,
  }) : _rng = SeededRng(seed),
       loadout = loadout ?? Loadout.trial,
       progress = progress == null
           ? Progress()
           : Progress.decode(progress.encode());

  final Progress progress;
  final Loadout loadout;
  final CombatRules rules;
  late final int maxWall = wallHp + rules.passive(progress, Passive.wall);
  late final int slow =
      rules.iceSlow.elementAtOrNull(
        (progress.towers[TowerType.ice] ?? 1) - 1,
      ) ??
      40;
  int get income => 4 + rules.passive(progress, Passive.generator);
  final cooldowns = <Skill, int>{};
  int cooldown(Skill skill) => cooldowns[skill] ?? 0;
  int get airCooldown => cooldown(Skill.strike);
  ActiveStats? stats(Skill skill) =>
      rules.active[skill]?.elementAtOrNull((progress.skills[skill] ?? 1) - 1);
  int _flash = 0;

  bool cast(Skill skill, [int row = 0]) => switch (skill) {
    Skill.strike => strike(row),
    Skill.repair => issue(Order.repair),
    Skill.emp => issue(Order.emp),
  };

  bool _ready(Skill skill) {
    final spec = stats(skill);
    if (spec == null ||
        !fighting ||
        !loadout.skills.contains(skill) ||
        cooldown(skill) > 0) {
      return false;
    }
    cooldowns[skill] =
        (spec.cooldownTicks *
                (100 - rules.passive(progress, Passive.recovery)) /
                100)
            .round();
    return true;
  }

  late final List<int> positions = List.unmodifiable(<int>[
    ...slots,
    for (final c in const [2, 6].take(progress.passives[Passive.turret] ?? 0))
      slotAt(c, 13),
  ]);
  int get stars => phase == Phase.won ? starsFor(_health, maxWall * hz) : 0;
  int get partsFromKills => kills.entries.fold(
    0,
    (sum, e) => sum + e.value * (scenario.parts[e.key] ?? 0),
  );

  String get lossHint {
    if (contacts.containsKey(RobotType.breaker) &&
        !towers.any((t) => t.priority == Priority.danger)) {
      return 'Phá tường đã tới đích. Chọn ưu tiên Nguy hiểm để chặn sớm.';
    }
    if (contacts.containsKey(RobotType.flying) &&
        !towers.any((t) => t.type == TowerType.antiAir)) {
      return 'Robot bay đã áp sát tường. Hãy bổ sung Phòng không.';
    }
    if (contacts.containsKey(RobotType.heavy) &&
        !towers.any((t) => t.type == TowerType.cannon)) {
      return 'Giáp nặng đã tới tường. Hãy tăng hỏa lực xuyên giáp.';
    }
    if (towers.isNotEmpty &&
        (towers.every((t) => t.column < 4) ||
            towers.every((t) => t.column > 4))) {
      return 'Tháp dồn một cánh. Hãy dời bớt sang cánh còn lại.';
    }
    if (energy >= overloadCost) {
      return 'Bạn còn đủ điện để quá tải. Giữ tháp khi robot áp sát.';
    }
    if (contacts.containsKey(RobotType.flying)) {
      return 'Phòng không chưa đủ. Hãy tăng vùng bắn vào robot bay.';
    }
    if (contacts.containsKey(RobotType.heavy)) {
      return 'Hãy tăng hỏa lực xuyên giáp để chặn Giáp nặng.';
    }
    if (contacts.containsKey(RobotType.breaker)) {
      return 'Hãy ưu tiên Phá tường ngay khi chúng vào tầm.';
    }
    return 'Hãy phân bố tháp đều hai cánh để giảm khoảng trống.';
  }

  final Scenario scenario;
  final int seed;
  final bool effects;
  final SeededRng _rng;
  final towers = <Tower>[], history = <Tower>[];
  final robots = <Robot>[];
  final commands = <Command>[];
  final shots = <Shot>[];
  final durations = <int>[];
  final kills = <RobotType, int>{};
  final contacts = <RobotType, int>{};
  int get killed => kills.values.fold(0, (a, b) => a + b);
  int get touched => contacts.values.fold(0, (a, b) => a + b);
  int spent = 0, overloads = 0;

  void _spend(int cost) {
    energy -= cost;
    spent += cost;
  }

  final _pending = <Spawn>[];
  int _next = 0, _robotId = 0;
  late int _health = maxWall * hz;
  int tick = 0, waveTick = 0, wave = 0, rest = 0;
  int? strikeRow;
  late double energy = 150.0 + rules.passive(progress, Passive.battery);
  bool freeMove = false;
  Phase phase = Phase.prepare;

  bool get over => phase == Phase.won || phase == Phase.lost;
  bool get fighting => phase == Phase.battle;
  int get wall => max(0, (_health + hz - 1) ~/ hz);
  Tower? at(int column) => towers.where((t) => t.slot == column).firstOrNull;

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
        if (!positions.contains(column) || tower != null) return false;
        final type = TowerType.values[argument];
        if (!loadout.towers.contains(type) || energy < type.cost) return false;
        _spend(type.cost);
        final built = Tower(column, type);
        towers.add(built);
        history.add(built);
      case Order.sell:
        if (tower == null) return false;
        energy += tower.type.cost / 2;
        tower.sold = true;
        towers.remove(tower);
      case Order.move:
        if (tower == null ||
            !positions.contains(argument) ||
            column == argument) {
          return false;
        }
        final other = at(argument);
        if (fighting) {
          if (other != null || energy < moveCost || tower.offline > 0) {
            return false;
          }
          _spend(moveCost);
          tower.offline = 2 * hz;
        } else if (phase == Phase.rest && freeMove) {
          freeMove = false;
          other?.slot = column;
        } else {
          return false;
        }
        tower.exposure.clear();
        other?.exposure.clear();
        tower.slot = argument;
      case Order.aim:
        if (tower == null || tower.type == TowerType.ice) return false;
        final priority = Priority.values[argument];
        if (priority == Priority.air && tower.type != TowerType.antiAir) {
          return false;
        }
        if (priority == Priority.focus &&
            !robots.any((r) => r.id == target && r.hp > 0)) {
          return false;
        }
        tower.priority = priority;
        tower.focus = priority == Priority.focus ? target : null;
      case Order.overload:
        if (!fighting ||
            tower == null ||
            tower.type == TowerType.antiAir ||
            tower.type == TowerType.beam ||
            tower.cooldown > 0 ||
            tower.offline > 0 ||
            energy < overloadCost) {
          return false;
        }
        if (tower.type != TowerType.gun && !robots.any(tower.covers)) {
          return false;
        }
        _spend(overloadCost);
        overloads++;
        tower.cooldown = 20 * hz;
        switch (tower.type) {
          case TowerType.antiAir:
          case TowerType.beam:
            return false;
          case TowerType.gun:
            tower.boost = 6 * hz;
            tower.reload = min(tower.reload, 3);
          case TowerType.cannon:
            for (var i = 0; i < 3; i++) {
              _fire(tower);
            }
            _resolveDefeats();
          case TowerType.ice:
            for (final r in robots.where(tower.covers)) {
              r.frozen = max(r.frozen, 2 * hz);
            }
        }
      case Order.repair:
        if (_health >= maxWall * hz || !_ready(Skill.repair)) return false;
        _health = min(maxWall * hz, _health + stats(Skill.repair)!.power * hz);
      case Order.emp:
        if (robots.isEmpty || !_ready(Skill.emp)) return false;
        for (final r in robots) {
          r.frozen = max(r.frozen, stats(Skill.emp)!.power);
        }
      case Order.strike:
        if (argument < 1 || argument >= wallRow || !_ready(Skill.strike)) {
          return false;
        }
        _flash = 10;
        strikeRow = argument;
        for (final r in robots.where((r) => r.row == argument)) {
          _hit(r, stats(Skill.strike)!.power);
        }
        _resolveDefeats();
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
            TowerType.antiAir => 13,
            TowerType.beam => 20,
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

  void _touchWall(Robot r) {
    if (r.touched) return;
    r.touched = true;
    contacts.update(r.type, (n) => n + 1, ifAbsent: () => 1);
    if (r.type == RobotType.breaker) {
      _health -= 100 * hz;
      r.hp = 0;
    }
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
        _touchWall(r);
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
      final movement =
          r.type.speedTenths * 5 * (r.slowed ? 100 - slow : 100) +
          r.movementRemainder;
      r.distance = min(end, r.distance + movement ~/ 100);
      r.movementRemainder = movement % 100;
      if (r.distance == end) _touchWall(r);
    }
    tick++;
    waveTick++;
    if (wall == 0) {
      phase = Phase.lost;
      return;
    }
    if (waveTick % hz == 0) energy += income;
    for (final s in loadout.skills) {
      if (cooldown(s) > 0) cooldowns[s] = cooldown(s) - 1;
    }
    if (_flash > 0 && --_flash == 0) strikeRow = null;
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
    _resolveDefeats();
  }

  bool _fire(Tower t) {
    final target = t.target(robots);
    if (target == null) {
      t.exposure.clear();
      return false;
    }
    if (effects) {
      shots.add((
        tick: tick,
        from: t.slot,
        column: target.column,
        y: t.type == TowerType.beam ? 0 : target.y,
        type: t.type,
      ));
    }
    final factor = 1 + ((progress.towers[t.type] ?? 1) - 1) * .1;
    if (t.type == TowerType.beam) {
      final active = <int>{};
      for (final r in robots.where(t.covers)) {
        active.add(r.id);
        final elapsed = t.exposure.update(
          r.id,
          (n) => n + 1,
          ifAbsent: () => 1,
        );
        final dps = min(60, 20 + ((elapsed - 1) ~/ hz) * scenario.beamStep);
        final rate = max(0, (dps * factor - r.type.armor) * 1000).round();
        final tick = (elapsed - 1) % hz;
        _apply(r, rate * (tick + 1) ~/ hz - rate * tick ~/ hz, t);
      }
      t.exposure.removeWhere((id, _) => !active.contains(id));
    } else if (t.type == TowerType.cannon) {
      for (final r in robots) {
        final dx = r.column - target.column;
        final dy = r.y - target.y;
        if (r.type != RobotType.flying &&
            dx * dx + dy * dy <= splash * splash) {
          _hit(r, t.type.damage * factor, t);
        }
      }
    } else {
      final ground =
          t.type == TowerType.antiAir && target.type != RobotType.flying;
      _hit(target, t.type.damage * factor * (ground ? .30 : 1), t);
    }
    return true;
  }

  void _hit(Robot r, num damage, [Tower? t]) =>
      _apply(r, max(0, ((damage - r.type.armor) * 1000).round()), t);

  void _apply(Robot r, int amount, Tower? t) {
    if (r.hp <= 0) return;
    final dealt = min(r.hp * 1000 - r.fraction, amount);
    r.fraction += dealt;
    r.hp -= r.fraction ~/ 1000;
    r.fraction %= 1000;
    if (t != null) {
      t.damageFraction += dealt;
      t.damage += t.damageFraction ~/ 1000;
      t.damageFraction %= 1000;
    }
    if (r.hp == 0) {
      energy += scenario.rewards[r.type] ?? 0;
      kills.update(r.type, (n) => n + 1, ifAbsent: () => 1);
    }
  }

  void _resolveDefeats() {
    robots.removeWhere((r) => r.hp <= 0);
    for (final tower in towers) {
      if (tower.focus != null && !robots.any((r) => r.id == tower.focus)) {
        tower.focus = null;
        tower.priority = Priority.nearest;
      }
    }
    // Một lệnh giữa hai nhịp cũng có thể hạ robot cuối cùng.
    if (_next == _pending.length && robots.isEmpty) {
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
}
