import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/progress.dart';
import '../core/game.dart';
import 'boss_look.dart';

/// Khu của chương. Chỉ là cảnh, tính từ số chương nên không cần lưu.
enum Zone {
  factory('Nhà máy', 'board', Color(0x00000000)),
  cold('Kho lạnh', 'board_cold', Color(0x4066c4ff)),
  toxic('Khu nhiễm độc', 'board_toxic', Color(0x4a5d7a2c)),
  forge('Lò luyện', 'board_forge', Color(0x4a7a3a1c)),
  hive('Hang nữ chúa', 'board_hive', Color(0x4a7a2c7a));

  const Zone(this.label, this.board, this.tint);
  final String label, board;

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

  static Zone of(int chapter) => switch (chapter) {
    < 4 => factory,
    < 6 => cold,
    < 8 => toxic,
    < 11 => forge,
    11 => hive,
    _ => values[(chapter - 12) % values.length],
  };
}

/// Tấm tranh một trận cần: sàn của khu, quái có thể ra và tháp mang theo.
Set<String> sheetsFor(Game game) {
  final mobs = {
    for (final wave in game.scenario.waves)
      for (final spawn in wave) spawn.type,
    ?game.scenario.production,
  };
  final boss = game.scenario.boss;
  if (boss) {
    mobs.addAll([
      RobotType.soldier,
      RobotType.flying,
      RobotType.runner,
      RobotType.swarm,
      RobotType.digger,
    ]);
    if (chapterOf(game.level) >= 14) mobs.add(RobotType.nest);
  }
  if (mobs.contains(RobotType.nest)) mobs.add(RobotType.larva);
  if (mobs.contains(RobotType.larva)) {
    mobs.addAll([RobotType.soldier, RobotType.heavy]);
  }
  final loadout = game.loadout;
  return {
    Zone.of(chapterOf(game.level)).board,
    for (final m in mobs) 'mob_${m.name}',
    if (boss) game.bossKind.sheet,
    for (final t in loadout.towers)
      if (towerTier(game.progress.level(t)) > 0) 'tower_${t.name}',
    if (loadout.fusion case final f?) 'fusion_${f.name}',
  };
}

/// Hình của tháp đổi ở cấp 4, 7 và 10.
int towerTier(int level) => ((level - 1) ~/ 3).clamp(0, 3);
