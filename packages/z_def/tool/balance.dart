import 'dart:io';

import 'package:z_def/core/config.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/balance_bot.dart';

void main() {
  final scenario = Scenario.parse(
    File('assets/config.json').readAsStringSync(),
  );
  stdout.writeln(BalanceReport(BalanceBot(scenario)).table);
  stdout.writeln(
    ChapterReport([
      for (var i = 1; i <= 5; i++)
        Scenario.parse(File('assets/levels/bai_$i.json').readAsStringSync()),
    ]).table,
  );
}
