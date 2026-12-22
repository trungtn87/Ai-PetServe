import 'package:material_ui/material_ui.dart';

import '../core/config.dart';

/// Màu theo màn hình mẫu: nền tối kiểu bảng mạch.
abstract final class GcColors {
  static const background = Color(0xFF0A0F1C);
  static const panel = Color(0xFF131B2E);
  static const panelBorder = Color(0xFF243049);
  static const grid = Color(0xFF16203A);
  static const text = Color(0xFFE6EAF2);
  static const textMuted = Color(0xFF8A94A8);
  static const pulse = Color(0xFF22D3EE);
  static const mutation = Color(0xffdaabff);
  static const slow = Color(0xFFA78BFA);
  static const cannon = Color(0xFFFB923C);
  static const enemy = Color(0xFFFF4D6D);
  static const enemyFast = Color(0xFFFF6FA8);
  static const enemyArmored = Color(0xFFC2334F);
  static const core = Color(0xFF34D399);
  static const energy = Color(0xFFFACC15);

  static Color tower(TowerType type) => switch (type) {
    TowerType.gun => pulse,
    TowerType.coil => const Color(0xff8db8ff),
    TowerType.mortar => const Color(0xffe5ba88),
    TowerType.ice => slow,
    TowerType.cannon => cannon,
    TowerType.antiAir => core,
    TowerType.beam => energy,
  };

  static Color robot(RobotType type) => switch (type) {
    RobotType.flying => const Color(0xFFFF94E6),
    RobotType.breaker => const Color(0xFFFF7956),
    RobotType.soldier => enemy,
    RobotType.engineer => core,
    RobotType.shielder => const Color(0xff56afff),
    RobotType.digger => const Color(0xffffbf39),
    RobotType.runner => enemyFast,
    RobotType.heavy => enemyArmored,
    RobotType.swarm => const Color(0xFFFFB86C),
  };
}

/// Chữ số đều nhau để số máu, điện không nhảy.
const gcNumbers = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
