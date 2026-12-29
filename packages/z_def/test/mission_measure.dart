// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/game.dart';

import 'fusion_measure.dart';
import 'phase9_campaign_test.dart' show player;
import 'phase9b_campaign_test.dart' show Strategy;

// MISSION=on,normal,1 flutter test --no-pub -r expanded test/mission_measure.dart
// Đổi on thành off để đối chứng, hoặc nofocus để bỏ ưu tiên ngắm.
void main() {
  final [mode, team, seed] = Platform.environment['MISSION']!.split(',');
  test('Bài có việc khác · $team · $mode · $seed', () {
    player
      ..missions = mode != 'off'
      ..focusMission = mode != 'nofocus';
    final reports = measureFusion(
      Strategy.values.byName(team),
      Pairing.damage,
      int.parse(seed),
      far: true,
      allChapters: true,
      overtime: false,
      onBattle: (g, attempt, parts) {
        final m = g.mission;
        final kind = g.scenario.missionFor(g.level)?.name ?? '-';
        print(
          'MISSION $mode $team $seed ${g.level} $attempt $kind ${g.stars} '
          '$parts ${g.tick} ${m?.failed == true ? 1 : 0} '
          '${g.stars > 0 && m?.good == true ? 1 : 0} ${m?.hatched ?? 0}',
        );
      },
    );
    for (final report in reports) {
      expect(report.stuck, isEmpty);
    }
  }, timeout: const Timeout(Duration(minutes: 25)));
}
