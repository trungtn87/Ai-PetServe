import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'fusion_measure.dart';
import 'phase9b_campaign_test.dart' show Strategy;

// ZM=save,normal,1 flutter test -r expanded test/machine_measure.dart
void measure(String spec) {
  final parts = spec.split(',');
  final policy = MachinePolicy.values.byName(parts[0]);
  final strategy = Strategy.values.byName(parts[1]);
  final full =
      strategy == Strategy.normal &&
      (policy == MachinePolicy.before || policy == MachinePolicy.save);
  measureFusion(
    strategy,
    Pairing.damage,
    int.parse(parts[2]),
    policy: policy,
    allChapters: true,
    far: full,
    overtime: full,
    byZone: true,
  );
}

void main() {
  final spec = Platform.environment['ZM'] ?? 'save,normal,1';
  test(
    spec,
    () => measure(spec),
    timeout: const Timeout(Duration(minutes: 40)),
  );
}
