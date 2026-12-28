import 'package:flutter/services.dart';

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/memory/conversation_events.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';

class _Brain implements AiBrainProvider {
  final pending = <String, Completer<AiResponse>>{};
  final contexts = <String, List<String>>{};
  @override
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const [],
  }) {
    contexts[prompt] = contextMemories;
    return (pending[prompt] = Completer<AiResponse>()).future;
  }
}

class _SlowStorage extends InMemoryChatRepository {
  final write = Completer<void>();
  int attempts = 0;

  @override
  Future<ChatMessage?> insertMessageIfSession(
    ChatMessage message,
    int session,
  ) async {
    if (message.role == ChatRole.user) {
      attempts++;
      await write.future;
    }
    return super.insertMessageIfSession(message, session);
  }
}

class _Bridge implements OverlayBridge {
  final incoming = StreamController<OverlayMessage>.broadcast();
  @override
  Stream<OverlayMessage> get messages => incoming.stream;
  @override
  Future<void> send(OverlayMessage message) async => incoming.add(message);
  @override
  Future<void> dispose() async => incoming.close();
}

Widget host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: Center(child: child)),
);

MiniChatPanel panel(
  ChatMemoryRepository repo, {
  Key? key,
  AiBrainProvider? brain,
  VoidCallback? close,
  Future<bool> Function()? open,
  Future<void> Function(bool active)? onVoiceWindow,
  TextEditingController? draft,
  GestureDragUpdateCallback? drag,
  OverlayBridge? bridge,
  VoidCallback? gemini,
}) => MiniChatPanel(
  key: key,
  memoryRepository: repo,
  aiBrain: brain ?? const MockAiBrainProvider(),
  onClose: close ?? () {},
  onOpenApp: open,
  onVoiceWindow: onVoiceWindow,
  onGeminiTap: gemini,
  draftController: draft,
  onHeaderPanUpdate: drag,
  bridge: bridge,
  petRendererBuilder: (size) => PlaceholderPetRenderer(size: size),
);

void main() {
  for (final overlay in [false, true]) {
    const original = '  Kể chuyện về mùa xuân  ';
    Widget chat(_SlowStorage repo, _Brain brain, TextEditingController draft) =>
        host(
          SizedBox(
            width: 332,
            height: 430,
            child: panel(
              repo,
              brain: brain,
              draft: draft,
              open: overlay ? () async => true : null,
            ),
          ),
        );

    Future<void> submit(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), original);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
    }

    testWidgets(
      '01E local commit during collapse clears only the saved text, overlay=$overlay',
      (tester) async {
        final repo = _SlowStorage();
        final brain = _Brain();
        final draft = TextEditingController();
        addTearDown(draft.dispose);
        await tester.pumpWidget(chat(repo, brain, draft));
        await tester.pumpAndSettle();
        await submit(tester);
        expect(draft.text, original);
        await tester.pumpWidget(const SizedBox());
        repo.write.complete();
        await tester.pump();
        await tester.pumpWidget(chat(repo, brain, draft));
        await tester.pumpAndSettle();
        expect(draft.text, isEmpty);
        expect(repo.attempts, 1);
        expect((await repo.getAllMessages()).first.content, original.trim());
        brain.pending[original.trim()]!.complete(const AiResponse(text: 'ok'));
        await tester.pumpAndSettle();
        expect(await repo.countMessages(), 2);
      },
    );

    testWidgets('01E storage failure preserves exact draft, overlay=$overlay', (
      tester,
    ) async {
      final repo = _SlowStorage();
      final brain = _Brain();
      final draft = TextEditingController();
      addTearDown(draft.dispose);
      await tester.pumpWidget(chat(repo, brain, draft));
      await tester.pumpAndSettle();
      await submit(tester);
      expect(repo.attempts, 1);
      expect(draft.text, original);
      repo.write.completeError(StateError('test'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa lưu được tin'), findsOneWidget);
      expect(draft.text, original);
      expect(brain.pending, isEmpty);
      expect(await repo.countMessages(), 0);
    });

    testWidgets(
      '01E/01F keep newer draft and never retry after AI exception, overlay=$overlay',
      (tester) async {
        final repo = _SlowStorage();
        final brain = _Brain();
        final draft = TextEditingController();
        addTearDown(draft.dispose);
        await tester.pumpWidget(chat(repo, brain, draft));
        await tester.pumpAndSettle();
        await submit(tester);
        await tester.enterText(find.byType(TextField), 'nháp B');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
        repo.write.complete();
        await tester.pump();
        expect(brain.pending.keys, [original.trim()]);
        expect(draft.text, 'nháp B');
        brain.pending[original.trim()]!.completeError(StateError('fake'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Tin đã lưu trên máy'), findsOneWidget);
        expect(draft.text, 'nháp B');
        expect(repo.attempts, 1);
        expect((await repo.getAllMessages()).single.content, original.trim());
      },
    );

    testWidgets(
      '01E session changes while saving, keep separate across collapse, overlay=$overlay',
      (tester) async {
        final repo = _SlowStorage();
        final brain = _Brain();
        final draft = TextEditingController();
        addTearDown(draft.dispose);
        await tester.pumpWidget(chat(repo, brain, draft));
        await tester.pumpAndSettle();
        await submit(tester);
        await ConversationEvents.clear(repo);
        await tester.pump();
        repo.write.complete();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(chat(repo, brain, draft));
        await tester.pumpAndSettle();
        expect(draft.text, isEmpty);
        expect(brain.pending, isEmpty);
        expect(await repo.countMessages(), 0);
        expect(find.byTooltip('Sao chép nháp'), findsOneWidget);
        final messenger = tester.binding.defaultBinaryMessenger;
        String? copied;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments['text'] as String;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(find.byTooltip('Sao chép nháp'));
        await tester.pumpAndSettle();
        expect(copied, original);
        await tester.tap(find.byTooltip('Bỏ nháp'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Sao chép nháp'), findsNothing);
      },
    );
  }

  for (final code in ['CLAUDE_TIMEOUT', 'CLAUDE_HTTP_529']) {
    testWidgets('$code remains visible for a normal AI turn', (tester) async {
      final repo = InMemoryChatRepository();
      final brain = _Brain();
      await tester.pumpWidget(host(panel(repo, brain: brain)));
      await tester.pumpAndSettle();
      const prompt = 'Kể một câu chuyện về âm nhạc';
      await tester.enterText(find.byType(TextField), prompt);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      brain.pending[prompt]!.complete(
        AiResponse(text: 'AI error', errorCode: code, isError: true),
      );
      await tester.pumpAndSettle();
      final reply = (await repo.readConversation()).messages.last;
      expect(brain.pending.keys, [prompt]);
      expect(reply.content, 'AI error');
    });
  }

  testWidgets(
    '332dp multi-action card survives collapse, edits locally and confirms only selected items',
    (tester) async {
      final repo = InMemoryChatRepository();
      final brain = _Brain();
      const channel = MethodChannel('com.petserve/alarm');
      final reminders = <Map>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'putReminder') {
          reminders.add(call.arguments as Map);
          return 'exact';
        }
        if (call.method == 'listReminders') return reminders;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> open() async {
        await tester.pumpWidget(
          host(
            SizedBox(width: 332, height: 430, child: panel(repo, brain: brain)),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await open();
      await send(
        'Z, anh đổ xăng 100k và mai 8 giờ sáng nhắc anh bảo dưỡng xe.',
      );
      expect(find.text('Chi · 100.000 ₫'), findsOneWidget);
      expect(find.text('Chọn nguồn tiền'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('confirm-actions')))
            .onPressed,
        isNull,
      );
      await send('Nhầm, tiền xăng 120k.');
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text('Chi · 120.000 ₫'), findsOneWidget);
      await send('Chỉ nhắc thôi');
      expect(reminders, isEmpty);
      await tester.tap(find.byKey(const Key('confirm-actions')));
      await tester.pumpAndSettle();
      expect(reminders.single['title'], 'bảo dưỡng xe');
      expect(find.textContaining('Đã đặt nhắc'), findsOneWidget);
      expect(brain.pending, isEmpty);
      expect(await repo.countMessages(), 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'LA-5 · lunar answers and confirmation stay in the local Mini Chat card',
    (tester) async {
      final repo = InMemoryChatRepository();
      final brain = _Brain();
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('com.petserve/alarm');
      final saved = <Map>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'taskZone') return 'Asia/Ho_Chi_Minh';
        if (call.method == 'putReminder') {
          saved.add(call.arguments as Map);
          return 'exact';
        }
        if (call.method == 'listReminders') return saved;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        host(
          SizedBox(width: 332, height: 430, child: panel(repo, brain: brain)),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await send('20/2/2027 là ngày mấy âm?');
      expect(find.textContaining('15/1 âm'), findsOneWidget);
      await send('Nhắc Giỗ Mẫu A 10/3 âm hằng năm');
      expect(find.textContaining('10/3 âm hằng năm'), findsOneWidget);
      expect(saved, isEmpty);
      await tester.tap(find.byKey(const Key('confirm-actions')));
      await tester.pumpAndSettle();
      expect(saved.single['calendar'], 'lunar');
      expect(saved.single['advanceDays'], [7, 1]);
      expect(saved.single['ruleDay'], 10);
      expect(saved.single['ruleMonth'], 3);
      expect(brain.pending, isEmpty);
      expect(await repo.countMessages(), 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('MoneyFlow bypasses chat history and AI', (tester) async {
    final repo = InMemoryChatRepository();
    final brain = _Brain();
    const channel = MethodChannel('petserve/app');
    final messenger = tester.binding.defaultBinaryMessenger;
    final commands = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openMoney') commands.add(call.arguments as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(host(panel(repo, brain: brain)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sáng nay ăn phở 45k');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(commands, ['Sáng nay ăn phở 45k']);
    expect(brain.pending, isEmpty);
    expect(await repo.countMessages(), 0);
  });

  testWidgets(
    'voice draft remains editable with large type and limited height',
    (tester) async {
      final draft = TextEditingController(text: 'Chỉnh một từ trong bản chép');
      await tester.pumpWidget(
        host(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(332, 640),
              viewInsets: EdgeInsets.only(bottom: 240),
              textScaler: TextScaler.linear(1.5),
            ),
            child: SizedBox(
              width: 332,
              height: 310,
              child: panel(InMemoryChatRepository(), draft: draft),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Nói với Z').hitTestable(), findsOneWidget);
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
    },
  );

  for (final overlay in [true, false]) {
    testWidgets(
      'Vietnamese dictation edits the draft once before sending (overlay=$overlay)',
      (tester) async {
        SharedPreferences.setMockInitialValues({'voice.language': 'zh-CN'});
        final repo = InMemoryChatRepository();
        final draft = TextEditingController.fromValue(
          const TextEditingValue(
            text: 'lúc chiều',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        final transcript = Completer<String?>();
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
          if (call.method == 'listen') {
            expect(call.arguments, {'language': 'vi-VN'});
            return transcript.future;
          }
          return null;
        });
        final brain = _Brain();
        await tester.pumpWidget(
          host(
            SizedBox(
              width: 332,
              height: 430,
              child: panel(
                repo,
                draft: draft,
                brain: brain,
                open: overlay ? () async => true : null,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Nói với Z'));
        await tester.pump();
        transcript.complete('sáu giờ');
        await tester.pumpAndSettle();
        expect(draft.text, 'lúc sáu giờ chiều');
        expect(await repo.countMessages(), 0);
        await tester.enterText(find.byType(TextField), 'lúc bảy giờ chiều');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        await tester.pump();
        expect(brain.pending.keys, ['lúc bảy giờ chiều']);
        brain.pending.values.single.complete(
          const AiResponse(text: 'Đã nhận.'),
        );
        await tester.pumpAndSettle();
        expect(await repo.countMessages(), 2);
        await tester.pumpWidget(const SizedBox());
        messenger.setMockMethodCallHandler(VoiceInput.channel, null);
        draft.dispose();
      },
    );
  }

  for (final dispose in [false, true]) {
    testWidgets(
      '${dispose ? 'disposing chat' : 'cancelling the mic'} restores the voice window exactly once before listen returns',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final pending = Completer<String?>();
        final calls = <String>[];
        final windows = <bool>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
          calls.add(call.method);
          return call.method == 'listen' ? await pending.future : null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
        );
        final draft = TextEditingController(text: 'bản nháp');
        addTearDown(draft.dispose);
        await tester.pumpWidget(
          host(
            panel(
              InMemoryChatRepository(),
              draft: draft,
              onVoiceWindow: (active) async => windows.add(active),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Nói với Z'));
        await tester.pump();
        expect(calls, ['listen']);
        expect(windows, [true]);

        if (dispose) {
          await tester.pumpWidget(const SizedBox());
        } else {
          await tester.tap(find.byTooltip('Hủy nhận giọng'));
          await tester.pump();
        }
        expect(calls, ['listen', 'cancel']);
        expect(windows, [true, false]);

        pending.complete('câu cũ');
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        expect(windows, [true, false]);
        expect(draft.text, 'bản nháp');
      },
    );
  }

  testWidgets('only interpreter mode can change the microphone language', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repo = InMemoryChatRepository();
    final languages = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
      if (call.method == 'listen') {
        languages.add(call.arguments['language'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
    );
    await tester.pumpWidget(host(panel(repo)));
    await tester.pumpAndSettle();
    Future<void> send(String command) async {
      await tester.enterText(find.byType(TextField), command);
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
    }

    Future<void> listen() async {
      await tester.tap(find.byTooltip('Nói với Z'));
      await tester.pumpAndSettle();
    }

    await send('Nghe tiếng Trung');
    expect(await VoiceInput.language(), 'vi-VN');
    await listen();
    await send('Bật phiên dịch');
    await send('Z, nghe tiếng Nhật');
    await listen();
    await send('Dừng phiên dịch');
    await listen();
    expect(languages, ['vi-VN', 'ja-JP', 'vi-VN']);
  });

  testWidgets('denying microphone access keeps the draft editable', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
      if (call.method == 'listen') {
        throw PlatformException(code: 'VOICE', message: 'Chưa có quyền mic.');
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
    );
    final draft = TextEditingController(text: 'bản nháp');
    await tester.pumpWidget(
      host(panel(InMemoryChatRepository(), draft: draft)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nói với Z'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có quyền mic.'), findsOneWidget);
    expect(draft.text, 'bản nháp');
    await tester.enterText(find.byType(TextField), 'bản nháp mới');
    expect(draft.text, 'bản nháp mới');
    await tester.pumpWidget(const SizedBox());
    draft.dispose();
  });

  testWidgets(
    'a cancelled transcript leaves the draft and the next voice window untouched',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final pending = Completer<String?>();
      final next = Completer<String?>();
      final windows = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      var listens = 0;
      messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
        if (call.method != 'listen') return null;
        return ++listens == 1 ? pending.future : next.future;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
      );
      final draft = TextEditingController(text: 'bản nháp');
      final repo = InMemoryChatRepository();
      await tester.pumpWidget(
        host(
          panel(
            repo,
            draft: draft,
            onVoiceWindow: (active) async => windows.add(active),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nói với Z'));
      await tester.pump();
      await tester.tap(find.byTooltip('Hủy nhận giọng'));
      await tester.pump();
      await tester.tap(find.byTooltip('Nói với Z'));
      await tester.pump();
      expect(listens, 2);
      pending.complete('câu cũ');
      await tester.pump();
      expect(windows, [true, false, true]);
      expect(draft.text, 'bản nháp');
      next.complete(null);
      await tester.pumpAndSettle();
      expect(windows, [true, false, true, false]);
      expect(draft.text, 'bản nháp');
      expect(await repo.countMessages(), 0);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
    },
  );

  testWidgets(
    '332dp input Gemini button opens externally while yellow send still sends to Z',
    (tester) async {
      final repo = InMemoryChatRepository();
      final brain = _Brain();
      var externalLaunches = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 332,
            height: 430,
            child: panel(repo, brain: brain, gemini: () => externalLaunches++),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('mini_chat_gemini'));
      final field = find.byType(TextField);
      final fieldRect = tester.getRect(field);
      final buttonRect = tester.getRect(button);
      expect(fieldRect.contains(buttonRect.center), isTrue);
      expect(buttonRect.height, inInclusiveRange(32, 36));
      await tester.enterText(field, 'send this to Z');
      await tester.tap(button);
      await tester.pump();
      expect(externalLaunches, 1);
      expect(brain.pending, isEmpty);
      expect(await repo.countMessages(), 0);
      expect(find.text('send this to Z'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pump();
      await tester.pump();
      expect(brain.pending.containsKey('send this to Z'), isTrue);
      expect(externalLaunches, 1);
      await tester.tap(button);
      await tester.pump();
      expect(externalLaunches, 2);
      expect(brain.pending.length, 1);
      brain.pending['send this to Z']!.complete(
        const AiResponse(text: 'reply from Z'),
      );
      await tester.pumpAndSettle();
      expect(find.text('reply from Z'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final overlay in [false, true]) {
    testWidgets(
      '332dp ${overlay ? 'overlay' : 'app'} menu ordering and drag separation',
      (tester) async {
        final repo = InMemoryChatRepository();
        var drags = 0;
        await repo.insertMessage(
          ChatMessage.now(role: ChatRole.user, content: 'history'),
        );
        await tester.pumpWidget(
          host(
            SizedBox(
              width: 332,
              height: 430,
              child: panel(
                repo,
                open: overlay ? () async => false : null,
                drag: (_) => drags++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (!overlay) expect(find.byType(ActionChip), findsWidgets);
        expect(tester.takeException(), isNull);
        final menu = find.byKey(const Key('mini_chat_menu'));
        final close = find.byTooltip('Thu gọn khung chat');
        expect(tester.getCenter(menu).dx, lessThan(tester.getCenter(close).dx));
        await tester.tap(menu);
        await tester.pumpAndSettle();
        expect(drags, 0);
        expect(find.text('Vào app'), overlay ? findsOneWidget : findsNothing);
        expect(find.text('Bắt đầu hội thoại mới'), findsOneWidget);
        if (overlay) {
          expect(
            tester.getCenter(find.text('Vào app')).dy,
            lessThan(tester.getCenter(find.text('Bắt đầu hội thoại mới')).dy),
          );
        }
        await tester.tap(find.text('Bắt đầu hội thoại mới'));
        await tester.pumpAndSettle();
        expect(await repo.countMessages(), 0);
        expect(find.text('history'), findsNothing);
        await tester.drag(
          find.byKey(const Key('mini_chat_drag_handle')),
          const Offset(15, 10),
        );
        await tester.pump();
        expect(drags, greaterThan(0));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'open failure keeps chat, success collapses and draft survives reopening',
    (tester) async {
      final repo = InMemoryChatRepository();
      final draft = TextEditingController();
      var success = false;
      var closed = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 332,
            height: 430,
            child: panel(
              repo,
              draft: draft,
              open: () async => success,
              close: () => closed++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'unsent draft');
      Future<void> open() async {
        await tester.tap(find.byKey(const Key('mini_chat_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vào app'));
        await tester.pumpAndSettle();
      }

      await open();
      expect(closed, 0);
      expect(find.text('unsent draft'), findsOneWidget);
      success = true;
      await open();
      expect(closed, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        host(
          SizedBox(width: 332, height: 430, child: panel(repo, draft: draft)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('unsent draft'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
    },
  );

  testWidgets(
    'send A in overlay, clear in app, send B, late A cannot restore UI or memory',
    (tester) async {
      final repo = InMemoryChatRepository();
      final bridge = _Bridge();
      final brain = _Brain();
      final overlay = find.byKey(const Key('overlay'));
      final app = find.byKey(const Key('app'));
      await tester.pumpWidget(
        host(
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 332,
                height: 430,
                child: panel(
                  repo,
                  key: const Key('overlay'),
                  brain: brain,
                  bridge: bridge,
                ),
              ),
              SizedBox(
                width: 332,
                height: 430,
                child: panel(repo, key: const Key('app'), bridge: bridge),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> send(String text) async {
        await tester.enterText(
          find.descendant(of: overlay, matching: find.byType(TextField)),
          text,
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
        await tester.pump();
      }

      await send('A');
      expect(brain.pending.containsKey('A'), isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.descendant(of: app, matching: find.text('A')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: app,
          matching: find.byKey(const Key('mini_chat_menu')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Bắt đầu hội thoại mới'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('A'), findsNothing);
      await send('B');
      expect(brain.contexts['B'], isEmpty);
      brain.pending['B']!.complete(const AiResponse(text: 'reply B'));
      await tester.pump();
      await tester.pump();
      brain.pending['A']!.complete(const AiResponse(text: 'late reply A'));
      await tester.pump(const Duration(milliseconds: 500));
      expect((await repo.getAllMessages()).map((m) => m.content), [
        'B',
        'reply B',
      ]);
      expect(find.text('A'), findsNothing);
      expect(find.text('late reply A'), findsNothing);
      expect(find.text('reply B'), findsNWidgets(2));
      await ConversationEvents.clear(repo, bridge: bridge);
      await tester.pump();
      expect(find.text('reply B'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await bridge.dispose();
    },
  );
}
