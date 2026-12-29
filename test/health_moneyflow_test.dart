import 'package:flutter_test/flutter_test.dart';

import 'money_command_test.dart' as commands;
import 'tasks_moneyflow_test.dart' as tasks;

void main() {
  group('Định tuyến MoneyFlow trong Chat', () {
    commands.main();
    tasks.main();
  });
}
