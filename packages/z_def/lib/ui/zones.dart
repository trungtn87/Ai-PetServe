import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/progress.dart';
import '../core/game.dart';
import 'board_painter.dart' show Turret;
import 'boss_look.dart';

/// Khu của chương. Chỉ là cảnh, tính từ số chương nên không cần lưu.
enum Zone {
  factory('Nhà máy', 'Lão Rỉ Sét', 'board', Color(0x00000000)),
  cold('Kho lạnh', 'Cục Băng', 'board_cold', Color(0x4066c4ff)),
  toxic('Khu nhiễm độc', 'Bướu Độc', 'board_toxic', Color(0x4a5d7a2c)),
  forge('Lò luyện', 'Tai Lửa', 'board_forge', Color(0x4a7a3a1c)),
  hive('Hang nữ chúa', 'Lính Gác', 'board_hive', Color(0x4a7a2c7a));

  const Zone(this.label, this.chief, this.board, this.tint);
  final String label, board;

  /// Tên quái đầu đàn của khu.
  final String chief;

  /// Tên hình đứng yên, cũng là tên tấm tranh riêng của nó.
  String get chiefFrame => 'chief_$name';

  /// Lớp màu phủ lên khối thép, ô tháp và rãnh để hợp với sàn của khu.
  final Color tint;

  /// Khối thép của bản đồ nhiều đường tối hơn sàn để đường đi nổi lên.
  Color get block => switch (this) {
    factory => const Color(0xff808a9e),
    cold => const Color(0xff809ebd),
    toxic => const Color(0xff709470),
    forge => const Color(0xffa88070),
    hive => const Color(0xff946b99),
  };

  /// Tấm tranh máy móc của khu, xem `board_yard.dart`.
  String get yard => 'yard_$name';

  /// Gờ sáng quanh boong máy và đèn dưới gờ.
  Color get trim => switch (this) {
    factory => const Color(0xffe8b04a),
    cold => const Color(0xffa9d6ee),
    toxic => const Color(0xffb4d86a),
    forge => const Color(0xffe8965a),
    hive => const Color(0xffd68ac8),
  };
  Color get lamp => switch (this) {
    factory => const Color(0xffffc93a),
    cold => const Color(0xff4fe3ff),
    toxic => const Color(0xffa4ff2e),
    forge => const Color(0xffff8a1c),
    hive => const Color(0xffff5ac8),
  };

  /// Boong và máy vẽ tối hơn đường để quái nổi lên.
  Color get deck => switch (this) {
    factory => const Color(0xff70747e),
    cold => const Color(0xff7b8aa3),
    toxic => const Color(0xff7c7070),
    forge => const Color(0xff646468),
    hive => const Color(0xff686c74),
  };
  Color get rig => switch (this) {
    factory => const Color(0xff9a9aa2),
    cold => const Color(0xff94a1b8),
    toxic => const Color(0xff9c9898),
    forge => const Color(0xff9c908c),
    hive => const Color(0xff9890a2),
  };

  static Zone forGame(Game game) => game is AreaGame
      ? values[(game.run.area.region - 1) % values.length]
      : of(chapterOf(game.level));

  static Zone of(int chapter) => values[BossKind.zone(chapter)];
}

/// Tấm tranh một trận cần: sàn của khu, quái có thể ra và tháp mang theo.
Set<String> sheetsFor(Game game) {
  final mobs = {
    for (final wave in game.scenario.waves)
      for (final spawn in wave) spawn.type,
    ?game.scenario.production,
    if (game.scenario.leader > 0) RobotType.heavy,
  };
  final boss = game.scenario.boss;
  if (boss) {
    mobs.addAll([
      RobotType.soldier,
      RobotType.flying,
      RobotType.runner,
      RobotType.swarm,
      RobotType.digger,
      if (game.bossActs && !game.mad && game.bossKind == BossKind.queen)
        RobotType.larva,
    ]);
    if (chapterOf(game.level) >= 14) mobs.add(RobotType.nest);
  }
  if (mobs.contains(RobotType.nest)) mobs.add(RobotType.larva);
  if (mobs.contains(RobotType.larva)) {
    mobs.addAll([RobotType.soldier, RobotType.heavy]);
  }
  final loadout = game.loadout;
  return {
    Zone.forGame(game).board,
    if (game.scenario.lanes != null ||
        switch (game.layout) {
          MapLayout.straight || MapLayout.moat => false,
          _ => true,
        })
      Zone.forGame(game).yard,
    if (game.mission != null) 'missions',
    if (game.mission?.kind == MissionKind.hive) ...{'mob_heavy', 'mob_swarm'},
    if (game.machine != null) 'zone_machines',
    if (game.scenario.herdShare > 0) ...{
      'mob_soldier',
      for (final h in Herd.zones[BossKind.zone(chapterOf(game.level))])
        'herd_${h.name}',
    },
    for (final m in mobs) 'mob_${m.name}',
    if (game.scenario.leader > 0) Zone.forGame(game).chiefFrame,
    if (boss) game.bossKind.atlas(game.mad),
    for (final t in loadout.towers)
      if (towerTier(game.progress.level(t)) > 0 || t.ownSheet)
        'tower_${t.name}',
    ...Turret.sheets(loadout.towers),
    if (game.freeFusion)
      for (final f in game.progress.recipes)
        if (loadout.towers.contains(f.base) &&
            loadout.towers.contains(f.other)) ...{
          'fusion_${f.name}',
          ...Turret.fused(f),
        },
    if (loadout.fusion case final f?) ...{
      'fusion_${f.name}',
      ...Turret.fused(f),
    },
  };
}

extension MachineArt on ZoneMachine {
  Color get color => const [
    Color(0xffffc21f),
    Color(0xff7fe0ff),
    Color(0xff9dff3c),
    Color(0xffffa24a),
    Color(0xffff8ae0),
  ][index];
  String frame(bool running) => 'zm_${name}_${running ? 1 : 0}';
}

extension TowerSheet on TowerType {
  /// Ba tháp của 17A để cả hình cấp thấp trong tấm riêng, tấm nền không đổi.
  bool get ownSheet => index >= TowerType.seer.index;
}

/// Hình của tháp đổi ở cấp 4, 7 và 10.
int towerTier(int level) => ((level - 1) ~/ 3).clamp(0, 3);
