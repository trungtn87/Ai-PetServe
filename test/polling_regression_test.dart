import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/alarm/presentation/alarm_host.dart';
import 'package:petserve/features/alarm/data/alarm_storage.dart';
import 'package:petserve/features/alarm/data/briefing_repository.dart';
import 'package:petserve/features/alarm/data/vocab_repository.dart';
import 'package:petserve/features/alarm/domain/alarm_state.dart';
import 'package:petserve/features/alarm/domain/z_vocab_grader.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';

import 'alarm_test.dart' show FakeNative, Keys;
import 'mini_chat_regressions_test.dart' show host, panel;

class _Memory extends InMemoryChatRepository {
  int loads = 0, probes = 0;
  @override
  Future<ConversationSnapshot> readConversation({int limit = 50}) {
    loads++;
    return super.readConversation(limit: limit);
  }

  @override
  Future<(int, int)> revision() {
    probes++;
    return super.revision();
  }
}

class _Platform extends FakeNative {
  int checks = 0;
  @override
  Future<Map<String, dynamic>?> active() async {
    checks++;
    return null;
  }
}

void main() {
  testWidgets(
    'idle chat and alarm host recover dropped events without full history polling',
    (tester) async {
      final repo = _Memory(), native = _Platform();
      final storage = AlarmStorage();
      final hub = DriveHubService(
        configLoader: () async => const DriveHubConfig(),
      );
      final controller = AlarmSessionController(
        platform: native,
        vocabulary: VocabRepository(storage),
        grader: ZVocabGrader(keyStorage: Keys()),
      );
      await tester.pumpWidget(
        host(
          AlarmHost(
            navigatorKey: GlobalKey<NavigatorState>(),
            controller: controller,
            briefing: BriefingRepository(storage, hub),
            child: panel(repo),
          ),
        ),
      );
      await tester.pump();
      final initialLoads = repo.loads, initialChecks = native.checks;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      debugPrint(
        'idle 30s: history=${repo.loads - initialLoads}, revision=${repo.probes}, native=${native.checks - initialChecks}',
      );
      expect(repo.loads - initialLoads, 0);
      expect(repo.probes, 6);
      expect(native.checks - initialChecks, lessThanOrEqualTo(4));
      // No stream or bridge event: the next cheap revision probe repairs the view.
      await repo.insertMessage(
        ChatMessage.now(role: ChatRole.user, content: 'missed event'),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('missed event'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      hub.dispose();
      controller.dispose();
    },
  );
}
