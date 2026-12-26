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
    final kits = <Loadout>[], seen = <String>{};
    void add({bool merge = true, TowerType? star, bool? prioritizeAir}) {
      final kit = SiegeRun.team(
        progress,
        limit: scenario.limit,
        air: prioritizeAir ?? air,
        merge: merge,
        star: star,
      );
      final key = '${kit.fusion?.name} ${kit.towers.map((t) => t.name)}';
      if (kit.legal(progress, scenario.limit) && seen.add(key)) kits.add(kit);
    }

    add();
    if (progress.recipes.isNotEmpty) add(merge: false);
    for (final t in progress.opened) {
      if (t != TowerType.antiAir) add(merge: false, star: t);
    }
    // Đầu trận chưa có module. Thử thêm đội dọn bầy đi đất nếu
    // Tia laser hoặc Cột điện có thể lo phần quái bay.
    if (air &&
        (progress.owns(TowerType.beam) || progress.owns(TowerType.coil))) {
      for (final t in [TowerType.spore, TowerType.jar]) {
        if (progress.owns(t)) add(merge: false, star: t, prioritizeAir: false);
      }
    }
    return <BattlePlan>[
      for (var lead = 0; lead < 3; lead++)
        for (final kit in kits) (kit: kit, lead: lead),
    ].take(tries).toList();
  }();

  Game open(BattlePlan plan, {bool effects = false}) => Game(
    scenario,
    seed: 1,
    battleModules: true,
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
