part of 'game.dart';

enum BossPhase { factory, shield, exposed }

/// Các bộ phận dùng chung cơ chế ngắm bắn, không tính như Lính khi hạ.
class BossPart extends Robot {
  BossPart(
    int id,
    int column,
    int health,
    int tick, [
    this.kind = BossKind.queen,
  ]) : super(id, RobotType.soldier, column, health: health, born: tick);
  final BossKind kind;
  int hidden = 0;
  @override
  bool get submerged => hidden > 0;
  bool get core => column == 4;
}

class Mother {
  Mother(this.core, this.pods, [this.kind = BossKind.queen]);
  final BossKind kind;
  final BossPart core;
  bool mad = false;
  int act = 1, castLeft = 0, castGoal = 0, stagger = 0, blocked = 0;
  int attackAt = -1000, blockAt = -1000;
  final locked = <int>[];
  bool get casting => castLeft > 0;
  bool get stopped => casting || stagger > 0;
  String get move => kind.attack(mad);

  /// Bộ phận hai bên: túi trứng, bình độc hoặc đầu bên. Mắt chúa không có.
  final List<BossPart> pods;
  BossPhase phase = BossPhase.factory;
  int abilityClock = 0, abilityIndex = 0;
  int pause = 0, productionTick = 0, produced = 0;

  /// Riêng của ba trùm sau: nhịp của chiêu, mắt đang nhắm, mắt con đã rụng.
  int clock = 0;
  bool shut = false, split = false;

  /// Lần cuối ra chiêu và ô trúng chiêu, chỉ để vẽ.
  int castAt = -1000, burstAt = -1000, burstColumn = 0;
  final targets = <int>[];
  int get sides => pods.where((p) => p.hp > 0).length;
}

extension FactoryBattle on Game {
  void _deploy() {
    if (bossKind != BossKind.queen) {
      _deployBoss(bossKind);
      return;
    }
    final (:body, :side) = BossKind.queen.parts(_bossHealth);
    final core = BossPart(_robotId++, 4, body, tick);
    final pods = [
      for (final c in [3, 5]) BossPart(_robotId++, c, side, tick),
    ];
    mother = Mother(core, pods)..mad = mad;
    robots.addAll([core, ...pods]);
  }

  void _updateMother(BossPart part, int dealt) {
    final m = mother!;
    if (m.kind != BossKind.queen) {
      _hurtBoss(m, part, dealt);
      return;
    }
    final core = m.core;
    // Xưởng là một phần thân máy. Phá xưởng cũng làm hỏng thân.
    if (!part.core) {
      if (m.mad) {
        if (part.hp == 0 && core.hp > 0) {
          core.hp = max(1, core.hp - core.maxHp * 6 ~/ 100);
          _updateMother(core, 0);
          m.stagger = max(m.stagger, 2 * hz);
        }
      } else {
        _apply(core, dealt, null, transferred: true);
      }
      return;
    }
    if (core.hp <= 0) {
      _fell(m);
      return;
    }
    _checkAct(m);
    if (m.mad) {
      if (core.hp * 100 <= core.maxHp * 35) m.phase = BossPhase.exposed;
      return;
    }
    if (m.phase == BossPhase.factory && core.hp * 100 <= core.maxHp * 70) {
      m.phase = BossPhase.shield;
      core.shield = core.maxHp * 50;
      m.pause = 6 * hz;
      m.productionTick = 0;
      if (!bossActs) {
        _launch(m);
        return;
      }
    }
    if (m.phase == BossPhase.shield &&
        (core.hp * 100 < core.maxHp * 35 ||
            bossActs && core.hp * 100 == core.maxHp * 35)) {
      m.phase = BossPhase.exposed;
      m.pause = 0;
      m.productionTick = 0;
      if (!bossActs) _launch(m);
    }
  }

  void _fell(Mother m) {
    m.castLeft = 0;
    m.stagger = 0;
    _queenKilled = tick;
    for (final pod in m.pods) {
      pod.hp = 0;
    }
    // Quy đổi trước khi chia đôi tổng thưởng hạ robot trong Progress.finish.
    partsFromKills += 2 * 50;
  }

  void _launch(Mother m) {
    final type =
        scenario.production ??
        switch (m.phase) {
          BossPhase.factory => RobotType.soldier,
          BossPhase.shield => RobotType.flying,
          BossPhase.exposed => RobotType.runner,
        };
    for (final pod in m.pods) {
      final wings = m.phase == BossPhase.shield;
      if (!m.mad && !wings && pod.hp == 0) continue;
      final col = wings ? (pod.column < 4 ? 1 : 7) : pod.column;
      final count = type == RobotType.swarm ? 10 : 1;
      for (var i = 0; i < count; i++) {
        final unit = Robot(
          _robotId++,
          type,
          col,
          summoned: true,
          group: -1 - m.produced ~/ 10,
          born: tick,
          hpPercent: scenario.robotHp,
        )..distance = wings ? 0 : m.core.distance;
        if (scenario.rules.contains(Rule.shield) && m.produced % 5 == 0) {
          unit.shield = 40000;
        }
        m.produced++;
        _reinforcements.add(unit);
      }
    }
  }

  void _factoryStep() {
    final m = mother;
    if (m == null || m.core.hp == 0) return;
    if (bossActs && _actStep(m)) return;
    if (m.kind != BossKind.queen) {
      _bossStep(m);
      return;
    }
    for (final part in [m.core, ...m.pods]) {
      if (part.hidden > 0) part.hidden--;
    }
    if (!m.mad && queenMoves.isNotEmpty && m.abilityClock++ % (5 * hz) == 0) {
      final move = queenMoves[m.abilityIndex++ % queenMoves.length];
      switch (move) {
        case QueenMove.eggs:
          if (gardenRules &&
              chapterOf(level) >= 14 &&
              _gardenRng.nextInt(2) == 0 &&
              _nestCount < 2) {
            _enter(
              Robot(
                _robotId++,
                RobotType.nest,
                1 + _gardenRng.nextInt(columns),
                born: tick,
                summoned: true,
                hpPercent: scenario.robotHp,
              ),
            );
            break;
          }
          for (int i = 0; i < 10; i++) {
            _reinforcements.add(
              Robot(
                _robotId++,
                RobotType.swarm,
                4,
                summoned: true,
                group: -10000 - m.abilityIndex,
                born: tick,
                hpPercent: scenario.robotHp,
              )..distance = m.core.distance,
            );
          }
        case QueenMove.film:
          for (final r in robots) {
            if (_near(m.core, r, 2)) r.shield += 60000;
          }
        case QueenMove.dive:
          for (final part in [m.core, ...m.pods]) {
            part.hidden = 3 * hz;
          }
        case QueenMove.venom:
          double distance(Tower t) =>
              pow(t.column - 4, 2).toDouble() +
              pow(slotRow(t.slot) - m.core.y, 2);
          if (towers.isNotEmpty) {
            towers.reduce((a, b) => distance(a) <= distance(b) ? a : b).venom =
                2 * hz;
          }
      }
    }
    if (++m.productionTick == 8 * hz) {
      m.productionTick = 0;
      _launch(m);
    }
    _release();
  }

  void _release() {
    if (_reinforcements.isEmpty) return;
    robots.addAll(_reinforcements);
    _reinforcements.clear();
  }
}
