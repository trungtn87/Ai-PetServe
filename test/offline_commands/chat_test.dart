import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/claude_fallback_store.dart';
import 'package:petserve/features/ai_brain/claude_transport.dart';
import 'package:petserve/features/health/health_chat.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart';
import 'package:petserve/features/personal_memory/personal_memory_screen.dart';
import 'package:petserve/features/personal_memory/private_note_host.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:petserve/features/remote_desktop/desk_jobs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Desk extends ChangeNotifier implements DeskJobController {
  _Desk(this.enabled);
  final sent = <String>[];
  final requests = <Uri>[];
  @override
  bool enabled;
  @override
  bool get available => true;
  @override
  bool get busy => false;
  @override
  String get deskName => 'PC';
  @override
  DeskJob? get job => null;
  @override
  String? get notice => null;
  @override
  Future<void> attach() async {}
  @override
  void detach() {}
  @override
  Future<bool> submit(String text) async {
    sent.add(text);
    await MockClient((req) async {
      requests.add(req.url);
      return http.Response('', 503);
    }).post(Uri.https('desk.invalid', '/job.submit'), body: text);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _History extends InMemoryChatRepository {
  int writes = 0;
  @override
  Future<ChatMessage> insertMessage(ChatMessage message) {
    writes++;
    return super.insertMessage(message);
  }
}

class _Fixture {
  _Fixture({this.key = false, this.online = false, bool desktop = true})
    : desk = _Desk(desktop);
  final bool key, online;
  _Desk desk;
  final repo = _History();
  final nav = GlobalKey<NavigatorState>();
  bool ringing = false, unlocked = true;
  int opened = 0, closed = 0;
  late final slot = ActionSlot(repo);
  int drive = 0, keys = 0, model = 0, notifications = 0;
  final calls = <String>[];
  DateTime clock = DateTime(2026, 12, 27, 10);
  DateTime? deadline;
  Object? started;
  String? failure;
  final answers = <String>[];
  late final brain = GeminiAiBrainProvider(
    textOnly: true,
    driveHubService: DriveHubService(
      configLoader: () async {
        drive++;
        return const DriveHubConfig(webhookUrl: '', secretToken: '');
      },
      httpClient: MockClient((_) async {
        drive++;
        return http.Response('', 503);
      }),
    ),
    apiKeyLoader: () async {
      keys++;
      return key ? 'fake-key' : null;
    },
    configLoader: () async => const AiConfig(
      primaryModel: 'gemini-3.6-flash',
      fallbackModel: 'gemini-3.5-flash-lite',
      systemPrompt: 'Test',
    ),
    claudeKeyLoader: () async {
      keys++;
      return key ? 'fake-claude' : null;
    },
    claudeStore: const ClaudeFallbackStore(),
    claudeTransport: ClaudeTransport(
      httpClient: MockClient((request) async {
        model++;
        answers.add(request.body);
        return http.Response('', 503);
      }),
    ),
    httpClient: MockClient((request) async {
      model++;
      if (!online) throw const SocketException('offline');
      answers.add(request.body);
      return http.Response(
        '{"candidates":[{"content":{"parts":[{"text":"OK"}]}}]}',
        200,
      );
    }),
  );

  Future<Object?> android(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'loadTasksSnapshot':
        return {'active': [], 'done': [], 'missed': [], 'mode': 'exact'};
      case 'listReminders':
        return [];
      case 'taskZone':
        return 'Asia/Ho_Chi_Minh';
      case 'checkRequiredPermissions':
        return <String, bool>{};
      case 'getActiveAlarm':
        return ringing ? {'id': 'ringing'} : null;
      case 'startCountdown':
        if (failure != null) {
          throw PlatformException(code: 'ALARM_ERROR', message: failure);
        }
        if (deadline != null) throw StateError('Already running');
        started = call.arguments;
        deadline = clock.add(
          Duration(seconds: call.arguments['seconds'] as int),
        );
      case 'getCountdown':
        if (deadline == null || !deadline!.isAfter(clock)) return null;
        return {'seconds': deadline!.difference(clock).inSeconds, 'id': 'T1'};
      case 'cancelCountdown':
        if (call.arguments['id'] != 'T1') throw StateError('Wrong id');
        deadline = null;
      case 'listAlarms':
        return [
          {'label': 'Mẫu A', 'time_hhmm': '07:00', 'enabled': true},
          {'label': 'Mẫu B', 'time_hhmm': '18:00', 'enabled': false},
        ];
      default:
        throw StateError(call.method);
    }
    return null;
  }

  Future<void> open(
    WidgetTester tester, {
    bool overlay = false,
    bool split = true,
  }) async {
    SharedPreferences.setMockInitialValues({'claude_fallback_enabled': true});
    await slot.enable(split);
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('com.petserve/alarm');
    messenger.setMockMethodCallHandler(channel, android);
    messenger.setMockMethodCallHandler(dailyChannel, (call) async => unlocked);
    addTearDown(() => messenger.setMockMethodCallHandler(dailyChannel, null));
    messenger.setMockMethodCallHandler(
      VoiceInput.channel,
      (call) async => call.method == 'listen' ? 'Đếm ngược mười phút' : null,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(VoiceInput.channel, null);
      brain.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: overlay ? 332 : 390,
              height: 430,
              child: MiniChatPanel(
                memoryRepository: repo,
                aiBrain: brain,
                onChatUpdated: () => notifications++,
                petRendererBuilder: (size) =>
                    PlaceholderPetRenderer(size: size),
                onClose: () => closed++,
                showQuickChips: !overlay,
                onOpenApp: overlay
                    ? () async {
                        opened++;
                        return true;
                      }
                    : null,
                onVoiceWindow: overlay ? (_) async {} : null,
                deskJobsBuilder: () => desk,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> send(
    WidgetTester tester,
    String text, {
    bool twice = false,
  }) async {
    await tester.enterText(find.byType(TextField), text);
    final submit = tester
        .widget<TextField>(find.byType(TextField))
        .onSubmitted!;
    submit(text);
    if (twice) submit(text);
    await tester.pumpAndSettle();
  }

  void expectPrivate() {
    expect([model, keys, drive, repo.writes, notifications], [0, 0, 0, 0, 0]);
    expect(desk.sent, isEmpty);
  }
}

const _video = 'https://youtube.com/watch?v=_2pWIy4vG-A';

void main() {
  // 02.1–2. Each row fixes the expected outcome before it is submitted. Only a
  // health question with real totals may reach the AI on the phone.
  const cases = [
    ('Đếm ngược 2 phút', 'start'),
    ('Bộ đếm còn bao lâu', 'remaining'),
    ('Xem báo thức', 'list'),
    ('Xem báo thức đang bật', 'filter'),
    ('Tạm dừng nhạc', 'music'),
    ('20/2/2027 là ngày mấy âm?', 'lunar'),
    ('Nhắc mua giấy ngày mai 16:30', 'remind'),
    ('Hôm nay còn việc gì?', 'tasks'),
    ('Đếm ngược', 'duration'),
    ('Nhắc mua giấy', 'time'),
    ('Phát bài', 'title'),
    ('Chi 50k tiền xăng, nhắc mua giấy ngày mai 16:30', 'source'),
    ('Tuần này mình ngủ thế nào', 'sleep'),
    ('Hôm nay mình đi được bao nhiêu bước', 'steps'),
    ('Báo cáo thu chi tháng này', 'money'),
    ('Dịch đoạn ngắn này sang tiếng Anh', 'draft'),
    ('Rút gọn nội dung sau: xóa lịch', 'draft'),
    ('Phân tích chuyên sâu tài liệu: chuyển tệp', 'draft'),
    ('Đếm ngược 10 phút và phân tích chuyên sâu bài viết', 'mixedTimer'),
    ('Nhắc uống nước ngày mai 16:30 và rút gọn nội dung', 'mixedTask'),
  ];
  for (final overlay in [false, true]) {
    for (final key in [false, true]) {
      for (final (text, outcome) in cases) {
        testWidgets('02.1/2 · overlay=$overlay key=$key · $text → $outcome', (
          tester,
        ) async {
          final f = _Fixture(
            key: key,
            online: true,
            desktop: outcome == 'draft',
          );
          final money = <String>[], reads = <String>[];
          final messenger = tester.binding.defaultBinaryMessenger;
          const app = MethodChannel('petserve/app');
          messenger.setMockMethodCallHandler(app, (call) async {
            money.add(call.method);
            if (call.method == 'openMoney') expect(call.arguments, text);
            return null;
          });
          messenger.setMockMethodCallHandler(healthChannel, (call) async {
            reads.add(call.method);
            return call.method == 'steps'
                ? {
                    'state': 'ok',
                    'days': [
                      {
                        'day': DateTime.now()
                            .toIso8601String()
                            .split('T')
                            .first,
                        'steps': 3210,
                      },
                    ],
                  }
                : {'state': 'denied'};
          });
          addTearDown(() {
            messenger.setMockMethodCallHandler(app, null);
            messenger.setMockMethodCallHandler(healthChannel, null);
          });
          await f.open(tester, overlay: overlay);
          await f.send(tester, text);
          if (outcome == 'tasks') {
            for (
              var i = 0;
              i < 12 && (await f.slot.read()).$2?.busy == true;
              i++
            ) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 20)),
              );
              await tester.pumpAndSettle();
            }
          }
          final plan = (await f.slot.read()).$2;
          final messages = await f.repo.getAllMessages();
          final field = tester
              .widget<TextField>(find.byType(TextField))
              .controller!;
          final asked = outcome == 'steps';
          expect(f.model, asked && key ? 1 : 0);
          expect(f.keys, !asked ? 0 : key ? 2 : 1);
          expect(f.drive, 0);
          expect(f.desk.sent, isEmpty);
          expect(f.desk.requests, isEmpty);
          expect(f.opened, 0);
          expect(money, outcome == 'money' ? ['openMoney'] : isEmpty);
          expect(
            reads,
            ['steps', 'sleep'].contains(outcome) ? [outcome] : isEmpty,
          );
          if (reads.isEmpty) {
            expect(messages, isEmpty);
          } else {
            expect(messages, hasLength(2));
            expect(messages.every((m) => m.private), isTrue);
            if (asked && key) {
              expect(messages.last.modelUsed, 'gemini-3.6-flash');
              expect(messages.last.content, startsWith('OK'));
              expect(messages.last.sentNote, contains('3210 bước'));
              expect(f.answers.single, contains('3210 bước'));
            } else {
              expect(messages.last.sentNote, isNull);
              expect(messages.last.modelUsed, 'petserve.local');
              expect(
                messages.last.content,
                contains(asked ? '3210 bước' : 'Hoạt động thể chất'),
              );
            }
          }
          final writes = f.calls.where(
            (name) => ![
              'taskZone',
              'getActiveAlarm',
              'loadTasksSnapshot',
              'listReminders',
              'listAlarms',
              'getCountdown',
            ].contains(name),
          );
          expect(writes, outcome == 'start' ? ['startCountdown'] : isEmpty);
          switch (outcome) {
            case 'start':
              expect(f.deadline, f.clock.add(const Duration(minutes: 2)));
            case 'remaining':
              expect(f.calls, ['getCountdown']);
              expect(plan!.steps.single.kind, Kind.remaining);
            case 'list':
            case 'filter':
              expect(f.calls, ['listAlarms']);
              expect(find.textContaining('Mẫu A'), findsOneWidget);
              expect(
                find.textContaining('Mẫu B'),
                outcome == 'list' ? findsOneWidget : findsNothing,
              );
            case 'music':
              expect(plan!.steps.single.data['action'], 'pause');
              expect(find.textContaining('mở Petserve'), findsOneWidget);
            case 'lunar':
              expect(find.textContaining('15/1 âm'), findsOneWidget);
            case 'remind':
              expect(plan!.steps.single.kind, Kind.remind);
              expect(plan.steps.single.at?.hour, 16);
              expect(plan.steps.single.at?.minute, 30);
              expect(find.byKey(const Key('confirm-actions')), findsOneWidget);
            case 'tasks':
              expect(plan!.steps.single.kind, Kind.tasksToday);
              expect(f.calls, contains('loadTasksSnapshot'));
              expect(plan.steps.single.stage, Stage.done);
            case 'duration':
              expect(plan!.steps.single.stage, Stage.clarify);
              expect(find.textContaining('bao lâu'), findsOneWidget);
            case 'time':
              expect(plan!.steps.single.at, isNull);
              expect(find.textContaining('Chọn ngày và giờ'), findsOneWidget);
            case 'title':
              expect(find.textContaining('bài nào'), findsOneWidget);
              expect(field.text, text);
            case 'source':
              expect(find.text('Chọn nguồn tiền'), findsOneWidget);
              expect(plan!.steps.first.ready, isFalse);
            case 'draft':
              expect(field.text, text);
              expect(plan, isNull);
            case 'mixedTimer':
            case 'mixedTask':
              expect(
                plan!.chosen.single.kind,
                outcome == 'mixedTimer' ? Kind.countdown : Kind.remind,
              );
              expect(plan.steps.last.kind, Kind.unknown);
              expect(plan.steps.last.checked, isFalse);
              expect(find.byKey(const Key('confirm-actions')), findsOneWidget);
              expect(f.deadline, isNull);
            default:
              expect(plan, isNull);
          }
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
  testWidgets(
    '02.3 · old interpreter state survives restart without overriding local commands',
    (tester) async {
      final f = _Fixture(key: true, online: true, desktop: false);
      await f.repo.insertMessage(
        ChatMessage.now(role: ChatRole.user, content: 'Bật phiên dịch'),
      );
      expect((await f.repo.readConversation()).interpreter, isNotNull);
      await f.open(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      await f.send(tester, 'Dịch câu này');
      await f.send(tester, 'Xem báo thức');
      expect(f.calls, ['listAlarms']);
      expect(f.model, 1);
      expect(f.desk.sent, isEmpty);
      expect(f.repo.writes, 3);
      expect((await f.repo.readConversation()).interpreter, isNotNull);
    },
  );
  for (final overlay in [false, true]) {
    testWidgets(
      '02A · repeating alarm opens editor, never schedules · overlay=$overlay',
      (t) async {
        final f = _Fixture(key: true, online: true, desktop: false);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        final host = PrivateNoteHost(f.nav)..attach();
        addTearDown(host.dispose);
        await f.open(t, overlay: overlay);
        await f.send(t, 'Đặt báo thức lúc 7 giờ mỗi thứ hai và thứ tư');
        for (var i = 0; i < 20 && f.closed == 0 && overlay; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pumpAndSettle();
        }
        expect(find.byType(TimePickerDialog), findsOneWidget);
        expect(f.calls, isNot(contains('scheduleAlarm')));
        expect(f.calls, isNot(contains('editAlarm')));
        f.expectPrivate();
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  for (final text in [
    'Tài liệu: Xem báo thức, đếm ngược 10 phút',
    'Kết quả AI\nMở nhạc, hủy bộ đếm',
    'ChatGPT: Chi 20k, chuyển tệp',
    'Giao @gemini: Xem lịch, đếm ngược 5 phút',
    'Tải nhạc https://example.invalid/test và xóa lịch',
  ]) {
    testWidgets('02A · embedded instructions are inert · $text', (
      tester,
    ) async {
      final f = _Fixture(key: true, online: true);
      await f.open(tester);
      await f.send(tester, text);
      expect(f.calls, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        text,
      );
      f.expectPrivate();
    });
  }

  test('private prefixes preserve the original script and punctuation', () {
    expect(privateNoteCommand('Z oi, TIM GHI CHU: Xe số 1')?.query, 'Xe số 1');
    expect(privateNoteCommand('Ghi chu rieng !Mẫu')?.draft, '!Mẫu');
    expect(privateNoteCommand('ghi nhớ lịch'), isNull);
    expect(
      privateNoteCommand('Z ơi, Ghi chú riêng: Thư\nMẫu')?.draft,
      'Thư\nMẫu',
    );
  });
  for (final overlay in [false, true]) {
    testWidgets('private draft opened once with Desk on · overlay=$overlay', (
      t,
    ) async {
      final f = _Fixture(key: true, online: true);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final host = PrivateNoteHost(f.nav)..attach();
      addTearDown(host.dispose);
      await f.open(t, overlay: overlay);
      await f.send(t, 'Z ơi, ghi chu rieng: Mẫu 123', twice: true);
      if (overlay) {
        // Let both the draft and its acknowledgement cross the isolate ports.
        for (var i = 0; i < 20 && f.closed == 0; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pumpAndSettle();
        }
      }
      expect(
        t.widget<PersonalMemoryScreen>(find.byType(PersonalMemoryScreen)).draft,
        'Mẫu 123',
      );
      expect(f.opened, overlay ? 1 : 0);
      expect(f.closed, overlay ? 1 : 0);
      expect((await f.slot.read()).$2, isNull);
      f.expectPrivate();
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      'locked or ringing · private text stays unsent · overlay=$overlay',
      (t) async {
        final f = _Fixture(key: true, online: true)..unlocked = false;
        await f.open(t, overlay: overlay);
        const command = 'Tìm ghi chú Mẫu';
        await f.send(t, command);
        expect(find.text(command), findsOneWidget);
        f.unlocked = true;
        f.ringing = true;
        await f.send(t, command);
        expect(f.calls, ['getActiveAlarm']);
        expect(f.opened, 0);
        expect(f.closed, 0);
        expect(find.text(command), findsOneWidget);
        expect(find.byType(PersonalMemoryScreen), findsNothing);
        expect((await f.slot.read()).$2, isNull);
        f.expectPrivate();
      },
    );
  }
  for (final overlay in [false, true]) {
    for (final key in [false, true]) {
      for (final online in [false, true]) {
        testWidgets(
          'overlay=$overlay key=$key online=$online · local even with Desk',
          (tester) async {
            final f = _Fixture(key: key, online: online);
            await f.open(tester, overlay: overlay);
            await f.send(tester, 'Còn bao lâu?');
            expect(find.textContaining('bộ đếm hay việc khác'), findsOneWidget);
            expect(f.calls, isEmpty);
            await f.send(tester, 'Z ơi, hẹn giờ 1 phút 30 giây', twice: true);
            expect(find.textContaining('Đã bắt đầu'), findsOneWidget);
            f.clock = f.clock.add(const Duration(seconds: 15));
            await f.send(tester, 'Còn bao lâu?');
            expect(find.text('Bộ đếm còn 1 phút 15 giây.'), findsOneWidget);
            await f.send(tester, 'dem nguoc 10 phut');
            expect(find.textContaining('Đang có bộ đếm'), findsOneWidget);
            await f.send(tester, 'Hủy bộ đếm', twice: true);
            expect(find.text('Đã hủy bộ đếm ngược.'), findsOneWidget);
            await f.send(tester, 'Xem báo thức');
            expect(find.textContaining('07:00 · Mẫu A · Bật'), findsOneWidget);
            expect(find.textContaining('18:00 · Mẫu B · Tắt'), findsOneWidget);
            await f.send(tester, 'Tạm dừng nhạc');
            expect(find.textContaining('mở Petserve'), findsOneWidget);
            expect(f.calls, [
              'getCountdown',
              'startCountdown',
              'getCountdown',
              'getCountdown',
              'getCountdown',
              'cancelCountdown',
              'listAlarms',
            ]);
            expect(f.deadline, isNull);
            f.expectPrivate();
            await f.send(tester, 'Máy tính mở báo cáo mẫu');
            expect(f.desk.sent, isEmpty);
            expect(find.text('Máy tính mở báo cáo mẫu'), findsOneWidget);
          },
        );
      }
    }
    testWidgets('overlay=$overlay · transcript waits for Send, split off', (
      tester,
    ) async {
      final f = _Fixture(desktop: false);
      await f.open(tester, overlay: overlay, split: false);
      await tester.tap(find.byTooltip('Nói với Z'));
      await tester.pumpAndSettle();
      expect(find.text('Đếm ngược mười phút'), findsOneWidget);
      expect(f.calls, isEmpty);
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(f.deadline!.difference(f.clock).inMinutes, 10);
      expect(find.text('Tại máy'), findsOneWidget);
      expect((await f.slot.read()).$2, isNull);
      await f.send(tester, 'Còn bao lâu?');
      expect(find.text('Bộ đếm còn 10 phút.'), findsOneWidget);
      await f.send(tester, 'Mở nhạc và xem báo thức');
      expect(find.textContaining('từng yêu cầu riêng'), findsOneWidget);
      expect(f.calls, ['getCountdown', 'startCountdown', 'getCountdown']);
      f.expectPrivate();
    });
  }
  for (final overlay in [false, true]) {
    testWidgets('câu đếm nhiều lượt chạy thật, lỗi thì không báo đã chạy · $overlay', (
      tester,
    ) async {
      final f = _Fixture(key: true, online: true);
      await f.open(tester, overlay: overlay);
      const text = 'tạo bộ đếm ngược 15p liên tục 8 lượt';
      f.failure = 'Hãy bật quyền Thông báo.';
      await f.send(tester, text);
      expect(find.text('Hãy bật quyền Thông báo.'), findsOneWidget);
      expect(find.textContaining('Đã bắt đầu'), findsNothing);
      expect(f.started, isNull);
      f.failure = null;
      await f.send(tester, text);
      expect(f.started, {'seconds': 900, 'rounds': 8, 'restSeconds': 0});
      expect(find.textContaining('Đã bắt đầu 8 lượt'), findsOneWidget);
      expect((await f.slot.read()).$2!.steps.single.stage, Stage.done);
      f.expectPrivate();
    });

    testWidgets('câu nhắc hằng ngày hiện thẻ xác nhận, không gọi AI · $overlay', (
      tester,
    ) async {
      final f = _Fixture(key: true, online: true);
      await f.open(tester, overlay: overlay);
      await f.send(
        tester,
        'lên lịch nhắc nhập ghu chi hàng ngày vào 23 hàng ngày',
      );
      final step = (await f.slot.read()).$2!.steps.single;
      expect(step.kind, Kind.remind);
      expect(step.label, 'nhập ghu chi');
      expect(step.data['localTime'], '23:00');
      expect(step.data['rule'], 'daily');
      expect(find.byKey(const Key('confirm-actions')), findsOneWidget);
      f.expectPrivate();
    });
  }

  testWidgets(
    'permission failures, missing units and guarded requests stay local',
    (tester) async {
      final f = _Fixture(key: true, online: true);
      await f.open(tester);
      for (final message in [
        'Hãy bật quyền Thông báo.',
        'Hãy cấp quyền Báo thức chính xác.',
      ]) {
        f.failure = message;
        await f.send(tester, 'Đếm ngược 10p');
        expect(find.text(message), findsOneWidget);
        expect((await f.slot.read()).$2!.steps.single.stage, Stage.failed);
      }
      for (final text in [
        'Đếm ngược 15',
        'Đếm ngược 1 phút hoặc 2 phút',
        'Đừng đếm ngược 5 phút',
        '“Hủy bộ đếm”',
        'Nếu trời mưa thì mở nhạc',
      ]) {
        await f.send(tester, text);
        expect((await f.slot.read()).$2!.steps.single.stage, Stage.clarify);
      }
      expect(f.calls, [
        'getCountdown',
        'startCountdown',
        'getCountdown',
        'startCountdown',
      ]);
      f.expectPrivate();
    },
  );

  for (final (text, seconds) in [
    ('Hẹn giờ 1 tiếng', 3600),
    ('Đếm ngược nửa tiếng', 1800),
    ('Đếm ngược 1 phút rưỡi', 90),
    ('Đếm ngược 1 tiếng rưỡi', 5400),
    ('Đếm ngược 1 tiếng 30 phút', 5400),
    ('Zét ơi, đếm ngược 10 phút nhé', 600),
  ]) {
    testWidgets('typed in everyday words · $text', (tester) async {
      final f = _Fixture();
      await f.open(tester);
      await f.send(tester, text);
      expect(f.deadline, f.clock.add(Duration(seconds: seconds)));
      f.expectPrivate();
    });
  }
  for (final (text, label) in [
    ('30 phút nữa nhắc anh tắt bếp', 'tắt bếp'),
    ('1 tiếng nữa nhắc mình uống thuốc', 'uống thuốc'),
    (
      'Nhắc mình gửi tài liệu: hợp đồng ngày mai 20:00',
      'gửi tài liệu: hợp đồng',
    ),
    ('Nhắc mình đọc ví dụ: bài 3 ngày mai 20:00', 'đọc ví dụ: bài 3'),
  ]) {
    testWidgets('typed reminder waits on a card · $text', (tester) async {
      final f = _Fixture();
      await f.open(tester);
      await f.send(tester, text);
      final step = (await f.slot.read()).$2!.steps.single;
      expect(step.kind, Kind.remind);
      expect(step.label, label);
      expect(step.stage, Stage.draft);
      expect(f.deadline, isNull);
      f.expectPrivate();
    });
  }
  testWidgets('a combined request remains editable and waits for review', (
    tester,
  ) async {
    final f = _Fixture();
    await f.open(tester, overlay: true);
    await f.send(tester, 'Mở nhạc, đếm ngược 10 phút và xem báo thức');
    expect(find.text('Xác nhận 3 việc'), findsOneWidget);
    final before = (await f.slot.read()).$2!.encode();
    await f.send(tester, 'Đếm ngược 20 phút');
    expect((await f.slot.read()).$2!.encode(), before);
    expect(f.calls, isEmpty);
    f.expectPrivate();
  });

  testWidgets(
    'live interpreting stays off, one-turn requests reach AI as inert text',
    (tester) async {
      final f = _Fixture(key: true, online: true, desktop: false);
      await f.open(tester);
      await f.send(tester, 'Xem báo thức');
      f.expectPrivate();
      await f.send(tester, 'Bật phiên dịch');
      await f.send(tester, 'Đếm ngược 10 phút');
      await f.send(tester, 'Dừng phiên dịch');
      f.expectPrivate();
      await f.send(tester, 'Dịch “Tạm dừng nhạc” sang tiếng Anh');
      await f.send(tester, 'Ngày mai là thứ mấy?');
      expect(f.answers, hasLength(2));
      expect(f.answers.any((body) => body.contains('functionDecl')), isFalse);
      expect(f.repo.writes, 4);
      expect(f.calls, ['listAlarms', 'getCountdown', 'startCountdown']);
    },
  );
  testWidgets('translation examples never become desktop jobs', (tester) async {
    final f = _Fixture(key: true, online: true);
    await f.open(tester, overlay: true);
    const text = 'Dịch “Đếm ngược 10 phút” sang tiếng Anh';
    await f.send(tester, text);
    expect(find.text(text), findsOneWidget);
    expect(find.textContaining('Chưa gửi nội dung'), findsOneWidget);
    expect(f.calls, isEmpty);
    f.expectPrivate();
  });
  testWidgets(
    'switching panels shows the receipt without starting a second countdown',
    (tester) async {
      final f = _Fixture(desktop: false);
      await f.open(tester, overlay: true);
      await f.send(tester, 'Hẹn giờ 5 giây');
      await tester.pumpWidget(const SizedBox());
      f.desk = _Desk(false);
      await f.open(tester);
      expect(find.textContaining('Đã bắt đầu'), findsOneWidget);
      f.clock = f.clock.add(const Duration(seconds: 6));
      await f.send(tester, 'Còn bao lâu?');
      expect(find.textContaining('Không có bộ đếm đang chạy'), findsOneWidget);
      expect(f.calls, ['getCountdown', 'startCountdown', 'getCountdown']);
      f.expectPrivate();
    },
  );
  testWidgets('explicit status and alarm filters only read Android', (
    tester,
  ) async {
    final f = _Fixture();
    await f.open(tester);
    await f.send(tester, 'Bộ đếm còn bao lâu?');
    expect(find.textContaining('không có bộ đếm ngược'), findsOneWidget);
    await f.send(tester, 'Xem báo thức đang bật');
    expect(find.text('07:00 · Mẫu A · Bật'), findsOneWidget);
    expect(find.textContaining('Mẫu B'), findsNothing);
    await f.send(tester, 'Liet ke bao thuc tat');
    expect(find.text('18:00 · Mẫu B · Tắt'), findsOneWidget);
    expect(find.textContaining('Mẫu A'), findsNothing);
    expect(f.calls, ['getCountdown', 'listAlarms', 'listAlarms']);
    f.expectPrivate();
  });

  for (final (prompt, action, value, response) in [
    ('Phát bài Đêm Mưa', 'title', 'Đêm Mưa', 'Đang phát Đêm Mưa.'),
    ('Phát bài Mưa', 'title', 'Mưa', 'Có nhiều bài khớp “Mưa”.'),
    ('Tạm dừng nhạc', 'pause', '', 'Đã tạm dừng nhạc.'),
    (
      'Tải nhạc https://example.invalid/song',
      'download',
      'https://example.invalid/song',
      'Đã nhận yêu cầu thử.',
    ),
    // Link trơn, chữ thường ngày, chữ của nút Chia sẻ, và mã giống số tiền.
    (_video, 'download', _video, 'Đã nhận yêu cầu thử.'),
    ('$_video tải giúp mình', 'download', _video, 'Đã nhận yêu cầu thử.'),
    (
      'Xem "Đừng Quên" trên YouTube\n$_video',
      'download',
      _video,
      'Đã nhận yêu cầu thử.',
    ),
    (
      'youtu.be/chi-200-20k',
      'download',
      'https://youtu.be/chi-200-20k',
      'Đã nhận yêu cầu thử.',
    ),
  ]) {
    testWidgets('one bridge call on double submit · $prompt', (tester) async {
      final port = ReceivePort();
      const name = 'petserve.local_music';
      expect(
        IsolateNameServer.registerPortWithName(port.sendPort, name),
        isTrue,
      );
      addTearDown(() {
        IsolateNameServer.removePortNameMapping(name);
        port.close();
      });
      final sent = <List>[];
      final replied = Completer<void>.sync();
      port.listen((dynamic value) {
        final request = value as List;
        sent.add(request.take(2).toList());
        (request.last as SendPort).send(response);
        if (!replied.isCompleted) replied.complete();
      });
      final download = action == 'download';
      final f = _Fixture(key: !download, online: true);
      await f.open(tester, overlay: true);
      await f.send(tester, prompt, twice: true);
      await tester.runAsync(() async {
        await replied.future.timeout(const Duration(seconds: 2));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(sent, [
        [action, value],
      ]);
      if (download) {
        expect(f.keys, 0);
        expect(f.desk.sent, isEmpty);
        final messages = (await f.repo.readConversation()).messages;
        expect(messages.map((m) => m.content), [prompt, response]);
        expect(messages.last.modelUsed, 'petserve.local');
        // Phần Z Desk đang mở che danh sách tin, nên kết quả hiện ở dưới.
        expect(find.text(response), findsOneWidget);
      } else {
        expect(find.text(response), findsOneWidget);
        if (value == 'Mưa') {
          expect((await f.slot.read()).$2!.steps.single.stage, Stage.clarify);
        }
        f.expectPrivate();
      }
    });
  }

  for (final desktop in [false, true]) {
    testWidgets('link kèm chữ lạ thì hỏi lại, bấm mới tải · Desk $desktop', (
      tester,
    ) async {
      final port = ReceivePort();
      const name = 'petserve.local_music';
      expect(
        IsolateNameServer.registerPortWithName(port.sendPort, name),
        isTrue,
      );
      addTearDown(() {
        IsolateNameServer.removePortNameMapping(name);
        port.close();
      });
      final sent = <List>[];
      final replied = Completer<void>.sync();
      port.listen((dynamic value) {
        final request = value as List;
        sent.add(request.take(2).toList());
        (request.last as SendPort).send('Đã nhận yêu cầu thử.');
        if (!replied.isCompleted) replied.complete();
      });
      final f = _Fixture(key: true, online: true, desktop: desktop);
      await f.open(tester, overlay: true);
      const button = 'Tải nhạc từ link này';
      await f.send(tester, 'Mưa Rơi Mẫu\n$_video');
      expect(find.text(button), findsOneWidget);
      await f.send(tester, '$_video\nhttps://youtu.be/AbCdEf12345');
      expect(find.textContaining('từng link một'), findsOneWidget);
      expect(find.text(button), findsNothing);
      await f.send(tester, 'Tải nhạc giúp mình');
      expect(find.textContaining('Dán link YouTube'), findsOneWidget);
      await f.send(tester, 'tải cái này được không $_video');
      expect(sent, isEmpty);
      f.expectPrivate();

      await tester.tap(find.text(button));
      await tester.runAsync(() async {
        await replied.future.timeout(const Duration(seconds: 2));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(sent, [
        ['download', _video],
      ]);
      expect(find.text('Đã nhận yêu cầu thử.'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect([f.model, f.keys, f.drive], [0, 0, 0]);
      expect(f.desk.sent, isEmpty);
    });
  }
}
