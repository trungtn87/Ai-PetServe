import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/health/health_chat.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'money_command_test.dart' as commands;
import 'tasks_moneyflow_test.dart' as tasks;

void main() {
  group('Khi bật Hỏi về sức khỏe trong Chat', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({healthChatKey: true});
      expect(await healthChatEnabled(), isTrue);
    });
    commands.main();
    tasks.main();
  });
}
