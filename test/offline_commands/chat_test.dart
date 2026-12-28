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
  String? failure;
  final answers = <String>[];
  late final brain = GeminiAiBrainProvider(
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
      case 'getActiveAlarm':
        return ringing ? {'id': 'ringing'} : null;
      case 'startCountdown':
        if (failure != null) {
          throw PlatformException(code: 'ALARM_ERROR', message: failure);
        }
        if (deadline != null) throw StateError('Already running');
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
    SharedPreferences.setMockInitialValues({});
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

void main() {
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
            expect(f.desk.sent, ['Máy tính mở báo cáo mẫu']);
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
      expect(find.text('Xử lý trên máy'), findsOneWidget);
      expect((await f.slot.read()).$2, isNull);
      await f.send(tester, 'Còn bao lâu?');
      expect(find.text('Bộ đếm còn 10 phút.'), findsOneWidget);
      await f.send(tester, 'Mở nhạc và xem báo thức');
      expect(find.textContaining('từng yêu cầu riêng'), findsOneWidget);
      expect(f.calls, ['getCountdown', 'startCountdown', 'getCountdown']);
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
    'translation and normal questions still use AI without replaying a local command',
    (tester) async {
      final f = _Fixture(key: true, online: true, desktop: false);
      await f.open(tester);
      await f.send(tester, 'Xem báo thức');
      f.expectPrivate();
      await f.send(tester, 'Bật phiên dịch');
      await f.send(tester, 'Đếm ngược 10 phút');
      await f.send(tester, 'Dừng phiên dịch');
      await f.send(tester, 'Dịch “Tạm dừng nhạc” sang tiếng Anh');
      await f.send(tester, 'Ngày mai là thứ mấy?');
      expect(f.model, 4);
      expect(
        f.answers
            .take(3)
            .every(
              (body) =>
                  !body.contains('manage_countdown') &&
                  !body.contains('control_music'),
            ),
        isTrue,
      );
      expect(f.answers.last, contains('control_music'));
      expect(f.answers.join(), isNot(contains('Mẫu A')));
      expect(f.calls, ['listAlarms']);
    },
  );
  testWidgets('translation examples never become desktop jobs', (tester) async {
    final f = _Fixture(key: true, online: true);
    await f.open(tester, overlay: true);
    const text = 'Dịch “Đếm ngược 10 phút” sang tiếng Anh';
    await f.send(tester, text);
    expect(find.text(text), findsOneWidget);
    expect(find.textContaining('Tắt Máy tính'), findsOneWidget);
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
        // Only downloads keep the legacy fallback after MISSING_API_KEY.
        expect(f.keys, 1);
        expect(f.desk.sent, isEmpty);
        final messages = (await f.repo.readConversation()).messages;
        expect(messages.map((m) => m.content), [prompt, response]);
        expect(messages.last.modelUsed, 'petserve.local');
      } else {
        expect(find.text(response), findsOneWidget);
        if (value == 'Mưa') {
          expect((await f.slot.read()).$2!.steps.single.stage, Stage.clarify);
        }
        f.expectPrivate();
      }
    });
  }
}
