part of 'game.dart';

/// Cách chọn đội dùng cho Máy đánh giúp và chi phí quái ở bản đồ khu.
abstract final class SiegeRun {
  static int _cost(RobotType t) => switch (t) {
    RobotType.swarm => 150,
    RobotType.heavy => 480,
    RobotType.nest => 320,
    RobotType.worm => 520,
    RobotType.larva => 90,
    RobotType.runner => 50,
    RobotType.flying || RobotType.moth => 75,
    _ => t.hp,
  };

  /// Đội tự chọn: đủ tháp chống bay, phần còn lại ưu tiên cấp cao. Bài chiến
  /// dịch đưa thêm giới hạn tháp và cho biết có quái bay hay không.
  static Loadout team(
    Progress p, {
    TowerLimit? limit,
    bool air = true,
    bool merge = true,
    TowerType? star,
  }) {
    final open = p.opened;
    double worth(TowerType t) =>
        (t == star ? 100 : 0) +
        p.level(t) * 1.0 +
        p.rounds(t) * .6 +
        (p.apex.containsKey(t) ? 3 : 0) +
        p.refinement(t) * .3 +
        switch (t) {
          TowerType.gun => 2.5,
          TowerType.cannon => 3,
          TowerType.beam || TowerType.coil => 2,
          TowerType.mortar => 1.5,
          TowerType.spore => 1,
          TowerType.seer || TowerType.jar || TowerType.kennel => 1.5,
          TowerType.ice => .5,
          _ => 0,
        };
    final ranked = open.toList()
      ..sort((a, b) {
        final d = worth(b).compareTo(worth(a));
        return d != 0 ? d : a.index.compareTo(b.index);
      });
    final recipes =
        p.recipes
            .where(
              (f) => merge && p.hasParents(f) && f.allowed(limit, const {}),
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    final fusion = recipes.isEmpty
        ? null
        : recipes.reduce(
            (a, b) =>
                worth(a.base) + worth(a.other) >= worth(b.base) + worth(b.other)
                ? a
                : b,
          );
    final room = p.towerLimit - (fusion == null ? 0 : 1);
    final towers = <TowerType>[];
    for (final t in [
      if (air && open.contains(TowerType.antiAir)) TowerType.antiAir,
      for (final t in ranked)
        if (t != TowerType.antiAir) t,
    ]) {
      final next = {...towers, t};
      final fits = fusion == null
          ? limit?.allows(next) ?? true
          : fusion.allowed(limit, next);
      if (towers.length < room && fits) towers.add(t);
    }
    final modules = <TowerType, String>{};
    for (final t in towers) {
      final own = Module.values.where(
        (m) => m.owner == t && (p.modules[m.name] ?? 0) > 0,
      );
      if (own.isEmpty) continue;
      modules[t] = own
          .reduce((a, b) => p.modules[a.name]! >= p.modules[b.name]! ? a : b)
          .name;
    }
    return Loadout(
      fusion: fusion,
      towers: towers,
      skills: [
        for (final s in Skill.values)
          if (skillUnlock[s] == 0 || p.stars.containsKey(skillUnlock[s])) s,
      ].take(2),
      modules: modules,
    );
  }
}

/// Máy chỉ huy: xây, nâng, dùng kỹ năng và Bùng sức bằng đúng các lệnh của
/// người chơi, mỗi giây một lượt nghĩ.
class SiegeCommander {
  /// [lead] xoay thứ tự xây để thử cách đánh khác.
  SiegeCommander(
    this.game, {
    int lead = 0,
    this.focusBoss = true,
    this.focusMission = true,
  }) : plan = _plan(game.loadout, lead);
  final Game game;
  final List<TowerType> plan;
  final bool focusBoss, focusMission;
  final _missionOrders = MissionOrders();
  final _orders = BossOrders();
  int _last = -1000;

  static List<TowerType> _plan(Loadout kit, int lead) {
    final own = kit.towers.toList();
    final order = [
      for (final t in const [
        TowerType.gun,
        TowerType.cannon,
        TowerType.beam,
        TowerType.coil,
        TowerType.mortar,
        TowerType.spore,
        TowerType.jar,
        TowerType.kennel,
        TowerType.vine,
        TowerType.swamp,
      ])
        if (own.contains(t)) t,
    ];
    // Mắt thần và Súng băng chỉ trợ lực nên mỗi loại một tháp là đủ.
    if (order.isEmpty) return own;
    final turn = lead % order.length;
    final strike = [...order.skip(turn), ...order.take(turn)];
    final a = strike.first, b = strike.length > 1 ? strike[1] : a;
    return [
      a,
      b,
      if (own.contains(TowerType.antiAir)) TowerType.antiAir,
      ...strike.skip(2),
      if (own.contains(TowerType.seer)) TowerType.seer,
      if (own.contains(TowerType.ice)) TowerType.ice,
      a,
      b,
      ...strike.skip(2),
      a,
      b,
    ];
  }

  /// Trả về true khi vừa ra lệnh.
  bool think() {
    final g = game;
    if (g.phase == Phase.choice) return g.choose(g.choices.first);
    if (g.over || g.tick - _last < hz && g.fighting) return false;
    _last = g.tick;
    final before = g.commands.length;
    _build();
    if (g.fighting) {
      if (focusMission && g.mission != null) _missionOrders.think(g);
      if (focusBoss && g.bossActs) _orders.think(g);
      _skills();
      g.useMachine();
      _upgrade();
      _surge();
      if (g.fusionOpen && !g.surgeOpen && g.towers.length == g.seats.length) {
        if (g.mergeWeakest()) _build();
      }
    }
    return g.commands.length != before;
  }

  void _build() {
    final g = game;
    for (final slot in g.seats) {
      if (g.at(slot) != null) continue;
      if (g.canBuildFusion && g.towers.isNotEmpty) {
        if (!g.buildFusion(slot)) return;
        continue;
      }
      final left = [...plan];
      for (final t in g.towers) {
        if (g.freeFusion || t.fusion == null) left.remove(t.type);
      }
      final type = left.firstOrNull ?? plan.first;
      if (!g.build(slot, type)) return;
      if (type == TowerType.gun) g.aim(slot, Priority.danger);
    }
  }

  /// Mắt chúa đang nhắm thì để dành đòn mạnh cho lúc nó mở mắt.
  bool get _wait => game.mother?.shut ?? false;

  void _skills() {
    final g = game;
    if (g.wall * 100 < g.maxWall * 75) g.cast(Skill.repair);
    if (g.robots.any((r) => r.row >= 10)) g.cast(Skill.emp);
    if (g.loadout.skills.contains(Skill.strike) &&
        g.airCooldown == 0 &&
        (!_wait || g.robots.any((r) => r.row >= 11))) {
      final scores = List.filled(wallRow, 0);
      final power = g.stats(Skill.strike).power;
      for (final r in g.robots) {
        scores[r.row] += min(r.hp, power);
      }
      final best = scores.reduce(max);
      if (best >= power * 2 || scores[13] > 0) g.strike(scores.indexOf(best));
    }
  }

  void _upgrade() {
    final g = game;
    if (g.towers.length < g.seats.length) return;
    for (final rank in const [1, 2]) {
      for (final t in g.towers) {
        if (t.battleLevel != rank) continue;
        if (!g.upgrade(t.slot)) return;
      }
    }
  }

  void _surge() {
    final g = game;
    final done =
        g.towers.length == g.seats.length &&
        g.towers.every((t) => t.battleLevel == 3);
    final danger = g.robots.any((r) => r.remaining < units * 3);
    if (g.surgeOpen && done) {
      if (g.surgePick case final t?) g.surge(t.slot);
      if (g.surgeOpen && !danger) return;
    }
    if (!done && !danger && g.energy < 220) return;
    if (_wait && !danger) return;
    for (final t in [...g.towers]) {
      if (!g.fighting || g.energy < g.overloadPrice) return;
      if (t.cooldown == 0 && g.robots.any(t.covers)) g.overload(t.slot);
    }
  }
}
