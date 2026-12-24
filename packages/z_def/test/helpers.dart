import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/game.dart';

String packageRoot() =>
    File('assets/config.json').existsSync() ? '.' : 'packages/z_def';
Scenario loadScenario() => Scenario.parse(
  File('${packageRoot()}/assets/config.json').readAsStringSync(),
);

Scenario singleSoldierWaves() => Scenario(
  List.filled(4, [(tick: 0, column: 2, type: RobotType.soldier)]),
  10,
  loadScenario().rewards,
);

extension Steps on Game {
  void steps(int ticks) {
    for (var i = 0; i < ticks; i++) {
      step();
    }
  }
}

List<Scenario> loadChapter() => [
  for (var i = 1; i <= 5; i++)
    Scenario.parse(
      File('${packageRoot()}/assets/levels/bai_$i.json').readAsStringSync(),
    ),
];

List<Chapter> loadTemplates({bool classic = false, bool maps = true}) =>
    Chapter.parse(
      File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
      classic: classic,
      maps: maps,
    );
