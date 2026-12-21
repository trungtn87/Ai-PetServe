import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/balance_bot.dart';

void main() {
  final scenario = Scenario.parse(
    File('assets/config.json').readAsStringSync(),
  );
  stdout.writeln(BalanceReport(BalanceBot(scenario)).table);
}
