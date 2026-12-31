import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/claude_fallback_store.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/health_prompt.dart';
import 'package:petserve/features/health/health_chat.dart';
import 'package:petserve/features/health/health_question.dart';
import 'package:petserve/features/health/health_screen.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:petserve/features/shared_memory/select.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';

import 'health_question_test.dart' show moneyExamples;
import 'mini_chat_regressions_test.dart' show panel, host;

const question = 'tuần này mình ngủ thế nào';
const config = AiConfig(
  systemPrompt: 'Bạn là Z.',
  rules: '[core.md]\nTrả lời bằng tiếng Việt.\n\n[phone.md]\nChỉ điện thoại',
  memoryCore: 'Bộ nhớ chung mẫu',
);
const store = ClaudeFallbackStore();
const fakeAnswer =
    'Z ước đoán bạn ngủ trung bình 6 giờ 17 phút. Còn thiếu số liệu 2 đêm.';
final output = Platform.environment['HEALTH_PREVIEW'];

http.Response response(String body, int status) => http.Response.bytes(
  utf8.encode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

// Ngoài mã HTTP và phản hồi trống (0), mô phỏng các tình huống C1.
const geminiTimeout = -1;
const geminiOffline = -2;
const geminiTool = -3;
const missingClaudeKey = -4;
const claudeOff = -5;
const claudeOffline = -6;
const claudeError = -7;
const capReached = -8;
const cooldown = -9;
const claudeTool = -10;

class _ChangingSession extends InMemoryChatRepository {
  bool changeOnReply = false;

  @override
  Future<ConversationSnapshot> readConversation({int limit = 50}) async {
    if (changeOnReply && limit == 10) {
      changeOnReply = false;
      await clearHistory();
    }
    return super.readConversation(limit: limit);
  }
}

class Server {
  Server(this.status, {this.onGemini});
  final Future<void> Function()? onGemini;
  final int status;
  final gemini = <String>[], claude = <String>[], logs = <String>[];
  late final brain = GeminiAiBrainProvider(
    // Câu hỏi sức khỏe không bao giờ kèm Điều Z nhớ.
    recall: (prompt) async => healthQuestion(prompt, [], DateTime.now()) == null
        ? MemorySelection.none
        : fail('Không được đọc Điều Z nhớ.'),
    apiKeyLoader: () async => 'fake',
    configLoader: () async => config,
    claudeStore: store,
    claudeKeyLoader: () async => status == missingClaudeKey ? null : 'fake',
    onErrorLog: (code, model) => logs.add('$code $model'),
    httpClient: MockClient((request) async {
      if (request.url.host == 'api.anthropic.com') {
        claude.add(request.body);
        if (status == claudeTool) {
          return response(
            '{"content":[{"type":"tool_use","name":"manage_alarm","input":{}}]}',
            200,
          );
        }
        if (status == claudeOffline) {
          throw const SocketException('6 giờ 17 phút');
        }
        if (status == claudeError) {
          return response('{"error":{"message":"6 giờ 17 phút"}}', 500);
        }
        return response(
          jsonEncode({
            'content': [
              {'type': 'text', 'text': fakeAnswer},
            ],
          }),
          200,
        );
      }
      gemini.add(request.body);
      await onGemini?.call();
      if (status == geminiTimeout) throw TimeoutException('6 giờ 17 phút');
      if (status == geminiOffline) throw const SocketException('6 giờ 17 phút');
      if (status == 0) return response('{}', 200);
      if (status == 200 || status == geminiTool) {
        return response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    if (status == 200)
                      {'text': fakeAnswer}
                    else
                      {
                        'functionCall': {'name': 'manage_alarm', 'args': {}},
                      },
                  ],
                },
              },
            ],
          }),
          200,
        );
      }
      return response(
        '{"error":{"message":"6 giờ 17 phút"}}',
        status < 0 ? 429 : status,
      );
    }),
  );
}

Map<String, Object> sampleSleep() {
  final t = DateTime.now();
  return {
    'state': 'on',
    'sleeps': [
      for (var i = 0; i < 5; i++)
        {
          'id': i,
          'offset': 0,
          'manual': false,
          'partial': false,
          'startedAt': DateTime.utc(
            t.year,
            t.month,
            t.day - i,
            0,
            0,
          ).millisecondsSinceEpoch,
          'endedAt': DateTime.utc(
            t.year,
            t.month,
            t.day - i,
            6,
            17,
          ).millisecondsSinceEpoch,
        },
    ],
  };
}

Future<void> prepare(WidgetTester tester, {double scale = 1}) async {
  tester.view.physicalSize = const Size(375, 667);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.runAsync(() async {
    Future<ByteData> load(String file) async =>
        ByteData.sublistView(await File(file).readAsBytes());
    await (FontLoader('BeVietnamPro')
          ..addFont(load('assets/fonts/BeVietnamPro-Regular.ttf'))
          ..addFont(load('assets/fonts/BeVietnamPro-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')..addFont(
          load('build/unit_test_assets/fonts/MaterialIcons-Regular.otf'),
        ))
        .load();
  });
}

Future<void> capture(WidgetTester tester, String name) async {
  if (output == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

// Exercise the stored provider protocol with synthetic input in isolation.
Future<({AiResponse response, HealthPrompt prompt})> providerFixture({
  required HealthQuestion question,
  required String text,
  required GeminiAiBrainProvider brain,
  required Future<bool> Function() current,
}) async {
  final local = await answerHealth(question);
  final prompt = HealthPrompt(local.text, question.history);
  final reply = await brain.generateReply(
    prompt: text,
    health: prompt,
    actions: ChatActionContext(current: current, confirm: (_) async => false),
  );
  return (response: reply, prompt: prompt);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final reads = <String>[];
  setUp(() {
    reads.clear();
    SharedPreferences.setMockInitialValues({'claude_fallback_enabled': true});
    messenger.setMockMethodCallHandler(healthChannel, (call) async {
      reads.add(call.method);
      return call.method == 'sleep' ? sampleSleep() : {'state': 'denied'};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(healthChannel, null));

  for (final (status, g, c) in [
    (200, 1, 0),
    (429, 2, 1),
    (500, 2, 1),
    (503, 2, 1),
    (404, 2, 1),
    (geminiTimeout, 1, 1), // Timeout goes directly to Claude per C1.
    (0, 2, 1),
    (400, 1, 0),
    (401, 1, 0),
    (403, 1, 0),
    (geminiOffline, 1, 0),
    (geminiTool, 1, 0),
    (missingClaudeKey, 2, 0),
    (claudeOff, 2, 0),
    (claudeOffline, 2, 1),
    (claudeError, 2, 1),
    (capReached, 2, 0),
    (cooldown, 0, 1),
    (claudeTool, 2, 1),
  ]) {
    test('C1 cô lập với dữ liệu giả, kiểm tra nhật ký · $status', () async {
      if (status == claudeOff) {
        await (await SharedPreferences.getInstance()).setBool(
          'claude_fallback_enabled',
          false,
        );
      }
      if (status == capReached) {
        await (await SharedPreferences.getInstance()).setInt(
          'claude_fallback_daily_cap',
          0,
        );
      }
      if (status == cooldown) await store.startGeminiCooldown();
      final server = Server(status);
      final result = await providerFixture(
        question: healthQuestion(question, [], DateTime.now())!,
        text: question,
        brain: server.brain,
        current: () async => true,
      );
      expect(reads, ['sleep']);
      expect(server.gemini, hasLength(g));
      expect(server.claude, hasLength(c));
      expect(await store.usedToday(), status == claudeOffline ? 0 : c);
      final destinations = [
        if (g > 0 && status != geminiOffline) 'Gemini',
        if (c > 0 && status != claudeOffline) 'Claude',
      ].join(' và ');
      expect(result.prompt.recipients.join(' và '), destinations);
      expect(
        result.response.isError,
        status != 200 &&
            (c == 0 ||
                status == claudeOffline ||
                status == claudeError ||
                status == claudeTool),
      );
      if (status == missingClaudeKey || status == claudeOff) {
        expect(result.response.text, contains('Cấu hình AI'));
      }
      expect(server.logs.join(), isNot(contains('6 giờ 17 phút')));
      for (final log in server.logs) {
        expect(log, matches(r'^[A-Z0-9_]+ (gemini|claude)-[^ ]+$'));
      }
      if (g == 0) return;
      final body = jsonDecode(server.gemini.first);
      expect(body.keys, unorderedEquals(['contents', 'systemInstruction']));
      expect(body['contents'], hasLength(1));
      final system = body['systemInstruction']['parts'].single['text'];
      expect(
        system,
        'Bạn là Z.\n\n[core.md]\nTrả lời bằng tiếng Việt.\n\n$healthRules',
      );
      final content = body['contents'].single['parts'].single['text'];
      expect(content, contains('6 giờ 17 phút'));
      expect(content, '${result.prompt.summary}\n\n$question');
      if (g == 2) expect(server.gemini.last, server.gemini.first);
      if (c == 1) {
        final fallback = jsonDecode(server.claude.single);
        expect(fallback.containsKey('tools'), isFalse);
        expect(fallback['system'], system);
        expect(fallback['messages'], [
          {'role': 'user', 'content': content},
        ]);
        if (status == 429 && output != null) {
          const encoder = JsonEncoder.withIndent('  ');
          await File('$output/gemini.json')
              .writeAsString(encoder.convert(body));
          await File('$output/claude.json')
              .writeAsString(encoder.convert(fallback));
        }
      }
    });
  }

  for (final state in [
    'off',
    'denied',
    'unsupported',
    'error',
    'foreground',
    'ok',
  ]) {
    test('Không có số · $state', () async {
      messenger.setMockMethodCallHandler(
        healthChannel,
        (call) async => {'state': state},
      );
      final server = Server(200);
      final result = await answerHealth(
        const HealthQuestion({HealthPart.steps, HealthPart.sleep}),
      );
      expect(server.gemini, isEmpty);
      expect(server.claude, isEmpty);
      expect(result.modelUsed, 'petserve.local');
      expect(result.text, isNotEmpty);
      if (state == 'denied') expect(result.text, contains('Quyền ứng dụng'));
    });
  }

  testWidgets('Cuối màn Sức khỏe chỉ có dòng hướng dẫn Chat', (tester) async {
    await prepare(tester);
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/rides'),
      (call) async => call.method == 'list'
          ? []
          : {'state': 'idle', 'distance': 0.0, 'duration': 0, 'waiting': false},
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/sleep'),
      (call) async => call.method == 'renew' ? true : sampleSleep(),
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('petserve/steps'),
      (call) async => {'state': 'ok', 'days': []},
    );
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: const HealthScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.text(
      'Hỏi Z về bước chân, giờ ngủ hay chuyến đạp ngay trong Chat. Z gửi số tổng cho Gemini, hoặc Claude khi Gemini lỗi, để viết câu trả lời. Tin sức khỏe trong Chat chỉ lưu trên máy.',
    );
    await tester.scrollUntilVisible(
      tile,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    expect(tile, findsOneWidget);
    expect(
      find.ancestor(of: tile, matching: find.byType(SwitchListTile)),
      findsNothing,
    );
    await capture(tester, 'health');
    await tester.pumpWidget(const SizedBox());
  });

  for (final overlay in [false, true]) {
    testWidgets('Giọng nói, lỗi riêng và gợi ý · overlay=$overlay', (
      tester,
    ) async {
      final repo = InMemoryChatRepository();
      final server = Server(403);
      messenger.setMockMethodCallHandler(
        VoiceInput.channel,
        (call) async => call.method == 'listen'
            ? 'phan tich chi tiet giac ngu tuan nay'
            : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
      );
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 332,
            height: 430,
            child: MiniChatPanel(
              memoryRepository: repo,
              aiBrain: server.brain,
              showQuickChips: !overlay,
              onOpenApp: overlay ? () async => true : null,
              onClose: () {},
              petRendererBuilder: (size) => PlaceholderPetRenderer(size: size),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(healthPrefix), overlay ? findsNothing : findsOneWidget);
      if (overlay) expect(find.byType(ActionChip), findsNothing);
      await tester.tap(find.byTooltip('Nói với Z'));
      await tester.pumpAndSettle();
      expect(reads, isEmpty);
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(reads, ['sleep']);
      final turns = await repo.getRecentMessages();
      expect(turns, hasLength(2));
      expect(turns.every((m) => m.private), isTrue);
      // Gemini từ chối khóa: số tổng vẫn hiện ngay tại máy.
      expect(turns.last.modelUsed, 'petserve.local');
      expect(turns.last.sentNote, startsWith('Đã gửi Gemini: '));
      expect(turns.last.content, contains('6 giờ 17 phút'));
      expect(turns.last.content, contains('chưa hỏi được AI'));
      expect(server.gemini, hasLength(1));
      expect(server.claude, isEmpty);
      await send(tester, 'mình đi ngủ đây');
      expect(reads, ['sleep']);
      expect(server.gemini, hasLength(2));
      expect(server.gemini.last, isNot(contains('6 giờ 17 phút')));
      expect(await repo.countMessages(), 2);
      expect(find.text('mình đi ngủ đây'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Phiên đổi trong lúc đọc sức khỏe thì không lưu kết quả cũ', (
    tester,
  ) async {
    final repo = InMemoryChatRepository();
    final pending = Completer<Map>();
    messenger.setMockMethodCallHandler(healthChannel, (call) async {
      reads.add(call.method);
      return pending.future;
    });
    final server = Server(200);
    await tester.pumpWidget(host(panel(repo, brain: server.brain)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), question);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(reads, ['sleep']);
    await repo.clearHistory();
    pending.complete(sampleSleep());
    await tester.pumpAndSettle();
    expect(await repo.countMessages(), 0);
    expect(server.gemini, isEmpty);
    expect(server.claude, isEmpty);
  });

  test('Tắt Claude khi đang chờ Gemini', () async {
    final server = Server(
      429,
      onGemini: () async {
        await (await SharedPreferences.getInstance()).setBool(
          'claude_fallback_enabled',
          false,
        );
      },
    );
    final result = await providerFixture(
      question: healthQuestion(question, [], DateTime.now())!,
      text: question,
      brain: server.brain,
      current: () async => true,
    );
    expect(server.gemini, hasLength(2));
    expect(server.claude, isEmpty);
    expect(await store.usedToday(), 0);
    expect(result.prompt.recipients, {'Gemini'});
  });

  test('Quá giờ cả hai Gemini khi Claude tắt', () async {
    await (await SharedPreferences.getInstance()).setBool(
      'claude_fallback_enabled',
      false,
    );
    final server = Server(geminiTimeout);
    final result = await providerFixture(
      question: healthQuestion(question, [], DateTime.now())!,
      text: question,
      brain: server.brain,
      current: () async => true,
    );
    expect(server.gemini, hasLength(2));
    expect(server.claude, isEmpty);
    expect(result.response.text, contains('Cấu hình AI'));
    expect(result.prompt.recipients, {'Gemini'});
  });

  testWidgets('Hỏi tiếp vẫn giữ 10 tin thường riêng với tin sức khỏe', (
    tester,
  ) async {
    final repo = InMemoryChatRepository();
    for (var i = 0; i < 12; i++) {
      await repo.insertMessage(
        ChatMessage.now(
          role: i.isEven ? ChatRole.user : ChatRole.model,
          content: 'tin thường [$i]',
        ),
      );
    }
    final server = Server(429);
    await tester.pumpWidget(host(panel(repo, brain: server.brain)));
    await tester.pumpAndSettle();
    await send(tester, question);
    await send(tester, 'còn tuần trước');
    expect(reads, ['sleep', 'sleep']);
    // Cả hai Gemini hết lượt nên câu sau đi thẳng Claude.
    expect(server.gemini, hasLength(2));
    expect(server.claude, hasLength(2));
    final next = (await repo.forReply()).contextMemories.join();
    for (final item in [
      question,
      'còn tuần trước',
      fakeAnswer,
      '6 giờ 17 phút',
      'Đã gửi',
      'tin thường [1]',
    ]) {
      expect(next, isNot(contains(item)));
    }
    for (var i = 2; i < 12; i++) {
      expect(next, contains('tin thường [$i]'));
    }
    await send(tester, 'Chào Z');
    expect(server.claude, hasLength(3));
    for (final item in [question, '6 giờ 17 phút', 'tin thường [1]']) {
      expect(server.claude.last, isNot(contains(item)));
    }
    expect(server.claude.last, contains('tin thường [11]'));
    await tester.pumpWidget(const SizedBox());
  });

  for (final duringReply in [false, true]) {
    testWidgets(
      'Đổi phiên trước khi gửi hoặc lúc kiểm tra sức khỏe, vẫn giữ nháp · $duringReply',
      (tester) async {
        final repo = _ChangingSession();
        final server = Server(200);
        await repo.insertMessage(
          ChatMessage.now(role: ChatRole.user, content: 'phiên cũ'),
        );
        await tester.pumpWidget(
          host(panel(repo, brain: server.brain, open: () async => true)),
        );
        await tester.pumpAndSettle();
        expect(find.text('phiên cũ'), findsOneWidget);
        if (duringReply) {
          repo.changeOnReply = true;
        } else {
          await repo.clearHistory();
        }
        await send(tester, question);
        expect(find.text('phiên cũ'), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          question,
        );
        expect(reads, isEmpty);
        expect(server.gemini, isEmpty);
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        await tester.pumpAndSettle();
        expect(server.gemini, hasLength(1));
        expect(reads, ['sleep']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('Chuyển từ câu sức khỏe sang MoneyFlow', (tester) async {
    final repo = InMemoryChatRepository();
    final server = Server(200);
    const app = MethodChannel('petserve/app');
    final commands = <Object?>[];
    messenger.setMockMethodCallHandler(app, (call) async {
      if (call.method == 'openMoney') commands.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(app, null));
    await tester.pumpWidget(host(panel(repo, brain: server.brain)));
    await tester.pumpAndSettle();
    await send(tester, question);
    const money = [
      ...moneyExamples,
      'còn tháng này mình tiêu bao nhiêu',
      'chi 50k',
      'tháng này mình tiêu bao nhiêu',
    ];
    for (final text in money) {
      await send(tester, text);
    }
    expect(commands, money);
    expect(server.gemini, hasLength(1));
    expect(reads, ['sleep']);
    expect(await repo.countMessages(), 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Dịch một lượt và chế độ phiên dịch không đọc sức khỏe', (
    tester,
  ) async {
    final repo = InMemoryChatRepository();
    final server = Server(200);
    await tester.pumpWidget(host(panel(repo, brain: server.brain)));
    await tester.pumpAndSettle();
    await send(tester, 'Dịch sang tiếng Anh $question');
    expect(server.gemini, hasLength(1));
    await send(tester, 'Z, làm phiên dịch Việt–Anh');
    expect(reads, isEmpty);
    expect(server.gemini, hasLength(1));
    expect(await repo.countMessages(), 2);
    await send(tester, question);
    expect(reads, ['sleep']);
    expect(server.gemini, hasLength(2));
    final turns = await repo.getRecentMessages();
    expect(turns.map((m) => m.private), [false, false, true, true]);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'Một nguồn lỗi, hai nguồn khác vẫn được đọc, không lộ lỗi hay tọa độ',
    () async {
      final server = Server(200);
      messenger.setMockMethodCallHandler(healthChannel, (call) async {
        if (call.method == 'steps') {
          throw PlatformException(code: 'error', message: 'số giả 765432');
        }
        if (call.method == 'sleep') return sampleSleep();
        return {
          'state': 'ok',
          'rides': [
            {
              'startedAt': DateTime.now().millisecondsSinceEpoch,
              'duration': 3600000,
              'offset': 0,
              'km': 12.3,
              'lat': 123456,
            },
          ],
        };
      });
      final result = await answerHealth(
        healthQuestion('Sức khỏe:', [], DateTime.now())!,
      );
      expect(result.text, contains('Bước chân'));
      expect(result.text, contains('12.30 km'));
      expect(result.text, contains('6 giờ 17 phút'));
      expect(server.gemini, isEmpty);
      for (final field in [
        '765432',
        '123456',
        'startedAt',
        'offset',
        'lat',
        'endedAt',
      ]) {
        expect(result.text, isNot(contains(field)));
      }
    },
  );

  for (final dark in [false, true]) {
    testWidgets('Chat và câu thường tiếp theo · tối $dark', (tester) async {
      await prepare(tester, scale: dark ? 1.4 : 1);
      final repo = InMemoryChatRepository();
      final server = Server(200);
      const ordinary = [
        'Màu gì hợp với xanh lá?',
        'Bạn thử phối với màu kem nhé.',
        'Gợi ý một món ăn nhẹ',
        'Bạn có thể làm bánh mì nướng.',
        'Có món nào dễ làm hơn không?',
        'Bạn thử sữa chua với trái cây nhé.',
        'Gợi ý một hoạt động cuối tuần',
        'Bạn có thể đi dã ngoại.',
        'Mình nên mang theo gì?',
        'Bạn mang theo nước, đồ ăn nhẹ và một tấm thảm nhé.',
      ];
      for (var i = 0; i < 10; i++) {
        await repo.insertMessage(
          ChatMessage.now(
            role: i.isEven ? ChatRole.user : ChatRole.model,
            content: ordinary[i],
          ),
        );
      }
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            home: Scaffold(
              body: Center(child: panel(repo, brain: server.brain)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(healthPrefix), findsOneWidget);
      await send(tester, question);
      expect(reads, ['sleep']);
      expect(server.gemini, hasLength(1));
      expect(server.claude, isEmpty);
      final recent = await repo.getRecentMessages(limit: 2);
      expect(recent.every((m) => m.private), isTrue);
      expect(recent.last.content, startsWith(fakeAnswer));
      expect(find.textContaining('Đã gửi Gemini'), findsOneWidget);
      expect(find.text('AI trên điện thoại'), findsWidgets);
      await capture(tester, dark ? 'ai-dark' : 'ai');
      await send(tester, 'còn tuần trước thì sao');
      expect(reads, ['sleep', 'sleep']);
      expect(
        (await repo.forReply()).contextMemories.join(),
        isNot(contains('6 giờ 17 phút')),
      );
      await send(tester, 'Xin chào');
      expect(server.gemini, hasLength(3));
      expect(server.gemini.last, isNot(contains('6 giờ 17 phút')));
      expect(
        (await repo.getAllMessages()).take(10).map((m) => m.content),
        ordinary,
      );
      await send(tester, 'mục tiêu bước chân mình đạt bao nhiêu ngày');
      expect(reads.last, 'steps');
      expect((await repo.getRecentMessages()).last.private, true);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('Câu thường có chữ ngủ hỏi AI như thường, không đọc số', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'claude_fallback_enabled': true});
    final repo = InMemoryChatRepository();
    final server = Server(429);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: panel(repo, brain: server.brain)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ActionChip>(find.byType(ActionChip).first).label,
      isA<Text>().having((t) => t.data, 'label', healthPrefix),
    );
    await send(tester, 'mình đi ngủ đây');
    expect(reads, isEmpty);
    expect(await repo.countMessages(), 2);
    expect(find.text('mình đi ngủ đây'), findsOneWidget);
    expect(server.gemini, hasLength(2));
    expect(server.claude, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
}
