import 'package:flutter_test/flutter_test.dart';

import 'herds_campaign_test.dart' show compare;
import 'phase9b_campaign_test.dart' show Strategy;

void main() => test(
  'Bầy quái · skilled',
  () => compare(Strategy.skilled),
  timeout: const Timeout(Duration(minutes: 30)),
);
