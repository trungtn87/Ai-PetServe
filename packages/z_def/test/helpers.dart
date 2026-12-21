import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';

String packageRoot() =>
    File('assets/config.json').existsSync() ? '.' : 'packages/z_def';
Scenario loadScenario() => Scenario.parse(
  File('${packageRoot()}/assets/config.json').readAsStringSync(),
);

extension Steps on Game {
  void steps(int ticks) {
    for (var i = 0; i < ticks; i++) {
      step();
    }
  }
}
