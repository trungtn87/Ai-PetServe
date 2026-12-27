// Chạy riêng bằng flutter test test/machine_report.dart -r expanded.
import 'package:flutter_test/flutter_test.dart';

import 'fusion_measure.dart';
import 'phase9b_campaign_test.dart' show Strategy;

void main() {
  for (final seed in [1, 2, 3]) {
    for (final timing in Timing.values) {
      for (final far in [
        false,
        if (timing == Timing.previous || timing == Timing.save) true,
      ]) {
        test('Thường · $timing · xa $far · hạt $seed', () {
          final samples = measureFusion(
            Strategy.normal,
            Pairing.damage,
            seed,
            far: far,
            timing: timing,
            overtime:
                !far && (timing == Timing.previous || timing == Timing.save),
          );
          if (timing == Timing.save) {
            for (final sample in samples) {
              expect(sample.stuck, isEmpty);
            }
          }
        }, timeout: const Timeout(Duration(minutes: 25)));
      }
    }
    for (final strategy in [Strategy.fixed, Strategy.skilled]) {
      test('$strategy · hạt $seed', () {
        for (final sample in measureFusion(
          strategy,
          Pairing.damage,
          seed,
          overtime: false,
        )) {
          expect(sample.stuck, isEmpty);
        }
      }, timeout: const Timeout(Duration(minutes: 25)));
    }
  }
}
