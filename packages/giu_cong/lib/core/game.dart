import 'ai_planner.dart';
import 'battle_log.dart';
import 'config.dart';
import 'game_map.dart';
import 'rng.dart';

enum GamePhase { prepare, battle, won, lost }

/// Lệnh xây trong một ván. [wave] đếm từ 1.
class BuildCommand {
  const BuildCommand(this.wave, this.slotId, this.type);

  final int wave;
  final String slotId;
  final TowerType type;

  Map<String, Object?> toJson() => {'wave': wave, 'slot': slotId, 'type': type.name};

  factory BuildCommand.fromJson(Map<String, Object?> json) => BuildCommand(
        (json['wave']! as num).toInt(),
        json['slot']! as String,
        parseTowerType(json['type']! as String),
      );

  @override
  String toString() => '$wave:$slotId:${type.name}';
}

class Tower {
  Tower(this.slot, this.type, this.builtWave);

  final BuildSlot slot;
  final TowerType type;
  final int builtWave;

  /// Giây còn lại tới phát kế.
  double cooldown = 0;

  /// Nhịp bắn gần nhất, cho giao diện vẽ tia.
  int lastShotTick = -1000;
}

class Robot {
  Robot({required this.id, required this.type, required this.lane, required this.hp});

  final int id;
  final RobotType type;
  final Lane lane;
  double hp;
  double dist = 0;

  /// Vị trí ở nhịp trước, cho giao diện nội suy.
  double prevDist = 0;
  bool slowed = false;
}

/// Sự kiện để giao diện vẽ hiệu ứng. Lõi không đọc lại.
class ShotEffect {
  const ShotEffect({
    required this.tick,
    required this.towerType,
    required this.from,
    required this.to,
    required this.splash,
  });

  final int tick;
  final TowerType towerType;
  final Point from;
  final Point to;
  final double splash;
}

class _Spawn {
  _Spawn(this.tick, this.lane, this.type);

  final int tick;
  final Lane lane;
  final RobotType type;
}

/// Một ván Giữ Cổng. Chạy theo nhịp cố định: gọi [step] mỗi 1/tickRate giây.
///
/// Cùng map, cùng seed, cùng danh sách lệnh xây luôn ra đúng một kết quả.
class Game {
  Game({required this.config, required this.map, required this.seed, this.recordEffects = false})
      : coreHp = config.coreHp,
        energy = config.startEnergy,
        _rng = SeededRng(seed) {
    plans.add(PlanChoice(plan: map.waves.first.first, strengthA: 0, strengthB: 0));
  }

  final GameConfig config;
  final GameMap map;
  final int seed;
  final bool recordEffects;

  GamePhase phase = GamePhase.prepare;

  /// Đợt hiện tại (đang chuẩn bị hoặc đang đánh), đếm từ 1.
  int wave = 1;
  int coreHp;
  int energy;

  /// Nhịp trong đợt đang đánh.
  int tick = 0;

  /// Tổng số nhịp giao tranh đã chạy cả ván.
  int totalTicks = 0;
  int kills = 0;

  final List<Tower> towers = [];
  final List<Robot> robots = [];
  final List<LeakEvent> leaks = [];
  final List<BuildCommand> commands = [];

  /// Phương án đã công bố cho từng đợt (phần tử i là đợt i+1).
  final List<PlanChoice> plans = [];
  final List<ShotEffect> effects = [];

  final SeededRng _rng;
  final List<_Spawn> _pending = [];
  int _nextRobotId = 0;

  /// Phương án đã công bố và khóa cho đợt hiện tại.
  PlanChoice get currentPlan => plans[wave - 1];

  bool get isOver => phase == GamePhase.won || phase == GamePhase.lost;

  bool get waveCleared => phase == GamePhase.battle && _pending.isEmpty && robots.isEmpty;

  int get pendingSpawns => _pending.length;

  int get waveRobotTotal => currentPlan.plan.lanes.values
      .fold(0, (sum, groups) => sum + groups.fold(0, (s, g) => s + g.count));

  Tower? towerAt(String slotId) {
    for (final tower in towers) {
      if (tower.slot.id == slotId) return tower;
    }
    return null;
  }

  bool canBuild(String slotId, TowerType type) =>
      phase == GamePhase.prepare &&
      towerAt(slotId) == null &&
      energy >= config.tower(type).cost;

  /// Đặt tháp trong lượt chuẩn bị. Trả về false nếu không được.
  bool build(String slotId, TowerType type) {
    if (!canBuild(slotId, type)) return false;
    final slot = map.slot(slotId);
    energy -= config.tower(type).cost;
    towers.add(Tower(slot, type, wave));
    commands.add(BuildCommand(wave, slotId, type));
    return true;
  }

  /// Gỡ được tháp đặt ở chính lượt chuẩn bị này, hoàn đủ tiền.
  bool canRemove(String slotId) {
    final tower = towerAt(slotId);
    return phase == GamePhase.prepare && tower != null && tower.builtWave == wave;
  }

  bool remove(String slotId) {
    if (!canRemove(slotId)) return false;
    final tower = towerAt(slotId)!;
    towers.remove(tower);
    energy += config.tower(tower.type).cost;
    commands.removeWhere((c) => c.wave == wave && c.slotId == slotId);
    return true;
  }

  /// Bắt đầu giao tranh theo phương án đã khóa.
  void startWave() {
    if (phase != GamePhase.prepare) return;
    phase = GamePhase.battle;
    tick = 0;
    _pending.clear();
    final gapTicks = (config.spawnGap * config.tickRate).round();
    for (final lane in Lane.values) {
      var at = config.tickRate; // robot đầu tiên ra sau 1 giây
      for (final group in currentPlan.plan.lanes[lane] ?? const <SpawnGroup>[]) {
        for (var i = 0; i < group.count; i++) {
          final jitter = config.spawnJitterTicks > 0
              ? _rng.nextInt(config.spawnJitterTicks + 1)
              : 0;
          _pending.add(_Spawn(at + jitter, lane, group.type));
          at += gapTicks;
        }
      }
    }
    _pending.sort((x, y) {
      final byTick = x.tick.compareTo(y.tick);
      return byTick != 0 ? byTick : x.lane.index.compareTo(y.lane.index);
    });
  }

  /// Chạy một nhịp giao tranh.
  void step() {
    if (phase != GamePhase.battle) return;
    final dt = config.dt;

    // 1. Robot ra cửa.
    while (_pending.isNotEmpty && _pending.first.tick <= tick) {
      final spawn = _pending.removeAt(0);
      robots.add(Robot(
        id: _nextRobotId++,
        type: spawn.type,
        lane: spawn.lane,
        hp: config.robot(spawn.type).hp,
      ));
    }

    // 2. Di chuyển, tính vùng Chậm theo vị trí đầu nhịp. Chậm không cộng dồn.
    final slowTowers = [
      for (final t in towers)
        if (config.tower(t.type).slowFactor > 0) t,
    ];
    for (var i = 0; i < robots.length; i++) {
      final robot = robots[i];
      final pos = map.geometry[robot.lane]!.pointAt(robot.dist);
      var slowFactor = 0.0;
      for (final t in slowTowers) {
        final spec = config.tower(t.type);
        if (t.slot.center.distanceTo(pos) <= spec.range && spec.slowFactor > slowFactor) {
          slowFactor = spec.slowFactor;
        }
      }
      robot.slowed = slowFactor > 0;
      robot.prevDist = robot.dist;
      robot.dist += config.robot(robot.type).speed * (1 - slowFactor) * dt;
    }

    // 3. Robot tới lõi.
    for (var i = 0; i < robots.length;) {
      final robot = robots[i];
      final length = map.geometry[robot.lane]!.length;
      if (robot.dist >= length) {
        final spec = config.robot(robot.type);
        leaks.add(LeakEvent(
          wave: wave,
          lane: robot.lane,
          type: robot.type,
          tick: tick,
          hpLost: spec.leak,
        ));
        coreHp -= spec.leak;
        robots.removeAt(i);
      } else {
        i++;
      }
    }
    if (coreHp <= 0) {
      coreHp = 0;
      phase = GamePhase.lost;
      tick++;
      totalTicks++;
      return;
    }

    // 4. Tháp bắn. Mục tiêu là robot gần lõi nhất trong tầm.
    for (final tower in towers) {
      final spec = config.tower(tower.type);
      if (!spec.attacks) continue;
      if (tower.cooldown > 0) tower.cooldown -= dt;
      if (tower.cooldown > 1e-9) continue;
      final center = tower.slot.center;
      Robot? target;
      var targetLeft = double.infinity;
      Point? targetPos;
      for (final robot in robots) {
        if (robot.hp <= 0) continue;
        final geometry = map.geometry[robot.lane]!;
        final pos = geometry.pointAt(robot.dist);
        if (center.distanceTo(pos) > spec.range) continue;
        final left = geometry.length - robot.dist;
        if (left < targetLeft || (left == targetLeft && robot.id < target!.id)) {
          target = robot;
          targetLeft = left;
          targetPos = pos;
        }
      }
      if (target == null) {
        tower.cooldown = 0;
        continue;
      }
      if (spec.splash > 0) {
        for (final robot in robots) {
          if (robot.hp <= 0) continue;
          final pos = map.geometry[robot.lane]!.pointAt(robot.dist);
          if (pos.distanceTo(targetPos!) <= spec.splash) {
            _hit(robot, spec.damage);
          }
        }
      } else {
        _hit(target, spec.damage);
      }
      tower.cooldown += spec.period;
      tower.lastShotTick = totalTicks;
      if (recordEffects) {
        effects.add(ShotEffect(
          tick: totalTicks,
          towerType: tower.type,
          from: center,
          to: targetPos!,
          splash: spec.splash,
        ));
      }
    }

    // 5. Dọn robot đã hạ.
    for (var i = 0; i < robots.length;) {
      if (robots[i].hp <= 0) {
        kills++;
        robots.removeAt(i);
      } else {
        i++;
      }
    }

    tick++;
    totalTicks++;

    // 6. Hết đợt.
    if (_pending.isEmpty && robots.isEmpty) _endWave();
  }

  void _hit(Robot robot, double damage) {
    final armor = config.robot(robot.type).armor;
    final dealt = damage - armor;
    if (dealt > 0) robot.hp -= dealt;
  }

  void _endWave() {
    if (wave >= config.waveCount) {
      phase = GamePhase.won;
      return;
    }
    energy += config.waveRewards[wave - 1];
    final leaked = <Lane, int>{Lane.a: 0, Lane.b: 0};
    for (final e in leaks) {
      if (e.wave == wave) leaked[e.lane] = leaked[e.lane]! + 1;
    }
    final choice = choosePlan(
      map: map,
      config: config,
      towers: [for (final t in towers) TowerView(t.slot, t.type)],
      leakedLastWave: leaked,
      options: map.waves[wave],
    );
    plans.add(choice);
    wave++;
    phase = GamePhase.prepare;
    for (final tower in towers) {
      tower.cooldown = 0;
    }
  }

  /// Chạy hết đợt đang đánh (dùng cho test và bot).
  void runWave({int maxTicks = 30 * 600}) {
    var guard = 0;
    while (phase == GamePhase.battle && guard++ < maxTicks) {
      step();
    }
    if (phase == GamePhase.battle) {
      throw StateError('Đợt $wave chạy quá $maxTicks nhịp.');
    }
  }
}
