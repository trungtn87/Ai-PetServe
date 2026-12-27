import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/game.dart';

import '../tool/area_balance.dart' show sampleTeam;

void main() {
  test('Đội tự chọn luôn hợp lệ và có tháp chống bay khi đã mở', () {
    for (var stage = 0; stage < 4; stage++) {
      final p = sampleTeam(stage), team = SiegeRun.team(p);
      expect(team.allowed(p, catalog), isTrue, reason: 'Mức $stage');
      expect(team.size, lessThanOrEqualTo(p.towerLimit));
      expect(
        team.towers.contains(TowerType.antiAir),
        p.owns(TowerType.antiAir),
      );
    }
  });
}
