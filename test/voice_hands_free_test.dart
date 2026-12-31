import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/voice_mode.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mini_chat_regressions_test.dart' show host, panel;

void main() {
  const alarm = MethodChannel('com.petserve/alarm');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String?> answers;
  late List<String> speech;
  late List<bool> follow, windows;
  late int starts;
  late bool complete, allowed;
  late InMemoryChatRepository repo;
  Completer<String?>? delayed;
  setUp(() {
    repo = InMemoryChatRepository();
    starts = 0;
    complete = true;
    allowed = true;
    answers = [];
    speech = [];
    follow = [];
    windows = [];
    delayed = null;
    messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
      switch (call.method) {
        case 'beginCommands':
          return 'session';
        case 'commandReady':
          return allowed;
        case 'listen':
          follow.add(call.arguments['followUp'] == true);
          if (delayed != null) return delayed!.future;
          return answers.isEmpty ? null : answers.removeAt(0);
        case 'speak':
          speech.add(call.arguments['text']);
          return complete;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(alarm, (call) async {
      switch (call.method) {
        case 'getCountdown':
          return starts > 0 ? {'seconds': 30, 'id': 'one'} : null;
        case 'startCountdown':
          starts++;
          return null;
        default:
          throw StateError(call.method);
      }
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(alarm, null);
    messenger.setMockMethodCallHandler(VoiceInput.channel, null);
  });
  Future<void> open(
    WidgetTester t,
    VoiceMode mode, {
    bool overlay = false,
    bool start = true,
  }) async {
    SharedPreferences.setMockInitialValues({VoiceSettings.key: mode.name});
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(
      host(
        SizedBox(
          width: 332,
          height: 430,
          child: panel(
            repo,
            brain: const DisabledAiBrain(),
            open: overlay ? () async => true : null,
            onVoiceWindow: overlay
                ? (active) async {
                    windows.add(active);
                  }
                : null,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (start) {
      await t.tap(find.byIcon(mode.icon));
      await t.pumpAndSettle();
    }
  }

  for (final overlay in [false, true]) {
    testWidgets(
      'one command reads receipt without pressing send, overlay=$overlay',
      (t) async {
        answers = ['Đếm ngược một phút', 'Còn bao lâu?'];
        await open(t, VoiceMode.once, overlay: overlay);
        expect(starts, 1);
        expect(speech.single, contains('Đã bắt đầu'));
        expect(follow, [false]);
        expect(find.text('Z nghe: “Đếm ngược một phút”'), findsOneWidget);
        expect(windows, overlay ? [true, false] : []);
        expect((await repo.readConversation()).messages, isEmpty);
      },
    );
    testWidgets('follow up, repeat, voice stop, overlay=$overlay', (t) async {
      answers = ['Đếm ngược 1 phút', 'Còn bao lâu?', 'Nói lại', 'Dừng nghe'];
      await open(t, VoiceMode.conversation, overlay: overlay);
      expect(starts, 1);
      expect(follow, [false, true, true, true]);
      expect(speech[1], contains('30 giây'));
      expect(speech[2], speech[1]);
      expect(speech.last, contains('dừng nghe'));
      expect(
        windows,
        overlay
            ? [
                for (var i = 0; i < 4; i++) ...[true, false],
              ]
            : [],
      );
      expect((await repo.readConversation()).messages, isEmpty);
    });
  }
  testWidgets('interrupted speech never starts a second microphone', (t) async {
    complete = false;
    answers = ['Đếm ngược 1 phút', 'Đếm ngược 2 phút'];
    await open(t, VoiceMode.conversation);
    expect(follow, [false]);
    expect(starts, 1);
  });
  testWidgets('cancel ignores late callbacks and restores overlay', (t) async {
    delayed = Completer();
    await open(t, VoiceMode.conversation, overlay: true);
    await t.tap(find.byTooltip('Dừng phiên nói'));
    await t.pumpAndSettle();
    delayed!.complete('Đếm ngược 1 phút');
    await t.pumpAndSettle();
    expect(starts, 0);
    expect(windows, [true, false]);
    expect(speech, isEmpty);
  });
  testWidgets('old draft keeps dictation, unknown words wait for manual send', (
    t,
  ) async {
    answers = ['Câu hỏi bất kỳ', 'Đếm ngược 1 phút'];
    await open(t, VoiceMode.conversation);
    expect(find.text('Câu hỏi bất kỳ'), findsOneWidget);
    expect(speech.single, contains('Chưa thực hiện'));
    expect(speech.single, isNot(contains('Câu hỏi bất kỳ')));
    expect(find.byKey(const Key('voice-heard')), findsNothing);
    await t.tap(find.byTooltip('Nói với Z'));
    await t.pumpAndSettle();
    expect(starts, 0);
    expect(find.textContaining('Đếm ngược 1 phút'), findsOneWidget);
    expect((await repo.readConversation()).messages, isEmpty);
  });
  testWidgets(
    'mic mode at 332dp explains menu activation without a single-tap option',
    (t) async {
      t.view.physicalSize = const Size(332, 430);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await open(t, VoiceMode.dictate, start: false);
      await t.tap(find.byKey(const Key('mini_chat_menu')));
      await t.pumpAndSettle();
      await t.tap(find.text('Chế độ mic'));
      await t.pumpAndSettle();
      final option = find.text('Hội thoại');
      await t.ensureVisible(option);
      await t.pumpAndSettle();
      await t.tap(option);
      await t.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
      expect(find.textContaining('Giữ Z nổi → Ra lệnh'), findsOneWidget);
      await t.tap(find.text('Lưu'));
      await t.pumpAndSettle();
      final prefs = await VoiceSettings.load();
      expect(prefs.mode, VoiceMode.conversation);
      expect(
        (await SharedPreferences.getInstance()).getString(VoiceSettings.key),
        'conversation',
      );
      expect(follow, isEmpty);
    },
  );
}
