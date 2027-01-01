import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/phrase_book.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/ai_brain/action_claim.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/ai_routes.dart';
import 'package:petserve/features/ai_brain/chat_question.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart'
    show dailyChannel;
import 'package:petserve/features/health/health_chat.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/voice_conversation.dart';
import 'package:petserve/features/pet_overlay/voice_question.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:petserve/features/remote_desktop/desk_chat.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';
import 'package:petserve/features/shared_memory/controller.dart';
import 'package:petserve/features/shared_memory/model.dart';
import 'package:petserve/features/shared_memory/select.dart';
import 'package:petserve/features/shared_memory/store.dart';
import 'package:petserve/features/shared_memory/talk.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _question = 'Thủ đô nước Pháp ở đâu?';
const _lost = RemoteResult.fail('UNREACHABLE', unreachableMessage);

/// Z Desk giả. Không có mạng, chỉ ghi lại lệnh nhận được.
class _Desk extends ZDeskClient {
  _Desk() : super(store: InMemoryRemoteDesktopStore());
  final calls = <String>[];
  final asked = <Map<String, Object?>>[];
  RemoteResult ready = const RemoteResult.ok({'ready': true});
  List<RemoteResult> asks = [_running];
  List<RemoteResult> gets = [_done()];

  static const _running = RemoteResult.ok({'id': 'q1', 'state': 'running'});
  static RemoteResult _done([
    List<String> memories = const [],
    Map<String, Object?>? remember,
  ]) =>
      RemoteResult.ok({
        'id': 'q1',
        'state': 'done',
        'text': 'Paris, theo PC.',
        'memories': memories,
        'remember': ?remember,
      });

  @override
  Future<RemoteResult> command(
    PairedPeer peer,
    String action, {
    Map<String, Object?> extra = const {},
  }) async {
    calls.add(action);
    switch (action) {
      case 'chat.ready':
        return ready;
      case 'chat.ask':
        asked.add((extra['params']! as Map).cast<String, Object?>());
        return asks.length > 1 ? asks.removeAt(0) : asks.single;
      case 'chat.get':
        return gets.length > 1 ? gets.removeAt(0) : gets.single;
      default:
        return const RemoteResult.ok({'id': 'q1', 'state': 'cancelled'});
    }
  }
}

class _Store extends SharedMemoryStore {
  MemoryBook book = const MemoryBook();
  bool broken = false;
  @override
  Future<MemoryBook> read() async =>
      broken ? throw StateError('hỏng') : book;
  @override
  Future<MemoryBook> update(MemoryBook Function(MemoryBook) run) async =>
      book = run(book);
  @override
  Future<String?> lease() async => null;
}

/// Điều Z nhớ giả, dùng chung cho Chat và giọng nói trong một bài thử.
(SharedMemory, _Store) _useMemory() {
  final store = _Store();
  final memory = SharedMemory(store: store, debounce: Duration.zero);
  SharedMemory.instance = memory;
  addTearDown(() {
    memory.dispose();
    SharedMemory.instance = null;
  });
  return (memory, store);
}

const _callMe = 'Từ giờ gọi mình là Tí nhé';
const _nickname = 'Thích được gọi là Tí';

class _Rig {
  _Rig({bool paired = true}) {
    desk = _Desk();
    brain = AiRouter(
      phone: GeminiAiBrainProvider(
        textOnly: true,
        apiKeyLoader: () async => 'fake',
        configLoader: () async => const AiConfig(
          systemPrompt: 'Bạn là Z.',
          memoryRules: '- Không nhớ chuyện công ty',
        ),
        recall: (_) async => MemorySelection.none,
        httpClient: MockClient((request) async {
          phone.add(request.body);
          if (offline) throw const SocketException('offline');
          await hold?.future;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [part],
                    },
                  },
                ],
              }),
            ),
            200,
          );
        }),
      ),
      desk: DeskChat(
        store: InMemoryRemoteDesktopStore(
          RemoteDesktopState(
            deviceId: 'p',
            keys: DeviceKeys(
              signSeed: List.filled(32, 1),
              agreeSeed: List.filled(32, 2),
            ),
            desk: paired
                ? const PairedPeer(
                    name: 'PC',
                    host: '100.64.0.1',
                    port: 1,
                    peerKey: 'x',
                  )
                : null,
          ),
        ),
        client: desk,
        poll: const Duration(milliseconds: 10),
        limit: const Duration(milliseconds: 300),
      ),
    );
  }
  late final _Desk desk;
  late final AiRouter brain;
  final repo = InMemoryChatRepository();
  final phone = <String>[];
  bool offline = false;
  Completer<void>? hold;
  Map<String, Object?> part = {'text': 'Paris, theo điện thoại.'};

  Future<void> open(WidgetTester tester, {bool overlay = false}) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 332,
              height: 460,
              child: MiniChatPanel(
                memoryRepository: repo,
                aiBrain: brain,
                onClose: () {},
                onOpenApp: overlay ? () async => true : null,
                petRendererBuilder: (size) =>
                    PlaceholderPetRenderer(size: size),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pump();
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

String _input(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Chọn ngả', () {
    test('PC mở AI thì hỏi PC, điện thoại không gọi AI nào', () async {
      final r = _Rig()..desk.gets = [_Desk._running, _Desk._done(['m1'])];
      final routes = <String>[];
      final reply = await r.brain.generateReply(
        prompt: _question,
        contextMemories: ['user: Chào Z', 'model: Z nghe đây'],
        actions: ChatActionContext(
          current: () async => true,
          confirm: (_) async => fail('AI không được xin làm gì.'),
          onRoute: routes.add,
        ),
      );
      expect(reply.text, 'Paris, theo PC.');
      expect(reply.modelUsed, deskModel);
      expect(reply.metadata['memories'], ['m1']);
      expect(routes, [deskModel]);
      expect(r.phone, isEmpty);
      expect(r.desk.calls, ['chat.ready', 'chat.ask', 'chat.get', 'chat.get']);
      expect(r.desk.asked.single['history'], [
        {'role': 'user', 'text': 'Chào Z'},
        {'role': 'model', 'text': 'Z nghe đây'},
      ]);
    });

    for (final (name, paired, ready, ask) in [
      ('chưa ghép', false, const RemoteResult.ok({'ready': true}), null),
      ('PC tắt', true, _lost, null),
      (
        'AI trên PC khóa',
        true,
        const RemoteResult.ok({'ready': false, 'reason': 'locked'}),
        null,
      ),
      (
        'Z Desk bản cũ',
        true,
        const RemoteResult.fail('UNKNOWN_ACTION', 'lạ'),
        null,
      ),
      (
        'PC từ chối nhận',
        true,
        const RemoteResult.ok({'ready': true}),
        const RemoteResult.fail('JOB_STATE', 'AI trên PC chưa sẵn sàng.'),
      ),
    ]) {
      test('$name thì hỏi AI trên điện thoại một lần', () async {
        final r = _Rig(paired: paired)..desk.ready = ready;
        if (ask != null) r.desk.asks = [ask];
        final reply = await r.brain.generateReply(prompt: _question);
        expect(reply.text, 'Paris, theo điện thoại.');
        expect(routeLabel(reply.modelUsed), 'AI trên điện thoại');
        expect(r.phone, hasLength(1));
        expect(r.desk.asked, hasLength(ask == null ? 0 : 1));
      });
    }

    for (final (name, asks, gets) in [
      ('mất mạng lúc gửi', [_lost], [_lost]),
      ('mất mạng khi chờ', [_Desk._running], [_lost]),
      (
        'AI trên PC lỗi',
        [_Desk._running],
        [
          const RemoteResult.ok({
            'id': 'q1',
            'state': 'failed',
            'error': 'AI trên PC chưa trả lời được.',
          }),
        ],
      ),
      (
        'PC khởi động lại',
        [_Desk._running],
        [const RemoteResult.fail('JOB_NOT_FOUND', 'x')],
      ),
    ]) {
      test('$name thì không tự gửi lại cho AI khác', () async {
        final r = _Rig();
        r.desk
          ..asks = asks
          ..gets = gets;
        final reply = await r.brain.generateReply(prompt: _question);
        expect(reply.isError, isTrue);
        expect(reply.errorCode, deskNoReply);
        expect(r.phone, isEmpty);
        expect(r.desk.asked.map((p) => p['requestId']).toSet(), hasLength(1));
      });
    }

    test('gửi lại cùng mã khi rớt mạng một nhịp, vẫn nhận được trả lời', () async {
      final r = _Rig()..desk.asks = [_lost, _Desk._running];
      final reply = await r.brain.generateReply(prompt: _question);
      expect(reply.text, 'Paris, theo PC.');
      expect(r.desk.asked, hasLength(2));
      expect(r.desk.asked.first['requestId'], r.desk.asked.last['requestId']);
    });

    test('tin trước cắt vừa một gói lệnh, câu quá dài thì để điện thoại hỏi', () async {
      final lines = [for (var i = 0; i < 12; i++) 'user: ${'ế' * 700} $i'];
      final kept = DeskChat.fitHistory(lines, 9000);
      expect(kept.last['text'], endsWith(' 11'));
      expect(utf8.encode(jsonEncode(kept)).length, lessThan(9001));
      expect(DeskChat.fitHistory(lines, 10), isEmpty);
      final r = _Rig();
      await r.brain.generateReply(prompt: 'ế' * 3500);
      expect(r.desk.asked, isEmpty);
      expect(r.phone, hasLength(1));
    });
  });

  test('AI trên điện thoại chỉ nhận chữ, đòi công cụ thì bỏ', () async {
    final r = _Rig(paired: false);
    await r.brain.generateReply(prompt: _question);
    final body = jsonDecode(r.phone.single) as Map;
    expect(body.keys, unorderedEquals(['contents', 'systemInstruction']));
    final system = body['systemInstruction']['parts'].single['text'] as String;
    expect(system, contains(GeminiAiBrainProvider.textOnlyRules));
    expect(system, isNot(contains('Đăng nhập Google')));
    r.part = {
      'functionCall': {'name': 'manage_alarm', 'args': {}},
    };
    final reply = await r.brain.generateReply(prompt: _question);
    expect(reply.isError, isTrue);
    expect(reply.errorCode, 'TEXT_ONLY_TOOL_CALL');
  });

  group('Việc phải ở lại máy', () {
    const money = [
      'Sáng nay ăn phở 45k',
      'chi 200k cho xe đạp hôm nay',
      'Vừa nhận lương 20 triệu',
      'Tháng này mình tiêu bao nhiêu',
      'Còn bao nhiêu tiền trong ví?',
      'Mình còn nợ ai bao nhiêu',
      'Viết báo cáo: hôm nay chi 200k tiền xăng',
      'Tóm tắt giúp mình\nLương tháng này 20 triệu\nTrả nợ 5 triệu',
      'Dịch sang tiếng Anh: số dư của mình còn 3 triệu',
      'Tóm tắt ghi chú riêng của mình',
      'Ghi chú riêng: mã tủ đồ',
    ];
    for (final overlay in [false, true]) {
      testWidgets('không tạo yêu cầu nào tới AI · Z nổi $overlay', (
        tester,
      ) async {
        final r = _Rig();
        const app = MethodChannel('petserve/app');
        final messenger = tester.binding.defaultBinaryMessenger;
        const alarm = MethodChannel('com.petserve/alarm');
        messenger.setMockMethodCallHandler(app, (_) async => null);
        messenger.setMockMethodCallHandler(alarm, (_) async => null);
        messenger.setMockMethodCallHandler(dailyChannel, (_) async => false);
        addTearDown(() {
          for (final channel in [app, alarm, dailyChannel]) {
            messenger.setMockMethodCallHandler(channel, null);
          }
        });
        await r.open(tester, overlay: overlay);
        for (final text in money) {
          await _send(tester, text);
          await _wait(tester);
        }
        expect(r.phone, isEmpty);
        expect(r.desk.calls, isEmpty);
        expect(await r.repo.countMessages(), 0);
        await tester.pumpWidget(const SizedBox());
      });
    }

    test('lượt cũ có tiền bạc không đi kèm câu hỏi', () async {
      final r = _Rig(paired: false);
      for (final (role, text) in [
        (ChatRole.user, 'Hôm nay chi 200k tiền xăng'),
        (ChatRole.model, 'Đã ghi khoản xăng'),
        (ChatRole.user, 'Kể chuyện vui'),
        (ChatRole.model, 'Chuyện con mèo'),
      ]) {
        await r.repo.insertMessage(ChatMessage.now(role: role, content: text));
      }
      await ChatQuestion(r.repo, r.brain).ask(_question);
      expect(r.phone.single, isNot(contains('xăng')));
      expect(r.phone.single, contains('Chuyện con mèo'));
    });

    test('hỏi mua đồ là câu cho AI, không phải khoản chi', () {
      for (final text in [
        'Nên mua xe máy nào tầm 40 triệu',
        'Điện thoại nào tốt dưới 5 triệu?',
        'Mua gì tặng mẹ tầm 500k',
        'Chiều nay mưa bao nhiêu mm',
        'Làm sao tiết kiệm điện',
      ]) {
        expect(MoneyCommand.parse(text), isNull, reason: text);
        expect(Planner.keepsLocal(text), isFalse, reason: text);
        expect(Planner.parse(text, 0, DateTime.now()), isNull, reason: text);
      }
      for (final text in [
        'hôm nay ăn trưa 60k rồi đi bộ về',
        'Ai cho mình vay 2 triệu',
        'mua cà phê gì đó 35k sáng nay',
        'Mua xe máy 40 triệu',
      ]) {
        expect(MoneyCommand.parse(text), isNotNull, reason: text);
        expect(Planner.keepsLocal(text), isTrue, reason: text);
      }
      // Không có số tiền nên không phải lệnh thu chi, nhưng vẫn ở lại máy.
      for (final text in [
        'Thẻ tín dụng còn nợ bao nhiêu',
        'Mình còn nợ ai',
        'Chuyển khoản cho Nam',
      ]) {
        expect(Planner.keepsLocal(text), isTrue, reason: text);
      }
      expect(Planner.keepsLocal('Thẻ tín dụng nào hoàn tiền tốt'), isFalse);
    });

    test('câu nhờ viết đi thẳng AI, chữ dán và lệnh thì không', () {
      for (final text in [
        'Dịch sang tiếng Anh: chào buổi sáng',
        'Tóm tắt: nhắc mình họp lúc 8 giờ',
        'Giải thích lạm phát là gì',
        'Viết lời chúc sinh nhật',
        'Mình sắp đi Đà Lạt\nGợi ý lịch 3 ngày',
      ]) {
        expect(Planner.forAi(text), isTrue, reason: text);
      }
      for (final text in [
        'Bật phiên dịch',
        'Dịch vụ rửa xe hết 50k',
        'ChatGPT: xóa lịch',
        'Tài liệu:\nđếm ngược 5 phút',
        'Đếm ngược 10 phút',
        'Nhắc mua sữa ngày mai 8 giờ\nNhắc họp ngày mai 9 giờ',
      ]) {
        expect(Planner.forAi(text), isFalse, reason: text);
      }
      // Câu hỏi có dấu phẩy không bị coi là nhiều lệnh.
      expect(
        Planner.parse(
          'Nếu trời mưa, hôm nay nên mặc gì',
          0,
          DateTime.now(),
        ),
        isNull,
      );
    });
  });

  group('Trong Chat', () {
    for (final overlay in [false, true]) {
      testWidgets('ghi rõ ngả trả lời, lưu cả câu hỏi · Z nổi $overlay', (
        tester,
      ) async {
        final r = _Rig();
        await r.open(tester, overlay: overlay);
        await _send(tester, _question);
        await _wait(tester);
        expect(find.text('Paris, theo PC.'), findsOneWidget);
        expect(find.text('AI trên PC'), findsOneWidget);
        expect(_input(tester), isEmpty);
        r.desk.ready = _lost;
        await _send(tester, 'Còn nước Ý thì sao');
        await _wait(tester);
        expect(find.text('AI trên điện thoại'), findsOneWidget);
        final saved = await r.repo.getAllMessages();
        expect(saved.map((m) => m.role.name), [
          'user',
          'model',
          'user',
          'model',
        ]);
        expect(saved.every((m) => !m.private), isTrue);
        expect(r.phone.single, contains('Paris, theo PC.'));
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('mất mạng thì nói rõ, câu nguyên trong ô nhập, không lưu gì', (
      tester,
    ) async {
      final r = _Rig(paired: false)..offline = true;
      await r.open(tester);
      await _send(tester, '  $_question ');
      await _wait(tester);
      expect(_input(tester), '  $_question ');
      expect(find.textContaining('mất kết nối'), findsOneWidget);
      expect(await r.repo.countMessages(), 0);
      expect(r.phone, hasLength(1));
      r.offline = false;
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await _wait(tester);
      expect(find.text('Paris, theo điện thoại.'), findsOneWidget);
      expect(_input(tester), isEmpty);
      expect(await r.repo.countMessages(), 2);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('PC đã nhận mà im thì chỉ hỏi điện thoại khi bấm', (
      tester,
    ) async {
      final r = _Rig()..desk.gets = [const RemoteResult.fail('X', 'x')];
      await r.open(tester);
      await _send(tester, _question);
      await _wait(tester);
      expect(r.phone, isEmpty);
      expect(_input(tester), _question);
      await tester.tap(find.byKey(const Key('ask-phone-ai')));
      await _wait(tester);
      expect(r.phone, hasLength(1));
      expect(r.desk.asked, hasLength(1));
      expect(find.text('Paris, theo điện thoại.'), findsOneWidget);
      expect(find.byKey(const Key('ask-phone-ai')), findsNothing);
      expect(_input(tester), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('AI nhận đã hẹn giờ thì Z nói thật là chưa làm', (tester) async {
      final r = _Rig(paired: false)
        ..part = {'text': 'Đã bắt đầu đếm ngược 15 phút.'};
      await r.open(tester);
      await _send(tester, 'Cho bộ hẹn giờ chạy 15 phút giúp');
      await _wait(tester);
      expect(r.phone, hasLength(1));
      expect(find.textContaining('Z chưa làm việc này'), findsOneWidget);
      expect(find.textContaining('Đã bắt đầu'), findsNothing);
      final answer = (await r.repo.getAllMessages()).last;
      expect(answer.content, ActionClaim.notDone);
      expect(answer.modelUsed, localModel);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('bấm Dừng thì trả câu lại, kết quả muộn không vào Chat', (
      tester,
    ) async {
      final r = _Rig(paired: false)..hold = Completer<void>();
      await r.open(tester);
      await _send(tester, _question);
      await _wait(tester);
      expect(find.text(_question), findsOneWidget);
      expect(find.text('Đang hỏi AI trên điện thoại…'), findsWidgets);
      await tester.tap(find.byKey(const Key('stop-asking')));
      await tester.pump();
      expect(_input(tester), _question);
      r.hold!.complete();
      await _wait(tester);
      expect(await r.repo.countMessages(), 0);
      expect(find.text('Paris, theo điện thoại.'), findsNothing);
      expect(_input(tester), _question);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('đóng khung chat rồi mở lại vẫn thấy câu trả lời', (
      tester,
    ) async {
      final r = _Rig(paired: false)..hold = Completer<void>();
      await r.open(tester);
      await _send(tester, _question);
      await _wait(tester);
      await tester.pumpWidget(const SizedBox());
      r.hold!.complete();
      await _wait(tester);
      await r.open(tester);
      expect(find.text('Paris, theo điện thoại.'), findsOneWidget);
      expect(r.phone, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('dòng điều Z nhớ mở đúng điều đã gửi, đã quên thì không còn chữ', (
      tester,
    ) async {
      final store = _Store();
      final memory = SharedMemory(store: store, debounce: Duration.zero);
      SharedMemory.instance = memory;
      addTearDown(() {
        memory.dispose();
        SharedMemory.instance = null;
      });
      final a = await memory.add('Mẫu thích trà ít đường');
      final b = await memory.add('Mẫu dùng Flutter');
      final r = _Rig()..desk.gets = [_Desk._done([a.id, b.id])];
      await r.open(tester);
      await _send(tester, _question);
      await _wait(tester);
      final line = find.text('Dùng 2 điều Z nhớ ›');
      expect(line, findsOneWidget);
      final note = (await r.repo.getAllMessages()).last.sentNote!;
      expect(note, isNot(contains('Mẫu')));
      await memory.forget(b.id);
      await tester.tap(line);
      await _wait(tester);
      expect(find.text('Mẫu thích trà ít đường'), findsOneWidget);
      expect(find.text('Mẫu dùng Flutter'), findsNothing);
      expect(find.textContaining('1 điều đã quên'), findsOneWidget);
      expect(find.text('Mở Điều Z nhớ'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('câu sức khỏe không qua PC, tin giữ riêng', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        healthChannel,
        (call) async => {
          'state': 'ok',
          'days': [
            {
              'day': DateTime.now().toIso8601String().split('T').first,
              'steps': 3210,
            },
          ],
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(healthChannel, null));
      final r = _Rig();
      await r.open(tester);
      await _send(tester, 'Hôm nay mình đi được bao nhiêu bước');
      await _wait(tester);
      expect(r.desk.calls, isEmpty);
      expect(r.phone.single, contains('3210 bước'));
      expect((await r.repo.getAllMessages()).every((m) => m.private), isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Z tự nhớ', () {
    String system(_Rig r) =>
        (jsonDecode(r.phone.last) as Map)['systemInstruction']['parts']
                .single['text']
            as String;

    for (final paired in [false, true]) {
      testWidgets('lưu, báo một dòng, Hoàn tác được · PC $paired', (
        tester,
      ) async {
        final (memory, _) = _useMemory();
        final r = _Rig(paired: paired)
          ..part = {'text': 'Được, Z gọi vậy.\n[[NHỚ me]] $_nickname'}
          ..desk.gets = [
            _Desk._done(const [], {
              'kind': 'me',
              'text': _nickname,
              'ask': false,
            }),
          ];
        await r.open(tester);
        await _send(tester, _callMe);
        await _wait(tester);
        expect(find.textContaining('[['), findsNothing);
        expect(find.text('Đã nhớ: $_nickname'), findsOneWidget);
        expect(memory.items.single.kind, MemoryKind.me);
        // Một lượt hỏi là đủ, và lời dặn trong rules/memory.md có đi kèm.
        if (paired) {
          expect(r.phone, isEmpty);
          expect(r.desk.asked.single['remember'], isTrue);
          expect(
            r.desk.asked.single['memoryRules'],
            '- Không nhớ chuyện công ty',
          );
        } else {
          expect(r.phone, hasLength(1));
          expect(system(r), contains('GHI NHỚ'));
          expect(system(r), contains('Không nhớ chuyện công ty'));
        }
        // Lịch sử chat chỉ giữ mã.
        final note = (await r.repo.getAllMessages()).last.sentNote!;
        expect(note, isNot(contains('Tí')));
        await tester.tap(find.text('Hoàn tác'));
        await _wait(tester);
        expect(memory.items, isEmpty);
        expect(find.text('Đã bỏ điều vừa nhớ.'), findsOneWidget);
        expect(find.textContaining(_nickname), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      });
    }

    testWidgets('chuyện nhạy cảm thì hỏi trước, Thôi là không lưu', (
      tester,
    ) async {
      final (memory, _) = _useMemory();
      final r = _Rig(paired: false)
        ..part = {'text': 'Canh rau.\n[[NHỚ me]] Dị ứng tôm'};
      await r.open(tester);
      const text = 'Mình dị ứng tôm, gợi ý món tối';
      await _send(tester, text);
      await _wait(tester);
      final card = find.text('Z nhớ điều này nhé? “Dị ứng tôm”');
      expect(card, findsOneWidget);
      expect(memory.items, isEmpty);
      await tester.tap(find.text('Thôi'));
      await _wait(tester);
      expect(card, findsNothing);
      expect(memory.items, isEmpty);
      await _send(tester, text);
      await _wait(tester);
      await tester.tap(find.text('Nhớ'));
      await _wait(tester);
      expect(memory.items.single.text, 'Dị ứng tôm');
      expect(find.text('Đã nhớ: Dị ứng tôm'), findsOneWidget);
      await tester.tap(find.text('Hoàn tác'));
      await _wait(tester);
      expect(memory.items, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    test('nghiệm thu: 20 cuộc chat có bí mật giả, hai ngả, không lọt vào kho', () async {
      final chats =
          (jsonDecode(
                    File('test/fixtures/auto_memory_vectors.json')
                        .readAsStringSync()
                        .replaceAll('{A35}', 'a' * 35),
                  )
                  as Map)['chats']
              as List;
      final (_, store) = _useMemory();
      for (final paired in [false, true]) {
        for (final c in chats) {
          final question = c['question'] as String;
          final proposed = (c['answer'] as String).split(']] ').last;
          final r = _Rig(paired: paired)
            ..part = {'text': c['answer']}
            ..desk.gets = [
              _Desk._done(const [], {
                'kind': 'me',
                'text': proposed,
                'ask': true,
              }),
            ];
          final answer = await ChatQuestion(r.repo, r.brain).ask(question);
          expect(answer.saved, isTrue);
          expect(answer.remembered, isFalse, reason: question);
          expect(answer.ask, isNull, reason: question);
          if (paired) {
            expect(r.desk.asked.single.containsKey('remember'), isFalse);
          } else {
            expect(system(r), isNot(contains('GHI NHỚ')), reason: question);
          }
          expect(
            pickTalk(
              talkExchangesOf(await r.repo.getAllMessages()),
              DateTime.now().millisecondsSinceEpoch,
            ),
            isEmpty,
            reason: question,
          );
        }
      }
      expect(store.book.items, isEmpty);
    });

    test('bằng giọng nói: báo một câu ngắn, không đọc dòng đề xuất', () async {
      final (memory, _) = _useMemory();
      final r = _Rig(paired: false)
        ..part = {'text': 'Được, Z gọi vậy.\n[[NHỚ me]] $_nickname'};
      final reply = await askByVoice(ChatQuestion(r.repo, r.brain), _callMe);
      expect(reply!.text, 'Được, Z gọi vậy. Z đã nhớ thêm một điều.');
      expect(memory.items, hasLength(1));
    });

    test('kho hỏng hay đầy vẫn có câu trả lời', () async {
      final (_, store) = _useMemory();
      store.broken = true;
      final r = _Rig(paired: false)
        ..part = {'text': 'Được.\n[[NHỚ me]] $_nickname'};
      final answer = await ChatQuestion(r.repo, r.brain).ask(_callMe);
      expect(answer.response.text, 'Được.');
      expect(answer.saved, isTrue);
      expect(answer.remembered, isFalse);
    });
  });

  group('Tiếp chuyện', () {
    testWidgets('chuyển các lượt hỏi AI sang PC, bỏ câu tại máy và sức khỏe', (
      tester,
    ) async {
      final (_, store) = _useMemory();
      final r = _Rig(paired: false);
      for (final (q, a, model, private) in [
        ('Mình ngủ thế nào', 'Ngủ đủ.', deskModel, true),
        ('Đếm ngược 5 phút', 'Đã đặt.', localModel, false),
        ('Hôm nay chi 200k tiền xăng', 'Đã ghi.', deskModel, false),
        ('Đặt báo thức 6h', 'Mình đã đặt báo thức lúc 6 giờ.', deskModel, false),
        ('Viết hộ thư mời', 'Mời bạn tới dự.', deskModel, false),
      ]) {
        await r.repo.insertMessage(
          ChatMessage.now(role: ChatRole.user, content: q, private: private),
        );
        await r.repo.insertMessage(
          ChatMessage.now(
            role: ChatRole.model,
            content: a,
            modelUsed: model,
            private: private,
          ),
        );
      }
      await r.open(tester);
      await tester.tap(find.byKey(const Key('mini_chat_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp chuyện trên PC'));
      await tester.pumpAndSettle();
      expect(store.book.talk!.turns, [
        (user: true, text: 'Viết hộ thư mời'),
        (user: false, text: 'Mời bạn tới dự.'),
      ]);
      expect(find.textContaining('Đã chuyển 1 lượt'), findsOneWidget);
      expect(r.phone, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    for (final overlay in [false, true]) {
      testWidgets('nhận chuyện từ PC rồi hỏi tiếp · Z nổi $overlay', (
        tester,
      ) async {
        final (memory, store) = _useMemory();
        Talk talk(String id) => Talk(
          id: id,
          from: MemorySide.desk,
          at: memory.now(),
          turns: const [
            (user: true, text: 'Viết hộ thư mời'),
            (user: false, text: 'Mời bạn tới dự.'),
          ],
        );
        store.book = store.book.withTalks(inbox: talk('talk-pc-1'));
        final r = _Rig(paired: false);
        await r.open(tester, overlay: overlay);
        expect(find.text('Tiếp chuyện từ PC: “Viết hộ thư mời”'), findsOneWidget);
        await tester.tap(find.text('Tiếp tục'));
        await _wait(tester);
        expect(find.byKey(const Key('talk-inbox')), findsNothing);
        expect(find.text('Mời bạn tới dự.'), findsOneWidget);
        expect(find.text('AI trên PC'), findsOneWidget);
        await _send(tester, 'Viết ngắn hơn');
        await _wait(tester);
        expect(r.phone.single, contains('Mời bạn tới dự.'));
        // Bỏ qua thì không vào lịch sử chat.
        final before = await r.repo.countMessages();
        store.book = store.book.receiveTalk(talk('talk-pc-2'), memory.now());
        await memory.load();
        await tester.pump();
        await tester.tap(find.text('Bỏ qua'));
        await _wait(tester);
        expect(find.byKey(const Key('talk-inbox')), findsNothing);
        expect(await r.repo.countMessages(), before);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      });
    }
  });

  group('AI đọc giúp câu Z chưa hiểu', () {
    final calls = <MethodCall>[];
    setUp(() {
      calls.clear();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.petserve/alarm');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'taskZone' ? 'Asia/Ho_Chi_Minh' : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });
    List<Object?> started() => [
      for (final c in calls)
        if (c.method == 'startCountdown') c.arguments,
    ];
    const odd = 'canh cho tao 15 phút tám hiệp coi';

    for (final overlay in [false, true]) {
      testWidgets('hiện thẻ, bấm Làm mới chạy, lần sau không hỏi AI · $overlay', (
        tester,
      ) async {
        final r = _Rig(paired: false)
          ..part = {'text': '[[VIỆC]] Đếm ngược 15 phút 8 lượt'};
        await r.open(tester, overlay: overlay);
        await _send(tester, odd);
        await _wait(tester);
        expect(r.phone.single, contains('VIỆC Z LÀM ĐƯỢC'));
        expect(find.textContaining(odd), findsOneWidget);
        expect(find.text('Mình hiểu là…'), findsOneWidget);
        expect(find.text('Đếm ngược 15 phút 8 lượt'), findsOneWidget);
        expect(started(), isEmpty);
        expect(await PhraseBook.find(odd), isNull);

        await tester.tap(find.text('Làm'));
        await _wait(tester);
        expect(started(), [
          {'seconds': 900, 'rounds': 8, 'restSeconds': 0},
        ]);
        expect(find.textContaining('Đã bắt đầu 8 lượt'), findsOneWidget);

        await _send(tester, 'canh cho tao 20 phút tám hiệp coi');
        await _wait(tester);
        debugPrint('DBG ${[for (final w in tester.widgetList<Text>(find.byType(Text))) w.data].join(' | ')} ${calls.map((c) => c.method)}');
        expect(r.phone, hasLength(1));
        expect(started().last, {
          'seconds': 1200,
          'rounds': 8,
          'restSeconds': 0,
        });
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('bấm Hủy thì không chạy và không học', (tester) async {
      final r = _Rig(paired: false)
        ..part = {'text': '[[VIỆC]] Đếm ngược 15 phút 8 lượt'};
      await r.open(tester);
      await _send(tester, odd);
      await _wait(tester);
      await tester.tap(find.text('Hủy'));
      await _wait(tester);
      expect(find.text('Mình hiểu là…'), findsNothing);
      expect(started(), isEmpty);
      expect(await PhraseBook.list(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('AI trên PC hỏi lại, bấm một lựa chọn rồi vẫn chờ Làm', (
      tester,
    ) async {
      final r = _Rig()
        ..desk.gets = [
          const RemoteResult.ok({
            'id': 'q1',
            'state': 'done',
            'text':
                '[[CHƯA RÕ]] 23 giờ mỗi ngày, hay ngày 23 hằng tháng?\n'
                '[[CHỌN]] Nhắc nhập sổ lúc 23 giờ mỗi ngày\n'
                '[[CHỌN]] Nhắc nhập sổ lúc 9 giờ sáng mỗi tháng ngày 23\n'
                '[[CHỌN]] Bắn pháo hoa',
          }),
        ];
      await r.open(tester, overlay: true);
      await _send(tester, 'vụ nhập sổ cứ 23 là réo nha');
      await _wait(tester);
      expect(r.desk.asked.single['commands'], isTrue);
      expect(r.phone, isEmpty);
      expect(find.byKey(const Key('guess-choices')), findsOneWidget);
      expect(find.text('Bắn pháo hoa'), findsNothing);
      await tester.tap(find.text('Nhắc nhập sổ lúc 23 giờ mỗi ngày'));
      await _wait(tester);
      expect(find.text('Nhắc · nhập sổ'), findsOneWidget);
      expect(find.text('Làm'), findsOneWidget);
      expect(calls.where((c) => c.method == 'putReminder'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('gõ câu trả lời thì AI ghép với câu trước', (tester) async {
      final r = _Rig(paired: false)
        ..part = {'text': '[[CHƯA RÕ]] Bạn muốn đếm bao lâu?'};
      await r.open(tester);
      await _send(tester, 'canh giờ luộc trứng coi');
      await _wait(tester);
      expect(find.text('Bạn muốn đếm bao lâu?'), findsOneWidget);
      r.part = {'text': '[[VIỆC]] Đếm ngược 7 phút'};
      await _send(tester, 'bảy phút');
      await _wait(tester);
      expect(r.phone.last, contains('canh giờ luộc trứng coi'));
      expect(r.phone.last, contains('Bạn muốn đếm bao lâu?'));
      await tester.tap(find.text('Làm'));
      await _wait(tester);
      expect(started(), [
        {'seconds': 420},
      ]);
      // "Bảy phút" một mình không phải cách nói để học.
      expect(await PhraseBook.list(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    for (final bad in [
      '[[VIỆC]] Bật đèn phòng khách',
      '[[VIỆC]] {"action":"start"}',
      '[[VIỆC',
    ]) {
      testWidgets('AI viết "$bad" thì không chạy gì, Z gợi ý việc gần giống', (
        tester,
      ) async {
        final r = _Rig(paired: false)..part = {'text': bad};
        await r.open(tester);
        await _send(tester, odd);
        await _wait(tester);
        expect(find.textContaining('[['), findsNothing);
        expect(find.text(ChatQuestion.unsure), findsOneWidget);
        expect(find.text('Đếm ngược 15 phút 8 lượt'), findsOneWidget);
        expect(calls.where((c) => c.method == 'startCountdown'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('mất mạng thì gợi ý, bấm gợi ý vẫn hiện thẻ', (tester) async {
      final r = _Rig(paired: false)..offline = true;
      await r.open(tester, overlay: true);
      await _send(tester, odd);
      await _wait(tester);
      expect(_input(tester), odd);
      await tester.tap(find.text('Đếm ngược 15 phút 8 lượt'));
      await _wait(tester);
      expect(find.text('Mình hiểu là…'), findsOneWidget);
      expect(_input(tester), isEmpty);
      expect(started(), isEmpty);
      await tester.tap(find.text('Làm'));
      await _wait(tester);
      expect(started(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('tiền bạc và ghi chú riêng không tới AI, Z tự hỏi lại', (
      tester,
    ) async {
      final r = _Rig();
      await r.open(tester, overlay: true);
      for (final (text, label) in [
        ('tuần sau nhớ đóng tiền học cho con 2 triệu', 'Mở MoneyFlow'),
        ('mình còn nợ ai', 'Mở MoneyFlow'),
        ('xem giúp ghi chú riêng về Nam', 'Viết ghi chú riêng…'),
      ]) {
        await _send(tester, text);
        await _wait(tester);
        expect(find.text(label), findsOneWidget, reason: text);
      }
      expect(r.desk.asked, isEmpty);
      expect(r.phone, isEmpty);
      expect(await r.repo.countMessages(), 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('câu hỏi thường vẫn được trả lời thường', (tester) async {
      final r = _Rig(paired: false);
      await r.open(tester);
      await _send(tester, _question);
      await _wait(tester);
      expect(find.text('Paris, theo điện thoại.'), findsOneWidget);
      expect(find.byKey(const Key('guess-choices')), findsNothing);
      expect(find.text('Làm'), findsNothing);
      // Nhờ dịch hay viết thì không kèm bảng việc.
      await _send(tester, 'Dịch sang tiếng Anh: canh cho tao 15 phút');
      await _wait(tester);
      expect(r.phone.last, isNot(contains('VIỆC Z LÀM ĐƯỢC')));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Bằng giọng nói', () {
    Future<VoiceConversation> voice(_Rig r, {Duration? patience}) async =>
        VoiceConversation(
          runner: ActionRunner(ActionSlot(r.repo)),
          revision: await r.repo.revision(),
          ready: () async => true,
          show: (_, _) {},
          continuous: true,
          ask: (words, answering) => askByVoice(
            ChatQuestion(r.repo, r.brain),
            words,
            answering: answering,
            patience: patience ?? const Duration(seconds: 5),
          ),
        );

    test('đọc câu trả lời, hỏi tiếp được, nói lại được', () async {
      final r = _Rig();
      final v = await voice(r);
      expect((await v.hear(_question)).text, 'Paris, theo PC.');
      expect((await v.hear('nói lại')).text, 'Paris, theo PC.');
      r.desk.ready = _lost;
      expect((await v.hear('còn nước Ý')).text, 'Paris, theo điện thoại.');
      expect(await r.repo.countMessages(), 4);
    });

    test('tiền bạc và một tiếng lẻ không gửi AI', () async {
      final r = _Rig();
      final v = await voice(r);
      for (final text in ['alo', 'mình còn tiền không', 'chuyển khoản cho Nam']) {
        expect((await v.hear(text)).draft, text, reason: text);
      }
      expect((await v.hear('ghi chú riêng mã tủ')).note, isNotNull);
      expect(r.desk.calls, isEmpty);
      expect(r.phone, isEmpty);
    });

    test('lỗi thì nói lý do và giữ câu, không đọc mã lỗi', () async {
      final r = _Rig(paired: false)..offline = true;
      final reply = await (await voice(r)).hear(_question);
      expect(reply.draft, _question);
      expect(reply.text, contains('mạng'));
      expect(reply.text, isNot(contains('NETWORK_ERROR')));
      expect(reply.handsFree.text, reply.text);
      expect(await r.repo.countMessages(), 0);
    });

    test('AI hiểu giúp, nói Đồng ý mới chạy, nói câu khác thì hiểu lại', () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.petserve/alarm');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final r = _Rig(paired: false)
        ..part = {'text': '[[VIỆC]] Đếm ngược 15 phút'};
      final v = await voice(r);
      var reply = await v.hear('canh cho tao một khắc coi');
      expect(reply.text, 'Mình hiểu là Đếm ngược 15 phút. Bạn đồng ý hay hủy?');
      expect(calls.where((c) => c.method == 'startCountdown'), isEmpty);
      r.part = {
        'text':
            '[[CHƯA RÕ]] Mười hay mười hai phút?\n'
            '[[CHỌN]] Đếm ngược 10 phút\n[[CHỌN]] Đếm ngược 12 phút',
      };
      reply = await v.hear('không phải, cỡ chục phút thôi');
      expect(reply.text, contains('Hai, Đếm ngược 12 phút.'));
      reply = await v.hear('số hai');
      expect(reply.text, contains('Mình hiểu là Đếm ngược 12 phút'));
      reply = await v.hear('đồng ý');
      expect(reply.text, 'Đã bắt đầu đếm ngược 12 phút.');
      expect(
        calls.singleWhere((c) => c.method == 'startCountdown').arguments,
        {'seconds': 720},
      );
      expect(r.phone, hasLength(2));
    });

    test('AI chậm thì ngừng chờ, câu trả lời vẫn vào Chat', () async {
      final r = _Rig(paired: false)..hold = Completer<void>();
      final v = await voice(r, patience: const Duration(milliseconds: 20));
      final reply = await v.hear(_question);
      expect(reply.finish, isTrue);
      expect(reply.text, contains('trong Chat'));
      expect(await r.repo.countMessages(), 0);
      r.hold!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        (await r.repo.getAllMessages()).last.content,
        'Paris, theo điện thoại.',
      );
    });

    test('câu dài chỉ đọc phần đầu, bỏ ký hiệu', () {
      expect(spokenAnswer('**Paris** (HTTP_500).'), 'Paris.');
      final long = List.generate(20, (i) => 'Đây là ý số $i khá dài.').join(' ');
      final spoken = spokenAnswer(long);
      expect(spoken.length, lessThan(280));
      expect(spoken, endsWith('Phần còn lại ở trong Chat.'));
      expect(spokenAnswer('a ' * 300), contains('…'));
    });
  });
}
