import 'package:material_ui/material_ui.dart';

import '../core/config.dart' as config show Element;
import '../core/config.dart' hide Element;

abstract final class GcColors {
  static const background = Color(0xff0b1422);
  static const panel = Color(0xff182b40);
  static const panelBorder = Color(0xff324d65);
  static const deck = Color(0xff203650);
  static const floor = Color(0xff344e68);
  static const stone = Color(0xff8b98a6);
  static const text = Color(0xffeff7ff);
  static const textMuted = Color(0xffb8cbde);
  static const pulse = Color(0xffa8ec4a);
  static const mutation = Color(0xffe3a6ff);
  static const slow = Color(0xff74d2ff);
  static const cannon = Color(0xfff5ab66);
  static const enemy = Color(0xffff7a66);
  static const enemyFast = Color(0xffff967f);
  static const enemyArmored = Color(0xff5f8a3a);
  static const core = Color(0xff60e9ce);
  static const energy = Color(0xffffc45c);

  // Thép của nút, thẻ và thanh trên trong trận.
  static const steelTop = Color(0xff23394f), steelBottom = Color(0xff142538);
  static const selected = [Color(0xff204b53), Color(0xff133339)];
  static const cardTop = Color(0xffeef3f8), cardBottom = Color(0xffc3ced9);
  static const ink = Color(0xff0b1929), edge = Color(0xff071321);
  static const amberTop = Color(0xffffda81), amberBottom = Color(0xffffba4b);
  static const amber = [amberTop, amberBottom], steel = [steelTop, steelBottom];
  static const card = [cardTop, cardBottom];
  static const tealTop = Color(0xff1b827e), tealBottom = Color(0xff10545b);

  static Color tower(TowerType type) => element(type.element);

  static Color element(config.Element e) => switch (e) {
    config.Element.cay => pulse,
    config.Element.dat => cannon,
    config.Element.nuoc => slow,
    config.Element.gio => const Color(0xff5cf0e4),
    config.Element.anhSang => energy,
    config.Element.sam => const Color(0xffcbb2ff),
    config.Element.doc => const Color(0xffc98aff),
    config.Element.lua => const Color(0xffff8550),
  };

  static Color robot(RobotType type) => switch (type) {
    RobotType.soldier => const Color(0xff9a5ab8),
    RobotType.runner => const Color(0xffe08040),
    RobotType.heavy => const Color(0xff5f9a3c),
    RobotType.swarm => const Color(0xffd84a80),
    RobotType.flying => const Color(0xffe0566a),
    RobotType.breaker => const Color(0xffd8bd8a),
    RobotType.engineer => const Color(0xff4fe0a8),
    RobotType.shielder => const Color(0xff4fb4e6),
    RobotType.digger => const Color(0xff9c7450),
    RobotType.nest => const Color(0xffdcf04a),
    RobotType.larva => const Color(0xffffe9c2),
    RobotType.moth => const Color(0xff9488dc),
    RobotType.worm => const Color(0xffb06038),
  };
}

/// Chữ số đều nhau để số máu, năng lượng không nhảy.
const gcNumbers = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

extension WeatherIcon on Weather {
  IconData get icon => switch (this) {
    Weather.clear => Icons.wb_sunny_outlined,
    Weather.sun => Icons.wb_sunny,
    Weather.rain => Icons.water_drop,
    Weather.wind => Icons.air,
    Weather.fog => Icons.foggy,
  };
}

IconData mapIcon(BattleMap map) => switch (map) {
  LaneMap(:final kind) => switch (kind) {
    LaneKind.snake => Icons.route,
    LaneKind.curves || LaneKind.folds => Icons.alt_route,
    LaneKind.three || LaneKind.four => Icons.view_column_outlined,
    LaneKind.merge || LaneKind.mergeThree => Icons.merge,
    LaneKind.split => Icons.call_split,
    LaneKind.cross => Icons.shuffle,
    LaneKind.loop => Icons.loop,
  },
  final MapLayout layout => switch (layout) {
    MapLayout.straight => Icons.horizontal_rule,
    MapLayout.twoGates => Icons.call_split,
    MapLayout.funnel => Icons.filter_alt_outlined,
    MapLayout.threeGates => Icons.view_column_outlined,
    MapLayout.moat => Icons.water,
    MapLayout.bend => Icons.turn_right,
  },
  _ => Icons.map_outlined,
};

/// Màu vạch dẫn của từng đường, dùng chung cho bàn chơi và màn trinh sát.
const laneColors = [
  Color(0xffffd04a),
  Color(0xff5cd6ff),
  Color(0xffff8ac8),
  Color(0xff96f082),
];
