part of 'game.dart';

enum MissionKind {
  truck(
    'Hộ tống xe',
    'Quái gặp xe sẽ dừng lại cắn. Dựng tháp dọc đường xe đi.',
  ),
  drill('Giữ máy khoan', 'Máy khoan đứng yên giữa sân. Dựng tháp che chỗ đó.'),
  hive('Phá ổ', 'Phá ổ trong 40 giây, không thì nó nở thành Gã khổng lồ.'),
  thief(
    'Chặn kẻ trộm',
    'Nó lấy lõi rồi chạy ngược lên. Hạ nó trước khi thoát.',
  );

  const MissionKind(this.label, this.hint);
  final String label, hint;
}

MissionKind? missionAt(int level) {
  final chapter = chapterOf(level);
  if (chapter < 6) return null;
  return switch (stageOf(level)) {
    2 => MissionKind.values[chapter % 4],
    4 => MissionKind.values[(chapter + 2) % 4],
    _ => null,
  };
}

extension CampaignMission on Scenario {
  MissionKind? missionFor(int level) =>
      lanes == null || boss || eased.contains('mission')
      ? null
      : missionAt(level);
}

enum MissionRole { hive, thief, carrier }

class Mission {
  Mission(this.kind, this.path, this.waves, int wall, int chapter)
    : maxHealth = switch (kind) {
        MissionKind.truck => wall * hz ~/ 2,
        MissionKind.drill => wall * hz * (chapter >= 61 ? 34 : 25) ~/ 100,
        _ => 0,
      } {
    if (kind == MissionKind.drill) {
      travel = path.lastIndexWhere((c) => c.row == 8) * units + units ~/ 2;
    }
    if (maxHealth > 0) _locate();
  }

  static const leg = 18 * hz, incubation = 40 * hz;
  final MissionKind kind;
  final List<Cell> path;
  final int waves, maxHealth;
  // Như tường, giữ phần lẻ theo 1/hz máu.
  late int health = maxHealth;
  int travel = 0, lost = 0, destroyed = 0, hatched = 0;
  double x = 0, y = 0;
  int direction = 0, _biters = 0;
  Robot? target, wreck;
  int destroyedAt = -100;
  int get percent => maxHealth == 0 ? 0 : (health * 100 / maxHealth).ceil();
  bool get arrived => travel == path.length * units;
  bool get failed => maxHealth > 0 && health <= 0 || lost == 3;
  bool get good => switch (kind) {
    MissionKind.truck || MissionKind.drill => health * 2 >= maxHealth,
    MissionKind.hive => destroyed == 3,
    MissionKind.thief => lost == 0,
  };
  String get failure => switch (kind) {
    MissionKind.truck => 'Xe đã hỏng',
    MissionKind.drill => 'Máy khoan đã hỏng',
    MissionKind.thief => 'Đã mất cả 3 lõi',
    MissionKind.hive => 'Tường thép đã vỡ',
  };
  String result(bool won) => failed
      ? failure
      : !won
      ? '${kind.label} · Chưa xong'
      : switch (kind) {
          MissionKind.truck => 'Xe tới nơi, còn $percent%',
          MissionKind.drill => 'Đào xong $waves mẻ, máy còn $percent%',
          MissionKind.hive => 'Đã phá $destroyed/3 ổ · Đã nở $hatched',
          MissionKind.thief => 'Giữ được ${3 - lost}/3 lõi',
        };

  void _locate() {
    final along = travel - units ~/ 2;
    final index = (along ~/ units).clamp(0, path.length - 1);
    final cell = path[index];
    final next = index + 1 < path.length ? path[index + 1] : null;
    direction = along < 0 || next == null ? 0 : next.column - cell.column;
    final part = (along - index * units) / units;
    x = cell.column + direction * part;
    y = cell.row - .5 + (direction == 0 ? part : 0);
  }

  // Đếm từ lúc vào đợt, không dùng nhịp toàn trận vì có thể bỏ nghỉ.
  void _move(Game g) {
    _biters = 0;
    if (kind != MissionKind.truck || g.wave < 2) return;
    final elapsed = (g.wave - 2) * leg + min(leg, g.waveTick + 1);
    travel = path.length * units * elapsed ~/ ((waves - 1) * leg);
    _locate();
  }

  bool _bite(Robot r) {
    if (maxHealth == 0 ||
        kind == MissionKind.truck && (travel == 0 || arrived) ||
        r.biteTicks >= 3 * hz ||
        r.type.flies ||
        r.submerged ||
        r.prone ||
        r.touched ||
        r.distance >= end ||
        (x - r.x).abs() > .7 ||
        (y - r.y).abs() > .8) {
      return false;
    }
    if (_biters >= 4) {
      r.biteTicks = 3 * hz;
      return false;
    }
    _biters++;
    if (r.frozen > 0) return true;
    r.biteTicks++;
    health = max(0, health - r.type.dps * (r.leader ? 3 : 1));
    return true;
  }

  bool _waiting(Game g) =>
      g.wave >= 2 &&
      switch (kind) {
        MissionKind.truck => g.waveTick < leg,
        MissionKind.thief => g.waveTick < 8 * hz,
        _ => false,
      };

  void _spawn(Game g) {
    final hive = kind == MissionKind.hive;
    final lanes = g.scenario.lanes!.lanes;
    final route =
        lanes[(g.level + (hive ? g.wave ~/ 2 : g.wave)) % lanes.length];
    final factor = hive
        ? 5.5
        : chapterOf(g.level) >= 61
        ? 2.8
        : 4;
    final r = Robot(
      g._robotId++,
      RobotType.heavy,
      route.first.column,
      born: g.tick,
      summoned: true,
      health: (RobotType.heavy.hp * g.waveHealth / 100 * factor).round(),
    )..path = route;
    int start = 0;
    if (hive) {
      final spots = [
        for (final (i, c) in route.indexed)
          if (c.row >= 6 && c.row <= 9) i,
      ];
      start = spots[(g.level * 7 + g.wave) % spots.length] * units + units ~/ 2;
    }
    r.follow(start);
    r.role = hive ? MissionRole.hive : MissionRole.thief;
    g.robots.add(r);
    target = r;
  }

  void _afterTick(Game g) {
    if (kind == MissionKind.thief && g.wave >= 2 && g.waveTick == 8 * hz) {
      _spawn(g);
    }
    final hive = target;
    if (hive == null || hive.role != MissionRole.hive || hive.hp <= 0) return;
    final age = g.tick - hive.born;
    if (age % (5 * hz) != 0) return;
    g.robots.add(
      Robot(
        g._robotId++,
        RobotType.swarm,
        hive.column,
        born: g.tick,
        summoned: true,
        group: -1,
        hpPercent: g.waveHealth,
      )..trail(hive),
    );
    if (age >= incubation) {
      hatched++;
      hive.role = null;
      target = null;
    }
  }

  void _run(Robot r, int delta) {
    if (r.role == MissionRole.thief) {
      final turn = r.goal - units ~/ 4;
      r.follow(min(turn, r.travel + delta));
      if (r.travel == turn) r.role = MissionRole.carrier;
    } else {
      r.follow(max(0, r.travel - delta));
      if (r.travel == 0) {
        lost++;
        r.hp = 0;
        r.deathSeen = true;
        target = null;
      }
    }
  }

  void _fallen(Robot r, int tick) {
    if (r.role == MissionRole.hive) {
      destroyed++;
      wreck = r;
      destroyedAt = tick;
    }
    target = null;
  }
}

/// Chỉ đổi ưu tiên bằng lệnh để bản phát lại dùng cùng cách ngắm.
class MissionOrders {
  final _saved = <Tower, (Priority, int?)>{};
  void think(Game g) {
    final target = g.mission?.target;
    if (target == null && _saved.isEmpty) return;
    _saved.removeWhere((t, _) => !g.towers.contains(t));
    for (final t in g.towers) {
      if (target != null && target.hp > 0 && t.covers(target)) {
        final previous = (t.priority, t.focus);
        if (t.focus != target.id && g.aim(t.slot, Priority.focus, target.id)) {
          _saved.putIfAbsent(t, () => previous);
        }
      } else if (_saved.remove(t) case final previous?) {
        g.aim(t.slot, previous.$1, previous.$2);
      }
    }
  }
}
