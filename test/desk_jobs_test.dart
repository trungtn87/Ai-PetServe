import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:petserve/features/health/health_chat.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:petserve/features/remote_desktop/desk_jobs.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';
import 'package:shared_preferences/shared_preferences.dart';

DeviceKeys _keys(int start) => DeviceKeys(
      signSeed: List<int>.generate(32, (i) => (start + i) & 0xff),
      agreeSeed: List<int>.generate(32, (i) => (start + 70 + i) & 0xff),
    );

const PairedPeer _deskPeer = PairedPeer(name: 'May-thu', host: '127.0.0.1', port: 47231, peerKey: 'chua-co');

/// Z Desk giả: kiểm tra chữ ký của điện thoại, giữ việc trong bộ nhớ, ký câu trả lời.
class _FakeDesk {
  _FakeDesk(this.phoneSignKey);

  final String phoneSignKey;
  final DeviceKeys deskKeys = _keys(200);
  final List<Map<String, Object?>> commands = <Map<String, Object?>>[];
  final Map<String, Map<String, Object?>> jobs = <String, Map<String, Object?>>{};
  final Map<String, String> byRequest = <String, String>{};
  bool dropNextReply = false;
  bool oldDesk = false;
  int _n = 0;

  Future<PairedPeer> peer() async => PairedPeer(
        name: 'May-thu',
        host: '100.64.0.1',
        port: 47231,
        peerKey: await deskKeys.signPublicKey(),
      );

  MockClient get client => MockClient((request) async {
        final envelope = Envelope.tryParse(jsonDecode(request.body))!;
        final data = await openEnvelope(envelope, phoneSignKey);
        if (data == null) return _reply('unknown', error: <String, String>{'code': 'BAD_SIGNATURE', 'message': 'sai'});
        commands.add(data);
        final id = data['id']! as String;
        final params = (data['params'] as Map?)?.cast<String, Object?>() ?? <String, Object?>{};
        if (oldDesk) return _reply(id, error: <String, String>{'code': 'UNKNOWN_ACTION', 'message': 'lạ'});
        Map<String, Object?>? job;
        switch (data['action']) {
          case 'job.submit':
            final req = params['requestId']! as String;
            final existing = byRequest[req];
            if (existing != null) {
              job = jobs[existing];
            } else {
              final jobId = 'job_${++_n}';
              byRequest[req] = jobId;
              job = jobs[jobId] = <String, Object?>{
                'id': jobId,
                'state': 'running',
                'text': params['text'],
                'updatedAt': 1,
                'steps': <Object?>[],
                'approval': null,
                'result': null,
                'error': null,
                'ownerNotes': <Object?>[],
                'model': 'gemini-3.6-flash',
                'private': false,
              };
            }
            if (dropNextReply) {
              dropNextReply = false;
              throw http.ClientException('mất mạng');
            }
          case 'job.status':
            final jobId = params['jobId'] as String?;
            job = jobId == null ? (jobs.isEmpty ? null : jobs.values.last) : jobs[jobId];
            if (jobId != null && job == null) {
              return _reply(id, error: <String, String>{'code': 'JOB_NOT_FOUND', 'message': 'Không tìm thấy việc.'});
            }
          case 'job.decide':
            job = jobs[params['jobId']]!;
            final approve = params['approve'] == true;
            job['approval'] = null;
            job['state'] = approve ? 'done' : 'failed';
            if (approve) job['result'] = 'Đã hẹn tắt máy sau 60 giây.';
          case 'job.cancel':
            job = jobs[params['jobId']]!;
            job['approval'] = null;
            job['state'] = 'cancelled';
        }
        return _reply(id, result: <String, Object?>{'job': job});
      });

  void waitFor(String jobId, String title) {
    jobs[jobId]!
      ..['state'] = 'waiting'
      ..['approval'] = <String, Object?>{'id': 'ap_1', 'title': title, 'detail': 'Máy sẽ chờ một phút', 'kind': 'power', 'expiresAt': 9};
  }

  Future<http.Response> _reply(String re, {Object? result, Map<String, String>? error}) async {
    final envelope = await signEnvelope(deskKeys, <String, Object?>{
      'v': 1,
      'kind': 'result',
      're': re,
      'ok': error == null,
      'at': 1,
      if (error == null) 'result': result else 'error': error,
    });
    return http.Response(jsonEncode(envelope.toJson()), 200, headers: <String, String>{'content-type': 'application/json'});
  }
}

Future<(DeskJobController, _FakeDesk)> _rig({Duration poll = const Duration(milliseconds: 20)}) async {
  final keys = _keys(1);
  final fake = _FakeDesk(await keys.signPublicKey());
  final store = InMemoryRemoteDesktopStore(RemoteDesktopState(deviceId: 'phone-1', keys: keys, desk: await fake.peer()));
  var n = 0;
  final controller = DeskJobController(
    store: store,
    api: DeskJobsApi(ZDeskClient(store: store, httpClient: fake.client)),
    pollInterval: poll,
    newRequest: () => 'req-test-${++n}',
  );
  return (controller, fake);
}

/// Lệnh giả để thử giao diện mà không cần mạng hay mã hóa.
class _ScriptedApi extends DeskJobsApi {
  _ScriptedApi() : super(ZDeskClient(store: InMemoryRemoteDesktopStore()));

  final List<String> calls = <String>[];
  DeskJob? current;

  DeskJob _job(String state, {DeskJobApproval? approval, String? result}) => DeskJob(
        id: 'job_1',
        state: state,
        text: 'Tắt máy giúp mình',
        updatedAt: 1,
        approval: approval,
        result: result,
        model: 'gemini-3.6-flash',
        steps: const <DeskJobStep>[DeskJobStep(at: 1, kind: 'model', text: 'gemini-3.6-flash trả lời')],
      );

  @override
  Future<DeskJobReply> submit(PairedPeer desk, String text, String requestId) async {
    calls.add('submit:$text');
    current = _job(
      'waiting',
      approval: const DeskJobApproval(id: 'ap_1', title: 'Tắt máy', detail: 'Máy sẽ chờ một phút', kind: 'power', expiresAt: 9),
    );
    return DeskJobReply(job: current);
  }

  @override
  Future<DeskJobReply> status(PairedPeer desk, {String? jobId}) async {
    calls.add('status:${jobId ?? '-'}');
    return DeskJobReply(job: current);
  }

  @override
  Future<DeskJobReply> decide(PairedPeer desk, String jobId, String approvalId, {required bool approve}) async {
    calls.add('decide:$approve');
    current = approve ? _job('done', result: 'Đã hẹn tắt máy sau 60 giây.') : _job('failed');
    return DeskJobReply(job: current);
  }

  @override
  Future<DeskJobReply> cancel(PairedPeer desk, String jobId) async {
    calls.add('cancel');
    current = _job('cancelled');
    return DeskJobReply(job: current);
  }
}

class _Brain implements AiBrainProvider {
  final List<String> prompts = <String>[];

  @override
  Future<AiResponse> generateReply({required String prompt, ChatActionContext? actions, List<String> contextMemories = const []}) async {
    prompts.add(prompt);
    return const AiResponse(text: 'Z trả lời');
  }
}

void main() {
  group('Lệnh việc có chữ ký', () {
    test('giao việc, xem việc mới nhất khi mở lại, duyệt bước tắt máy', () async {
      final (controller, fake) = await _rig();
      await controller.attach();
      expect(controller.available, isTrue);
      expect(fake.commands, isEmpty, reason: 'chưa bật nút Máy tính thì không hỏi máy');

      await controller.setEnabled(true);
      expect(fake.commands.single['action'], 'job.status');
      expect(controller.job, isNull);

      expect(await controller.submit('  Tắt máy giúp mình  '), isTrue);
      final submit = fake.commands.last;
      expect(submit['action'], 'job.submit');
      expect(submit['params'], <String, Object?>{'text': 'Tắt máy giúp mình', 'requestId': 'req-test-1'});
      expect(controller.job!.state, 'running');

      fake.waitFor('job_1', 'Tắt máy');
      await controller.refresh();
      expect(controller.job!.isWaiting, isTrue);
      expect(controller.job!.approval!.title, 'Tắt máy');

      await controller.decide(approve: true);
      final decide = fake.commands.last;
      expect(decide['action'], 'job.decide');
      expect(decide['params'], <String, Object?>{'jobId': 'job_1', 'approvalId': 'ap_1', 'approve': true});
      expect(controller.job!.state, 'done');
      expect(controller.job!.result, 'Đã hẹn tắt máy sau 60 giây.');
      controller.dispose();

      // Mở lại khung chat: hỏi việc mới nhất, không cần nhớ mã việc.
      final (again, _) = await _rig();
      final store = again.store;
      final reopened = DeskJobController(store: store, api: DeskJobsApi(ZDeskClient(store: store, httpClient: fake.client)));
      await reopened.attach();
      await reopened.setEnabled(true);
      expect(fake.commands.last['params'], <String, Object?>{});
      expect(reopened.job!.id, 'job_1');
      reopened.dispose();
      again.dispose();
    });

    test('mất mạng khi giao việc thì gửi lại cùng mã yêu cầu, máy không tạo việc thứ hai', () async {
      final (controller, fake) = await _rig();
      await controller.attach();
      await controller.setEnabled(true);
      fake.dropNextReply = true;
      expect(await controller.submit('Xem ghi chú'), isTrue);
      final submits = fake.commands.where((c) => c['action'] == 'job.submit').toList();
      expect(submits, hasLength(2));
      expect(submits.map((c) => (c['params']! as Map)['requestId']).toSet(), <Object?>{'req-test-1'});
      expect(submits[0]['id'], isNot(submits[1]['id']), reason: 'mỗi lần gửi là một lệnh mới, chống gửi lại vẫn đúng');
      expect(fake.jobs, hasLength(1));
      controller.dispose();
    });

    test('dừng việc, và hỏi máy 2 giây một lần chỉ khi khung chat mở', () async {
      final (controller, fake) = await _rig();
      await controller.attach();
      await controller.setEnabled(true);
      await controller.submit('Cho máy ngủ');
      await Future<void>.delayed(const Duration(milliseconds: 70));
      final polled = fake.commands.where((c) => c['action'] == 'job.status').length;
      expect(polled, greaterThan(1));

      controller.detach();
      final before = fake.commands.length;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(fake.commands.length, before, reason: 'đóng khung chat thì không hỏi nữa');

      await controller.cancel();
      expect(fake.commands.last['action'], 'job.cancel');
      expect(controller.job!.state, 'cancelled');
      controller.dispose();
    });

    test('Z Desk cũ chưa có phần giao việc thì báo rõ', () async {
      final (controller, fake) = await _rig();
      await controller.attach();
      fake.oldDesk = true;
      await controller.setEnabled(true);
      expect(controller.notice, contains('Cập nhật Z Desk'));
      expect(await controller.submit('x'), isFalse);
      controller.dispose();
    });

    test('không có máy tính ghép cặp thì không bật được', () async {
      final store = InMemoryRemoteDesktopStore(RemoteDesktopState(deviceId: 'p', keys: _keys(3)));
      final controller = DeskJobController(store: store);
      await controller.attach();
      expect(controller.available, isFalse);
      await controller.setEnabled(true);
      expect(controller.enabled, isFalse);
      expect(await controller.submit('x'), isFalse);
      controller.dispose();
    });

    test('đọc đủ các trạng thái việc', () {
      final job = DeskJob.fromJson(<String, Object?>{
        'id': 'job_9',
        'state': 'interrupted',
        'steps': <Object?>[
          <String, Object?>{'at': 1, 'kind': 'note', 'text': 'Bị dừng', 'tone': 'warn'},
          'lạ',
        ],
        'ownerNotes': <Object?>['ID UltraViewer: 123', 5],
        'private': true,
      })!;
      expect(job.isFinished, isTrue);
      expect(job.stateLabel, 'Bị dừng do máy khởi động lại');
      expect(job.steps.single.tone, 'warn');
      expect(job.ownerNotes, <String>['ID UltraViewer: 123']);
      expect(job.isPrivate, isTrue);
      expect(DeskJob.fromJson(<String, Object?>{'state': 'done'}), isNull);
    });
  });

  group('Mini Chat', () {
    Future<(ChatMemoryRepository, _Brain, _ScriptedApi)> pump(WidgetTester tester, {bool paired = true}) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final repo = InMemoryChatRepository();
      final brain = _Brain();
      final api = _ScriptedApi();
      final store = InMemoryRemoteDesktopStore(
        RemoteDesktopState(deviceId: 'p', keys: _keys(5), desk: paired ? _deskPeer : null),
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 560,
              child: MiniChatPanel(
                memoryRepository: repo,
                aiBrain: brain,
                onClose: () {},
                petRendererBuilder: (size) => PlaceholderPetRenderer(size: size),
                deskJobsBuilder: () => DeskJobController(store: store, api: api, pollInterval: const Duration(hours: 1)),
              ),
            ),
          ),
        ),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      return (repo, brain, api);
    }

    testWidgets('Máy tính đang bật thì không kèm số sức khỏe', (tester) async {
      final (repo, brain, api) = await pump(tester);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(healthChatKey, true);
      final reads = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(healthChannel, (call) async {
        reads.add(call);
        return {'state': 'off'};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(healthChannel, null));
      await tester.tap(find.byKey(const Key('mini_chat_desk_toggle')));
      await tester.pump();
      const text = 'tuần này mình ngủ thế nào';
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(api.calls.last, 'submit:$text');
      expect(reads, isEmpty);
      expect(brain.prompts, isEmpty);
      expect(await repo.countMessages(), 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('bật Máy tính, giao việc, bấm Cho chạy; tin nhắn không sang AI điện thoại', (tester) async {
      final (repo, brain, api) = await pump(tester);
      expect(find.byKey(const Key('mini_chat_desk_toggle')), findsOneWidget);

      await tester.tap(find.byKey(const Key('mini_chat_desk_toggle')));
      await tester.pump();
      expect(find.text('Giao việc cho May-thu'), findsOneWidget);
      expect(api.calls, <String>['status:-']);

      await tester.enterText(find.byType(TextField), 'Tắt máy giúp mình');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(api.calls.last, 'submit:Tắt máy giúp mình');
      expect(brain.prompts, isEmpty);
      expect(find.text('Máy muốn: Tắt máy'), findsOneWidget);
      expect(find.text('Chờ bạn duyệt · gemini-3.6-flash'), findsOneWidget);

      await tester.tap(find.byKey(const Key('desk_job_approve')));
      await tester.pump();
      expect(api.calls.last, 'decide:true');
      expect(find.text('Đã hẹn tắt máy sau 60 giây.'), findsOneWidget);
      expect(find.byKey(const Key('desk_job_approval')), findsNothing);
      expect(find.byKey(const Key('desk_job_cancel')), findsNothing);

      final history = await tester.runAsync(() => repo.readConversation());
      expect(history!.messages, isEmpty, reason: 'việc cho máy tính không vào bộ nhớ chat');

      await tester.tap(find.byKey(const Key('mini_chat_desk_toggle')));
      await tester.pump();
      expect(find.byKey(const Key('desk_job_pane')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Từ chối và Dừng việc', (tester) async {
      final (_, _, api) = await pump(tester);
      await tester.tap(find.byKey(const Key('mini_chat_desk_toggle')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Khởi động lại máy');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.tap(find.byKey(const Key('desk_job_deny')));
      await tester.pump();
      expect(api.calls.last, 'decide:false');
      expect(find.text('Không làm được · gemini-3.6-flash'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Cho máy ngủ');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.tap(find.byKey(const Key('desk_job_cancel')));
      await tester.pump();
      expect(api.calls.last, 'cancel');
      expect(find.text('Đã dừng · gemini-3.6-flash'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('chưa ghép cặp máy tính thì không có nút Máy tính', (tester) async {
      await pump(tester, paired: false);
      expect(find.byKey(const Key('mini_chat_desk_toggle')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
