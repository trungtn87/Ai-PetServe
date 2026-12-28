part of 'game.dart';

extension BossActs on Game {
  bool get mad => bossActs && bossKind.isMad(chapterOf(level));
  int get _bossHealth => bossActs ? scenario.actHealth : scenario.bossHealth;

  void _checkAct(Mother m) {
    if (!bossActs || m.core.hp <= 0) return;
    final hp = m.core.hp, maxHp = m.core.maxHp;
    if (m.casting) {
      if (hp <= m.castGoal) {
        m.castLeft = 0;
        m.blocked++;
        m.blockAt = tick;
        m.stagger = 3 * hz;
      }
      return;
    }
    if (m.stagger > 0 ||
        m.act == 3 ||
        hp * 100 > maxHp * (m.act == 1 ? 70 : 35)) {
      return;
    }
    m.act++;
    m.castLeft = 7 * hz;
    m.castGoal = hp - maxHp * m.kind.blockPercent(m.mad) ~/ 100;
    m.clock = 0;
    m.shut = false;
    for (final part in [m.core, ...m.pods]) {
      part.hidden = 0;
    }
    if (m.kind == BossKind.hound) {
      for (final column in const [2, 3, 5, 6]) {
        _call(m, RobotType.runner, column);
      }
    }
  }

  // Đồng hồ độc lập với di chuyển, kể cả khi trói hoặc đóng băng.
  bool _actStep(Mother m) {
    if (m.stagger > 0) m.stagger--;
    if (m.casting) {
      if (--m.castLeft == 0) _bigMove(m);
      _release();
      return true;
    }
    _checkAct(m); // Một phát có thể xuyên qua cả hai mốc.
    if (m.stopped) {
      _release();
      return true;
    }
    if (m.mad && m.act >= 2 && ++m.clock % (6 * hz) == 0) {
      m.core.distance = min(end, m.core.distance + units);
    }
    return false;
  }

  void _bigMove(Mother m) {
    m.attackAt = tick;
    m.locked.clear();
    void hit(int percent) => _hurtWall(maxWall * hz * percent ~/ 100, m.core);
    void lock(int count) {
      final sorted = [...towers]
        ..sort((a, b) {
          final d = b.damage.compareTo(a.damage);
          if (d != 0) return d;
          final fraction = b.damageFraction.compareTo(a.damageFraction);
          return fraction != 0 ? fraction : a.slot.compareTo(b.slot);
        });
      for (final t in sorted.take(count)) {
        t.offline = max(t.offline, 4 * hz + 1); // Cuối nhịp này đã trừ một.
        m.locked.add(t.slot);
      }
    }

    switch (m.kind) {
      case BossKind.queen when m.mad:
      case BossKind.hound:
        hit(18);
      case BossKind.eye:
        lock(3);
      case BossKind.giant:
        hit(9);
        lock(2);
      case BossKind.queen:
        for (var i = 0; i < 16; i++) {
          _call(m, RobotType.larva, 2 + i % 5);
        }
        _call(m, RobotType.heavy, 2);
        _call(m, RobotType.heavy, 6);
    }
  }
}

/// Nhớ lại kiểu ngắm của mỗi tháp sau khi hết nạp. Chỉ dùng lệnh có thể phát lại.
class BossOrders {
  final _priorities = <Tower, (Priority, int?)>{};

  void think(Game g) {
    final m = g.mother;
    if (m == null || !m.casting) {
      for (final entry in _priorities.entries) {
        final t = entry.key;
        if (t.focus != m?.core.id || !g.towers.contains(t)) continue;
        final (priority, target) = entry.value;
        g.aim(t.slot, priority, target);
      }
      _priorities.clear();
      return;
    }
    g.strike(m.core.row);
    final machine = g.machine;
    if (machine != null && machine.ready && machine._targets.contains(m.core)) {
      g.activateMachine();
    }
    for (final t in g.towers) {
      if (!m.casting || !t.covers(m.core)) continue;
      if (t.focus != m.core.id) {
        _priorities.putIfAbsent(t, () => (t.priority, t.focus));
        g.aim(t.slot, Priority.focus, m.core.id);
      }
      if (t.cooldown == 0) g.overload(t.slot);
    }
  }
}
