// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/health/health_chat.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/voice_conversation.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Brain implements AiBrainProvider {
  int asked = 0;
  @override
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const <String>[],
  }) async {
    asked++;
    return const AiResponse(text: 'AI-TRA-LOI', modelUsed: 'gemini-x');
  }
}

final _sent = <String>[];
Map<String, dynamic> _task(String id, String title, String rule, DateTime at) => {
  'id': id, 'title': title, 'note': '', 'version': 1, 'status': 'active',
  'at': at.millisecondsSinceEpoch, 'next_at': at.millisecondsSinceEpoch,
  'due_at': at.millisecondsSinceEpoch, 'rule': rule, 'calendar': 'solar',
  'local_time': '09:00', 'zone': 'Asia/Ho_Chi_Minh', 'rule_day': 1, 'rule_month': 1,
  'leap_march': 0, 'advance_days': '', 'registration': 'exact', 'ring': 0,
  'one_shot_missed_at': null,
};
Future<Object?> _android(MethodCall call) async {
  if (!const {'taskZone', 'listReminders', 'listAlarms', 'getActiveAlarm', 'loadTasksSnapshot', 'getCountdown'}.contains(call.method)) {
    _sent.add('${call.method}${call.arguments ?? ''}');
  }
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 9);
  return switch (call.method) {
    'loadTasksSnapshot' => {'active': [], 'done': [], 'missed': [], 'mode': 'exact'},
    'listReminders' => [_task('r1', 'gọi mẹ', 'once', tomorrow), _task('r2', 'uống thuốc', 'daily', tomorrow)],
    'taskZone' => 'Asia/Ho_Chi_Minh',
    'checkRequiredPermissions' => <String, bool>{},
    'getCountdown' => null,
    'changeTask' => true,
    'putReminder' => 'exact',
    'listAlarms' => [
      {'id': 'a1', 'revision': 1, 'label': 'Đi làm', 'time_hhmm': '07:00', 'enabled': true, 'repeat_days': [1, 2, 3, 4, 5]},
      {'id': 'a2', 'revision': 1, 'label': 'Chiều', 'time_hhmm': '18:00', 'enabled': false, 'repeat_days': <int>[]},
    ],
    _ => null,
  };
}

String _plan(Plan? plan) => plan == null
    ? '-'
    : plan.steps.map((s) {
        final d = Map.of(s.data)
          ..removeWhere((k, _) => const {'day', 'zone', 'zoneId', 'started', 'messageId', 'implicitDate', 'countdownId', 'sources', 'moneyDues', 'target', 'generation', 'version', 'book', 'source'}.contains(k));
        if (s.at != null) d['at'] = stamp(s.at!);
        return '${s.kind.name}[${s.stage.name}${s.checked ? '' : ',off'}] "${s.label}" $d => ${s.result.replaceAll('\n', ' / ')}';
      }).join(' || ');

void main() {
  final rows = <(String, String)>[];
  var group = '';
  for (final line in File('lab/phrases.txt').readAsLinesSync()) {
    if (line.startsWith('# ')) {
      group = line.substring(2);
    } else if (line.trim().isNotEmpty) {
      rows.add((group, line));
    }
  }
  for (final (group, text) in rows) {
    testWidgets('chat $text', (tester) async {
      _sent.clear();
      SharedPreferences.setMockInitialValues({});
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('com.petserve/alarm');
      const app = MethodChannel('petserve/app');
      messenger.setMockMethodCallHandler(channel, _android);
      messenger.setMockMethodCallHandler(app, (c) async {
        _sent.add('${c.method}:${c.arguments}');
        return true;
      });
      messenger.setMockMethodCallHandler(healthChannel, (c) async {
        _sent.add('health.${c.method}');
        return {'state': 'denied'};
      });
      messenger.setMockMethodCallHandler(VoiceInput.channel, (_) async => null);
      final brain = _Brain();
      final repo = InMemoryChatRepository();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                height: 700,
                child: MiniChatPanel(
                  memoryRepository: repo,
                  aiBrain: brain,
                  petRendererBuilder: (size) => PlaceholderPetRenderer(size: size),
                  onClose: () {},
                  showQuickChips: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.enterText(find.byType(TextField), text);
      tester.widget<TextField>(find.byType(TextField)).onSubmitted!(text);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 60));
      final plan = (await ActionSlot(repo).read()).$2;
      final seen = [
        for (final w in tester.widgetList<Text>(find.byType(Text))) w.data ?? '',
      ].where((t) => t.isNotEmpty && !const {'PetServe • Z', 'Chào bạn! Mình là Z.'}.contains(t)).toList();
      final left = tester.widgetList<TextField>(find.byType(TextField)).lastOrNull?.controller?.text;
      print('AUDIT ${jsonEncode({'g': group, 'm': 'chat', 't': text, 'ai': brain.asked, 'plan': _plan(plan), 'calls': _sent.join(' ; '), 'seen': seen.join(' | '), 'left': left == text})}');
      while (tester.takeException() != null) {}
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    });
  }

  group_(rows);
}

void group_(List<(String, String)> rows) {
  const channel = MethodChannel('com.petserve/alarm');
  for (final (g, text) in rows) {
    test('voice $text', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      _sent.clear();
      SharedPreferences.setMockInitialValues({});
      messenger.setMockMethodCallHandler(channel, _android);
      final ledger = MoneyStore.memory();
      await ledger.addBook('Sổ mẫu');
      final book = (await ledger.books()).single['id'] as String;
      await ledger.addAccount(book, 'Ví', AccountKind.cash, initial: 1000000);
      final slot = ActionSlot(InMemoryChatRepository());
      var asked = 0;
      final voice = VoiceConversation(
        runner: ActionRunner(slot, ledger: ledger, platform: AlarmPlatform(channel: channel)),
        revision: await slot.repo.revision(),
        ready: () async => true,
        show: (_, _) {},
        continuous: true,
        ask: (words, answering) async {
          asked++;
          return const VoiceReply('AI-TRA-LOI');
        },
      );
      String said;
      try {
        final r = await voice.hear(text);
        said = '${r.text}${r.draft != null ? ' [DRAFT]' : ''}${r.note != null ? ' [NOTE]' : ''}${r.finish ? ' [END]' : ''}';
      } catch (e) {
        said = 'THROW $e';
      }
      final plan = (await slot.read()).$2;
      print('AUDIT ${jsonEncode({'g': g, 'm': 'voice', 't': text, 'ai': asked, 'plan': _plan(plan), 'calls': _sent.join(' ; '), 'seen': said})}');
      await ledger.close();
    });
  }
}
