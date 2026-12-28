part of 'game.dart';

/// Luật của ba trùm sau, dùng chung cho Sinh tồn và chiến dịch. Tốc độ và phần
/// thưởng như Nữ chúa, máu chỉnh theo điểm yếu để trận dài ngang nhau.
extension BossBattle on Game {
  /// Mắt chúa mở 5 giây rồi nhắm 3 giây.
  static const eyeCycle = 8 * hz, eyeOpen = 5 * hz;

  /// Khổng lồ độc ném vũng độc, Chó ba đầu phun lửa.
  static const castEvery = 6 * hz;

  void _deployBoss(BossKind kind) {
    final (:body, :side) = kind.parts(_bossHealth);
    final core = BossPart(_robotId++, 4, body, tick, kind);
    final pods = [
      if (side > 0)
        for (final c in [3, 5]) BossPart(_robotId++, c, side, tick, kind),
    ];
    mother = Mother(core, pods, kind);
    robots.addAll([core, ...pods]);
  }

  /// Sát thương trùm nhận sau điểm yếu.
  int _bossTaken(BossPart r, int amount) {
    final m = mother!;
    if (m.stagger > 0) amount = amount * 3 ~/ 2;
    final raging = m.phase == BossPhase.exposed;
    return switch (m.kind) {
      BossKind.eye => m.shut ? amount ~/ 4 : amount * 3 ~/ 2,
      // Hai đầu bên che cho đầu giữa.
      BossKind.hound when r.core && m.sides > 0 => amount ~/ 2,
      _ => r.core && raging ? amount * 2 : amount,
    };
  }

  void _hurtBoss(Mother m, BossPart part, int dealt) {
    final core = m.core;
    if (!part.core) {
      if (m.kind == BossKind.giant) {
        // Bình nằm trên lưng nên bắn bình cũng làm đau thân.
        _apply(core, dealt, null, transferred: true);
        if (part.hp <= 0) _burst(m, part);
      }
      return;
    }
    if (core.hp <= 0) {
      _fell(m);
      return;
    }
    _checkAct(m);
    if (m.kind == BossKind.eye &&
        !m.split &&
        core.hp * 100 <= core.maxHp * (bossActs ? 70 : 50)) {
      m.split = true;
      m.burstAt = tick;
      for (var i = 0; i < 6; i++) {
        _call(m, RobotType.flying, const [1, 2, 3, 5, 6, 7][i]);
      }
    }
    if (core.hp * 100 < core.maxHp * 35 ||
        bossActs && core.hp * 100 == core.maxHp * 35) {
      m.phase = BossPhase.exposed;
    }
  }

  /// Bình độc vỡ: quái đứng gần mất ba phần năm máu.
  void _burst(Mother m, BossPart pod) {
    m.burstAt = tick;
    m.burstColumn = pod.column;
    for (final r in [...robots]) {
      if (r is BossPart || r.hp <= 0 || r.submerged) continue;
      if (_near(pod, r, 2)) _apply(r, r.maxHp * 600, null);
    }
  }

  void _call(Mother m, RobotType type, int column) {
    m.produced++;
    _reinforcements.add(
      Robot(
        _robotId++,
        type,
        column,
        summoned: true,
        group: -1 - m.produced ~/ 10,
        born: tick,
        hpPercent: scenario.robotHp,
      )..distance = m.core.distance,
    );
  }

  void _bossStep(Mother m) {
    m.clock++;
    switch (m.kind) {
      case BossKind.eye:
        // Còn một phần ba máu thì giận quá, không nhắm mắt nữa.
        m.shut = m.phase != BossPhase.exposed && m.clock % eyeCycle >= eyeOpen;
      case BossKind.giant:
        if (m.clock % castEvery == 0) _toss(m);
      case BossKind.hound:
        if (m.clock % (m.act >= 2 ? 5 * hz : castEvery) == 0) _breathe(m);
      case BossKind.queen:
        break;
    }
    if (++m.productionTick == 8 * hz) {
      m.productionTick = 0;
      final type = m.kind.brood(
        air: loadout.towers.contains(TowerType.antiAir),
      );
      _call(m, type, 3);
      _call(m, type, 5);
    }
    _release();
  }

  /// Vũng độc khóa tháp gần nhất còn đang bắn.
  void _toss(Mother m) {
    final open = towers.where((t) => t.offline == 0).toList();
    if (open.isEmpty) return;
    double distance(Tower t) =>
        pow(t.column - 4, 2).toDouble() + pow(slotRow(t.slot) - m.core.y, 2);
    m.targets.clear();
    for (var i = 0; i < (m.act >= 2 ? 2 : 1) && open.isNotEmpty; i++) {
      final t = open.reduce((a, b) => distance(a) <= distance(b) ? a : b);
      t.offline = 4 * hz;
      t.venom = 4 * hz;
      m.castAt = tick;
      m.targets.add(t.slot);
      open.remove(t);
    }
  }

  /// Mỗi đầu còn sống phun một luồng lửa xuống tường.
  void _breathe(Mother m) {
    m.castAt = tick;
    m.targets.clear();
    for (final head in [m.core, ...m.pods]) {
      if (head.hp <= 0) continue;
      m.targets.add(head.column);
      _hurtWall(flame * hz, head);
    }
  }

  static const flame = 8;

  /// Đánh thẳng [damage] máu vào một con, có thể chỉ định nguồn để kiểm tra hệ số. Cho test.
  void hurt(Robot r, int damage, {Tower? source}) =>
      _apply(r, damage * 1000, source);
}
