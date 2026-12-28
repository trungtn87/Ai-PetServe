part of 'game.dart';

/// Một cách đánh của máy chỉ huy: mang đội nào và xây tháp nào trước.
typedef BattlePlan = ({Loadout kit, int lead});

/// Máy chỉ huy đánh lại bài chiến dịch đã thắng để kiếm linh kiện.
///
/// Trận chạy đúng luật và cùng hạt giống như trận thật, nên máy đánh thử vài
/// cách trong đầu rồi mới ra trận bằng cách thắng được.
class Deputy {
  Deputy(this.progress, this.scenario, this.level);
  final Progress progress;
  final Scenario scenario;
  final int level;

  static const tries = 24;

  /// Các cách đánh theo thứ tự nên thử.
  late final List<BattlePlan> plans = () {
    final air = scenario.enemies.any((r) => r.flies);
    final plans = <BattlePlan>[], seen = <String>{};
    void add(Loadout kit, int lead) {
      if (!kit.legal(progress, scenario.limit)) return;
      final key = SiegeCommander._plan(kit, lead).join(',');
      if (seen.add(key)) plans.add((kit: kit, lead: lead));
    }

    Loadout team({TowerType? star, bool coverAir = false}) => SiegeRun.team(
      progress,
      limit: scenario.limit,
      air: coverAir,
      merge: false,
      star: star,
    );
    // Thử cả đội dùng điện và laser chống bay để dành khe cho độc.
    add(team(coverAir: air), 0);
    add(team(), 0);
    if (progress.owns(TowerType.spore)) {
      add(team(star: TowerType.spore), 2);
      const four = {
        TowerType.gun,
        TowerType.cannon,
        TowerType.antiAir,
        TowerType.spore,
      };
      if (progress.opened.containsAll(four)) {
        add(
          Loadout(
            towers: four,
            skills: team().skills,
            modules: progress.defaultsFor(four),
          ),
          0,
        );
      }
    }
    // Đội gọn lặp lại tháp chủ lực ở nhiều ô. Giữ cả phương án
    // chống bay và làm chậm khi ba đợt cuối có nhiều máu.
    if (ZoneMachine.at(chapterOf(level)) != null) {
      for (final towers in [
        {TowerType.gun, TowerType.cannon, TowerType.antiAir},
        if (scenario.missionFor(level) == MissionKind.drill)
          {TowerType.spore, TowerType.ice},
        if (scenario.boss) {TowerType.gun, TowerType.ice},
        if (scenario.boss) {TowerType.gun, TowerType.coil},
        {TowerType.gun, TowerType.antiAir, TowerType.seer},
        {TowerType.gun, TowerType.ice, TowerType.seer},
      ]) {
        if (!progress.opened.containsAll(towers)) continue;
        add(
          Loadout(
            towers: towers,
            skills: team().skills,
            modules: progress.defaultsFor(towers),
          ),
          0,
        );
      }
    }
    for (final lead in [1, 0, 2]) {
      for (final star in <TowerType?>[null, ...progress.opened]) {
        add(team(star: star, coverAir: air), lead);
      }
    }
    return plans.take(tries).toList();
  }();

  Game open(BattlePlan plan, {bool effects = false}) => Game(
    scenario,
    seed: 1,
    battleModules: true,
    freeFusion: true,
    doctrines: progress.command.doctrines,
    zoneMachines: true,
    missions: scenario.missionFor(level) != null,
    bossActs: scenario.boss,
    level: level,
    effects: effects,
    progress: progress,
    loadout: plan.kit,
  );

  static SiegeCommander command(Game game, BattlePlan plan) =>
      SiegeCommander(game, lead: plan.lead);

  /// Đánh thử [plan] tới cuối, trả về máu tường còn lại theo phần nghìn.
  int rehearse(BattlePlan plan) {
    final g = open(plan), c = command(g, plan)..think();
    g.start();
    while (!g.over && g.tick < 1200 * hz) {
      c.think();
      g.step();
      if (g.phase == Phase.choice) c.think();
    }
    return g.phase == Phase.won ? max(1, g.wall * 1000 ~/ g.maxWall) : 0;
  }
}
