part of 'game.dart';

enum Tactic {
  energy('Tiếp năng lượng', 'Nhận ngay 100 năng lượng.'),
  barrier('Khiên khẩn cấp', 'Thêm 150 khiên cho tường thép.'),
  mend('Vá nhanh', 'Hồi 10% máu tối đa của tường thép.'),
  focus('Dồn sức', 'nhận thêm 25% sát thương trong đợt 3.'),
  power(
    'Tăng công suất',
    'Nhân đôi năng lượng tạo ra trong 25 giây giao chiến.',
  ),
  discharge('Xả năng lượng', 'Miễn phí lần Bùng sức tiếp theo.'),
  refresh('Khởi động lại', 'Hồi ngay'),
  scout('Dò hang', 'Biết trước thời điểm và cột quái vào đợt 3.');

  const Tactic(this.label, this.detail);
  final String label, detail;
}

extension TacticalChoice on Game {
  String explain(Tactic t) => switch (t) {
    Tactic.focus => '${focusType.label} ${t.detail}',
    Tactic.refresh => '${t.detail} ${refreshSkill!.label}.',
    _ => t.detail,
  };

  bool choose(Tactic tactic) => issue(Order.tactic, 0, tactic.index);

  void _offer() {
    phase = Phase.choice;
    final counts = <RobotType, int>{};
    final waves = scoutWaves(scenario, level, plan, seed: seed);
    for (final (type, _) in waves[wave]) {
      final hittable =
          loadout.skills.contains(Skill.strike) ||
          loadout.towers.any(
            (tower) => tower != TowerType.ice && (tower.hitsAir || !type.flies),
          );
      if (!hittable) continue;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    if (counts.isNotEmpty) {
      focusType = counts.keys.reduce(
        (a, b) => counts[a]! >= counts[b]! ? a : b,
      );
    }
    final cooling = loadout.skills.where(
      (s) => cooldown(s) > 0 && (s != Skill.repair || _health < maxWall * hz),
    );
    refreshSkill = cooling.isEmpty
        ? null
        : cooling.reduce((a, b) => cooldown(a) >= cooldown(b) ? a : b);
    final futureTypes = {
      for (final group in waves.skip(wave))
        for (final spawn in group) spawn.$1,
      if (scenario.boss) ...[
        RobotType.soldier, // Thân trùm là mục tiêu mặt đất.
        if (bossKind == BossKind.queen)
          scenario.production ?? RobotType.flying
        else
          bossKind.brood(air: loadout.towers.contains(TowerType.antiAir)),
      ],
    };
    final canOverload = loadout.towers.any(
      (tower) => switch (tower) {
        TowerType.gun || TowerType.beam || TowerType.coil => true,
        TowerType.antiAir => futureTypes.any((t) => t.flies),
        _ => futureTypes.any((type) => !type.flies),
      },
    );
    final pool = Tactic.values
        .where(
          (t) => switch (t) {
            Tactic.focus => counts.isNotEmpty,
            Tactic.mend => _health < maxWall * hz,
            Tactic.refresh => refreshSkill != null,
            Tactic.discharge => canOverload,
            _ => true,
          },
        )
        .toList();
    eligible = List.unmodifiable(pool);
    draw(pool, tacticSeed ?? seed, level);
    choices = List.unmodifiable(pool.take(3));
  }

  static void draw(List<Tactic> pool, int seed, int level) {
    SeededRng(seed ^ (level * 7919)).shuffle(pool);
  }

  void _select(Tactic selected) {
    tactic = selected;
    switch (selected) {
      case Tactic.energy:
        energy += 100;
      case Tactic.barrier:
        _barrier += 150 * hz;
      case Tactic.mend:
        _heal(maxWall * hz ~/ 10);
      case Tactic.focus:
        break;
      case Tactic.power:
        _powerSeconds = 25;
      case Tactic.discharge:
        _freeOverload = true;
      case Tactic.refresh:
        cooldowns[refreshSkill!] = 0;
      case Tactic.scout:
        _prepareWave(wave);
        // Khóa cánh đã dự báo, kể cả khi người chơi dời tháp sau đó.
        final preview = <ForecastSpawn>[];
        for (final s in _pending) {
          final column = s.mutation == Mutation.scatter
              ? _spread(
                  s.column,
                  preview.reversed
                      .takeWhile((r) => s.tick - r.tick <= hz * 2)
                      .map((r) => r.column),
                )
              : _entry(s);
          final (type, herd) = Herd.choose(
            chapterOf(level),
            scenario.herdShare,
            wave + 1,
            preview.length + 1,
            s.type,
          );
          preview.add((tick: s.tick, column: column, type: type, herd: herd));
        }
        forecast = List.unmodifiable(preview);
    }
    _intermission();
  }
}
