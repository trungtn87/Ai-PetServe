part of 'game.dart';

enum BossPhase { factory, shield, exposed }

/// Các bộ phận dùng chung cơ chế ngắm bắn, không tính như Lính khi hạ.
class BossPart extends Robot {
  BossPart(int id, int column, int health, int tick)
    : super(id, RobotType.soldier, column, health: health, born: tick);
  bool get core => column == 4;
}

class Mother {
  Mother(this.core, this.pods);
  final BossPart core;
  final List<BossPart> pods;
  BossPhase phase = BossPhase.factory;
  int pause = 0, productionTick = 0, produced = 0;
}

extension FactoryBattle on Game {
  void _deploy() {
    final hp = 30 * scenario.hpPercent;
    final core = BossPart(_robotId++, 4, hp, tick);
    final pods = [
      for (final c in [3, 5]) BossPart(_robotId++, c, hp ~/ 8, tick),
    ];
    mother = Mother(core, pods);
    robots.addAll([core, ...pods]);
  }

  void _updateMother(BossPart part, int dealt) {
    final m = mother!;
    final core = m.core;
    // Xưởng là một phần thân máy. Phá xưởng cũng làm hỏng thân.
    if (!part.core) {
      _apply(core, dealt, null);
      return;
    }
    if (core.hp <= 0) {
      for (final pod in m.pods) {
        pod.hp = 0;
      }
      // Quy đổi trước khi chia đôi tổng thưởng hạ robot trong Progress.finish.
      partsFromKills += 2 * 50;
    } else if (m.phase == BossPhase.factory &&
        core.hp * 100 <= core.maxHp * 70) {
      m.phase = BossPhase.shield;
      core.shield = core.maxHp * 50;
      m.pause = 6 * hz;
      m.productionTick = 0;
      _launch(m);
    } else if (m.phase == BossPhase.shield && core.hp * 100 < core.maxHp * 35) {
      m.phase = BossPhase.exposed;
      m.pause = 0;
      m.productionTick = 0;
      _launch(m);
    }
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
      if (!wings && pod.hp == 0) continue;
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
          hpPercent: scenario.hpPercent,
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
