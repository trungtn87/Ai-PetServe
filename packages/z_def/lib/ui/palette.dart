import 'package:material_ui/material_ui.dart';

import '../core/config.dart' as config show Element;
import '../core/config.dart' hide Element;

abstract final class GcColors {
  static const background = Color(0xff101c19);
  static const panel = Color(0xff1d3029);
  static const panelBorder = Color(0xff41594a);
  static const grid = Color(0xff172720);
  static const soil = Color(0xff533d30);
  static const grass = Color(0xff294832);
  static const stone = Color(0xff796e60);
  static const text = Color(0xfffff9e9);
  static const textMuted = Color(0xffbccbbd);
  static const pulse = Color(0xffacec78);
  static const mutation = Color(0xffe8b4ff);
  static const slow = Color(0xff75cfff);
  static const cannon = Color(0xfff3b175);
  static const enemy = Color(0xffff8974);
  static const enemyFast = Color(0xffffaa8e);
  static const enemyArmored = Color(0xff45405c);
  static const core = Color(0xff67e8ae);
  static const energy = Color(0xffffd567);

  static Color tower(TowerType type) => switch (type.element) {
    config.Element.cay => pulse,
    config.Element.dat => cannon,
    config.Element.nuoc => slow,
    config.Element.gio => const Color(0xff61f2dd),
    config.Element.anhSang => energy,
    config.Element.sam => const Color(0xffc6adff),
    config.Element.doc => const Color(0xffce92ff),
    config.Element.lua => const Color(0xffff805e),
  };

  static Color robot(RobotType type) => switch (type) {
    RobotType.nest => const Color(0xffd28d50),
    RobotType.larva => const Color(0xfffff6df),
    RobotType.moth => const Color(0xffb9bac7),
    RobotType.worm => const Color(0xff86c954),
    RobotType.flying => energy,
    RobotType.breaker => const Color(0xffffe6b3),
    RobotType.soldier => enemy,
    RobotType.engineer => core,
    RobotType.shielder => const Color(0xffff534b),
    RobotType.digger => const Color(0xffde935f),
    RobotType.runner => const Color(0xffe7a050),
    RobotType.heavy => enemyArmored,
    RobotType.swarm => const Color(0xffffdeb0),
  };
}

/// Chữ số đều nhau để số máu, nhựa sống không nhảy.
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

extension MapIcon on MapLayout {
  IconData get icon => switch (this) {
    MapLayout.straight => Icons.horizontal_rule,
    MapLayout.twoGates => Icons.call_split,
    MapLayout.funnel => Icons.filter_alt_outlined,
    MapLayout.threeGates => Icons.view_column_outlined,
    MapLayout.moat => Icons.water,
    MapLayout.bend => Icons.turn_right,
  };
}
