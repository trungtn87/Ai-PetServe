import 'package:petserve/features/ai_brain/ai_brain_provider.dart';

import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/alarm/data/alarm_storage.dart';
import 'package:petserve/features/alarm/data/briefing_repository.dart';
import 'package:petserve/features/alarm/data/vocab_repository.dart';
import 'package:petserve/features/alarm/domain/alarm_state.dart';
import 'package:petserve/features/alarm/domain/manage_alarm_tool.dart';
import 'package:petserve/features/alarm/domain/countdown_tool.dart';
import 'package:petserve/features/alarm/domain/z_vocab_grader.dart';
import 'package:petserve/features/alarm/presentation/alarm_mission_screen.dart';
import 'package:petserve/features/alarm/presentation/alarm_ringing_screen.dart';
import 'package:petserve/features/alarm/presentation/alarm_theme.dart';
import 'package:petserve/features/alarm/presentation/alarm_list_screen.dart';
import 'package:petserve/features/alarm/presentation/morning_briefing_screen.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const sample = Vocab(
  id: 'v1',
  word: 'prepare',
  pos: 'verb',
  ipa: '/prɪˈper/',
  meaningVi: 'chuẩn bị',
  example: 'I prepare my lunch before leaving for work.',
  category: 'life',
);

class Keys implements SecureKeyStorage {
  @override
  Future<String?> readApiKey() async => 'test-key';
  @override
  Future<bool> hasApiKey() async => true;
  @override
  Future<void> saveApiKey(String key) async {}
  @override
  Future<void> deleteApiKey() async {}
}

class FixedRandom implements Random {
  FixedRandom(this.value);
  final double value;
  @override
  double nextDouble() => value;
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
}

class FakeNative extends AlarmPlatform {
  FakeNative() : super(channel: const MethodChannel('test/alarm'));
  Map<String, dynamic> snapshot = {
    'alarmId': 'test',
    'sessionId': 's1',
    'label': 'Chào ngày mới',
    'stage': 'RINGING',
    'remainingMillis': 60000,
  };
  Map<String, dynamic>? queued;
  final calls = <String>[];
  final arguments = <String, Map<String, dynamic>?>{};
  Duration evaluationStartDelay = Duration.zero;
  final alarms = <Map<String, dynamic>>[];
  bool acceptGrade = true;
  bool dndPriority = false;
  bool dndAlarmAllowed = true;
  @override
  bool get supported => true;
  @override
  Future<Map<String, dynamic>?> active() async => snapshot;
  @override
  Future<List<Map<String, dynamic>>> list() async => [...alarms];
  @override
  Future<Map<String, bool>> permissions() async => {
    'exactAlarm': true,
    'notification': true,
    'batteryOptimization': true,
    'fullScreenIntent': true,
    'dndAlarmAllowed': dndAlarmAllowed,
    'dndPriority': dndPriority,
  };
  @override
  Future<T?> invoke<T>(String method, [Map<String, dynamic>? args]) async {
    calls.add(method);
    arguments[method] = args;
    Object? result;
    switch (method) {
      case 'dismissAlarmPermanently':
        result = queued;
      case 'pauseRingtoneForMission':
        snapshot['stage'] = 'GRACE_MUTE';
        result = snapshot;
      case 'setAnswerPaused':
        snapshot['answerPaused'] = args!['paused'];
      case 'beginEvaluation':
        snapshot['stage'] = 'EVALUATING';
        if (evaluationStartDelay != Duration.zero) {
          await Future<void>.delayed(evaluationStartDelay);
        }
        result = snapshot;
      case 'finishEvaluation':
        result = acceptGrade;
        if (args!['passed'] != true) {
          snapshot['stage'] = args['fallback'] == true
              ? 'OFFLINE_FALLBACK'
              : 'GRACE_MUTE';
        }
      case 'resumeRingtoneImmediately':
        snapshot['stage'] = 'RINGING';
      case 'acceptOfflineAnswer':
        result =
            snapshot['stage'] == 'OFFLINE_FALLBACK' &&
            (snapshot['remainingMillis'] as int) > 0;
      case 'beginEmergencyEscape':
        snapshot['stage'] = 'EMERGENCY_ESCAPE';
      case 'getCountdown':
        result = {'id': 'timer-1', 'seconds': 65};
      case 'startCountdown':
        result = null;
      case 'scheduleAlarm':
        alarms.removeWhere((alarm) => alarm['id'] == args!['id']);
        alarms.add(args!);
    }
    return result as T?;
  }
}

http.Response gradeResponse({bool passed = true, String reason = 'OK'}) =>
    http.Response(
      jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'passed': passed,
                    'reason_code': reason,
                    'corrected': 'We prepare fresh meals for our guests.',
                    'feedback_vi': 'Câu dùng đúng từ mục tiêu.',
                  }),
                },
              ],
            },
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

// Linux and Windows rasterize the bundled fonts and icons differently.
// Keep exact pixel comparisons against the host's reference images.
String _alarmGolden(String screen) {
  final directory = Platform.isLinux ? 'goldens/linux' : 'goldens';
  return '$directory/alarm_$screen.png';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final text = FontLoader('BeVietnamPro')
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Bold.ttf'));
    await text.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late AlarmStorage storage;
  setUp(() {
    storage = AlarmStorage(path: inMemoryDatabasePath);
  });
  tearDown(() async {
    await storage.close();
  });

  testWidgets('priority DND offers a check, total silence shows a warning', (
    tester,
  ) async {
    final native = FakeNative()..dndPriority = true;
    await tester.pumpWidget(
      MaterialApp(home: AlarmListScreen(platform: native)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Ưu tiên'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    await tester.ensureVisible(find.text('Kiểm tra'));
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();
    expect(native.calls, contains('requestPermission'));

    native
      ..dndPriority = false
      ..dndAlarmAllowed = false;
    await tester.tap(find.byTooltip('Tải lại'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ưu tiên'), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Cài đặt'), findsOneWidget);
  });

  testWidgets(
    'saving a disabled schedule uses the edit command and retains its switch',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final native = FakeNative();
      native.alarms.add({
        'id': 'old',
        'time_hhmm': '07:00',
        'label': 'Before',
        'enabled': false,
        'repeat_days': <int>[],
      });
      await tester.pumpWidget(
        MaterialApp(home: AlarmListScreen(platform: native)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Before'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'After');
      await tester.tap(find.text('Lưu báo thức'));
      await tester.pumpAndSettle();
      expect(native.calls, contains('editAlarm'));
      expect(native.calls, isNot(contains('scheduleAlarm')));
      expect(tester.widget<Switch>(find.byType(Switch)).value, false);
    },
  );

  testWidgets('toggle and delete use the revision visible on screen', (
    tester,
  ) async {
    final native = FakeNative();
    final alarm = <String, dynamic>{
      'id': 'sample',
      'time_hhmm': '07:00',
      'enabled': true,
      'revision': 7,
    };
    native.alarms.add(alarm);
    await tester.pumpWidget(
      MaterialApp(home: AlarmListScreen(platform: native)),
    );
    await tester.pumpAndSettle();
    // The countdown entry puts the first schedule below the fold on short screens.
    await tester.scrollUntilVisible(find.byType(Switch), 120);
    await tester.pumpAndSettle();
    // Another editor updates the schedule after the list has been drawn.
    native.alarms[0] = {...alarm, 'revision': 8, 'enabled': false};
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(native.arguments['cancelAlarm']?['expectedRevision'], 7);
    await tester.scrollUntilVisible(find.byType(Switch), 120);
    await tester.pumpAndSettle();
    native.alarms[0] = {...alarm, 'revision': 9};
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(native.arguments['scheduleAlarm']?['expectedRevision'], 8);
    await tester.ensureVisible(find.byTooltip('Xóa báo thức'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa báo thức'));
    await tester.pumpAndSettle();
    expect(native.arguments['cancelAlarm']?['delete'], true);
    expect(native.arguments['cancelAlarm']?['expectedRevision'], 9);
  });

  testWidgets('mission switch saves per schedule and can be turned back on', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final native = FakeNative();
    await tester.pumpWidget(
      MaterialApp(home: AlarmListScreen(platform: native)),
    );
    await tester.pumpAndSettle();
    for (final creating in [true, false]) {
      await tester.tap(find.text(creating ? 'Thêm báo thức' : 'Chỉ đổ chuông'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final tile = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(tile).value, creating);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu báo thức'));
      await tester.pumpAndSettle();
      expect(
        native.arguments[creating
            ? 'scheduleAlarm'
            : 'editAlarm']?['englishMission'],
        !creating,
      );
    }
  });

  testWidgets('plain alarm dismisses in one tap with no word or grading', (
    tester,
  ) async {
    final native = FakeNative();
    var reads = 0;
    final c = AlarmSessionController(
      platform: native,
      vocabulary: VocabRepository(
        storage,
        loader: () async {
          reads++;
          return [sample];
        },
      ),
      grader: ZVocabGrader(keyStorage: Keys()),
    );
    addTearDown(c.dispose);
    await c.sync({...native.snapshot, 'englishMission': false});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => AlarmRingingScreen(controller: c),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('LÀM NHIỆM VỤ VỚI Z'), findsNothing);
    await tester.tap(find.text('TẮT BÁO THỨC'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(reads, 0);
    expect(c.math, isEmpty);
    expect(native.calls, ['dismissAlarmPermanently']);
    expect(native.arguments['dismissAlarmPermanently'], {
      'id': 'test',
      'sessionId': 's1',
      'direct': true,
    });
  });

  test('queued legacy alarm requires a mission after a plain alarm', () async {
    final native = FakeNative()
      ..queued = {'alarmId': 'second', 'sessionId': 's2', 'stage': 'RINGING'};
    final c = AlarmSessionController(
      platform: native,
      vocabulary: VocabRepository(storage, loader: () async => [sample]),
      grader: ZVocabGrader(keyStorage: Keys()),
    );
    addTearDown(c.dispose);
    await c.sync({...native.snapshot, 'englishMission': false});
    expect(await c.dismissDirectly(), isFalse);
    expect(c.sessionId, 's2');
    expect(c.englishMission, isTrue);
    expect(await c.dismissDirectly(), isFalse);
    expect(native.calls, ['dismissAlarmPermanently']);
    native.snapshot = native.queued!;
    await c.mission();
    final db = await storage.database;
    expect((await db.query('alarm_sessions')).single['session_id'], 's2');
    expect(await db.query('vocab_progress'), isEmpty);
  });

  test('chat preserves a plain alarm when reenabled', () async {
    final native = FakeNative();
    final tool = ManageAlarmTool(native);
    await tool.execute({
      'action': 'create',
      'time_hhmm': '14:00',
      'englishMission': false,
    });
    final id = native.alarms.single['id'];
    await tool.execute({'action': 'toggle', 'alarm_id': id, 'enabled': true});
    expect(native.alarms.single['englishMission'], false);
    expect(await tool.execute({'action': 'list'}), contains('chỉ đổ chuông'));
  });

  test('bank has 1060 unique complete offline entries', () async {
    final bank = await VocabRepository(storage).bank;
    expect(bank.length, 1060);
    expect(
      bank.map((w) => w.word.trim().toLowerCase()).toSet().length,
      bank.length,
    );
    expect(bank.first.word, 'prioritize');
    expect(bank[59].id, 'v_0060');
    expect(bank.last.id, 'v_1060');
    expect(bank.map((w) => w.id).toSet().length, bank.length);
    expect(
      bank.every(
        (w) =>
            w.pos.isNotEmpty &&
            w.category.isNotEmpty &&
            w.ipa.isNotEmpty &&
            w.meaningVi.isNotEmpty &&
            w.example.toLowerCase().contains(w.word),
      ),
      true,
    );
  });
  test(
    'word locks persist in SQLite and completion is counted only once',
    () async {
      final repo = VocabRepository(storage);
      final first = await repo.pickDailyVocab('locked');
      expect(
        (await VocabRepository(storage).pickDailyVocab('locked')).id,
        first.id,
      );
      await repo.complete('locked', first, sentence: 'first');
      await repo.complete('locked', first, sentence: 'duplicate');
      final progress = (await (await storage.database).query('vocab_progress'))
          .single;
      expect(progress['used_count'], 1);
      expect(progress['last_sentence'], 'first');
    },
  );
  for (final probability in [.1, .9]) {
    test('review selection uses 30 percent branch ($probability)', () async {
      final repo = VocabRepository(storage, random: FixedRandom(probability));
      final words = await repo.bank;
      await (await storage.database).insert('vocab_progress', {
        'vocab_id': words.first.id,
        'used_count': 2,
        'last_seen_at': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      });
      final picked = await repo.pickDailyVocab(
        'review',
        now: DateTime(2026, 12, 11),
      );
      expect(picked.id, probability < .3 ? words.first.id : words[1].id);
    });
  }
  test(
    'exhausted bank picks oldest last seen regardless of review branch',
    () async {
      final repo = VocabRepository(
        storage,
        loader: () async => [
          sample,
          const Vocab(
            id: 'v2',
            word: 'focus',
            pos: 'verb',
            ipa: '/x/',
            meaningVi: 'tập trung',
            example: 'We focus on our work each day.',
            category: 'work',
          ),
        ],
      );
      final db = await storage.database;
      await db.insert('vocab_progress', {
        'vocab_id': 'v1',
        'used_count': 9,
        'last_seen_at': 20,
      });
      await db.insert('vocab_progress', {
        'vocab_id': 'v2',
        'used_count': 8,
        'last_seen_at': 10,
      });
      expect((await repo.pickDailyVocab('exhausted')).id, 'v2');
    },
  );
  test('next trigger handles same minute, weekends and invalid time', () {
    final friday = DateTime(2026, 12, 11, 7);
    expect(
      ManageAlarmTool.nextTrigger('07:00', [], friday),
      DateTime(2026, 12, 12, 7),
    );
    expect(
      ManageAlarmTool.nextTrigger('07:00', [1], friday),
      DateTime(2026, 12, 14, 7),
    );
    expect(
      () => ManageAlarmTool.nextTrigger('25:10', [], friday),
      throwsFormatException,
    );
    expect(
      () => ManageAlarmTool.nextTrigger('07:00', [8], friday),
      throwsFormatException,
    );
  });
  test('grader sends structured schema and accepts minor grammar', () async {
    final client = MockClient((request) async {
      expect(request.headers['x-goog-api-key'], 'test-key');
      final body = jsonDecode(request.body);
      expect(body['generationConfig']['temperature'], .1);
      expect(body['generationConfig']['responseMimeType'], 'application/json');
      expect(body['generationConfig']['responseSchema']['required'].length, 4);
      return gradeResponse(reason: 'MINOR_GRAMMAR_OK');
    });
    final result = await ZVocabGrader(
      keyStorage: Keys(),
      client: client,
    ).grade(sample, 'We prepares fresh meals for our guests.');
    expect(result.passed, true);
    expect(result.reasonCode, 'MINOR_GRAMMAR_OK');
  });
  test(
    'begging, short sentences and copied examples are rejected locally',
    () async {
      final grader = ZVocabGrader(
        keyStorage: Keys(),
        client: MockClient((_) => throw StateError('must not call API')),
      );
      expect(
        (await grader.grade(sample, 'Z ơi tắt chuông giúp tôi')).reasonCode,
        'NOT_ENGLISH_OR_BEGGING',
      );
      expect(
        (await grader.grade(sample, 'I prepare lunch')).reasonCode,
        'TOO_SHORT',
      );
      expect(
        (await grader.grade(sample, '${sample.example} Please!')).reasonCode,
        'COPIED_EXAMPLE',
      );
    },
  );
  for (final response in [
    http.Response('bad', 200),
    http.Response('{}', 503),
    gradeResponse(passed: true, reason: 'WRONG_MEANING'),
  ]) {
    test('invalid grading response triggers offline mission', () async {
      final native = FakeNative();
      final controller = AlarmSessionController(
        platform: native,
        vocabulary: VocabRepository(storage, loader: () async => [sample]),
        grader: ZVocabGrader(
          keyStorage: Keys(),
          client: MockClient((_) async => response),
        ),
      );
      await controller.sync(native.snapshot);
      await Future<void>.delayed(Duration.zero);
      await controller.mission();
      await controller.submit('We prepare fresh meals for our guests.');
      expect(controller.stage, AlarmStage.offlineFallback);
      expect(native.calls, isNot(contains('dismissAlarmPermanently')));
      controller.dispose();
    });
  }
  testWidgets('AI success after the native five seconds shows no praise', (
    tester,
  ) async {
    // Android starts its deadline before Flutter receives beginEvaluation.
    final native = FakeNative()
      ..evaluationStartDelay = const Duration(milliseconds: 100);
    final controller =
        AlarmSessionController(
            platform: native,
            vocabulary: VocabRepository(storage),
            grader: ZVocabGrader(
              keyStorage: Keys(),
              client: MockClient((_) async {
                await Future<void>.delayed(const Duration(milliseconds: 4901));
                return gradeResponse();
              }),
            ),
          )
          ..sessionId = 's1'
          ..alarmId = 'test'
          ..word = sample
          ..stage = AlarmStage.graceMute;
    addTearDown(controller.dispose);
    final submission = controller.submit('We prepare fresh meals for guests.');
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.stage, AlarmStage.evaluating);
    await tester.pump(const Duration(milliseconds: 4900));
    expect(native.calls, isNot(contains('finishEvaluation')));
    native.acceptGrade = false;
    native.snapshot['stage'] = 'OFFLINE_FALLBACK';
    await tester.pump(const Duration(milliseconds: 1));
    await submission;
    expect(native.arguments['finishEvaluation']?['passed'], true);
    expect(controller.stage, AlarmStage.offlineFallback);
    expect(controller.feedback, isEmpty);
    expect(controller.corrected, isEmpty);
    expect(native.calls, isNot(contains('dismissAlarmPermanently')));
  });

  test('late AI success cannot dismiss and offline requires both arithmetic answers', () async {
    final native = FakeNative()..acceptGrade = false;
    final controller = AlarmSessionController(
      platform: native,
      vocabulary: VocabRepository(storage, loader: () async => [sample]),
      grader: ZVocabGrader(
        keyStorage: Keys(),
        client: MockClient((_) async => gradeResponse()),
      ),
    );
    await controller.sync(native.snapshot);
    await Future<void>.delayed(Duration.zero);
    await controller.mission();
    await controller.submit('We prepare fresh meals for our guests.');
    expect(native.calls, isNot(contains('dismissAlarmPermanently')));
    native.snapshot['stage'] = 'OFFLINE_FALLBACK';
    await controller.refresh();
    await controller.submitOffline('prepare', '0', '0');
    expect(native.calls, isNot(contains('dismissAlarmPermanently')));
    await controller.submitOffline(
      'PREPARE',
      '${controller.math[0].$2}',
      '${controller.math[1].$2}',
    );
    expect(controller.stage, AlarmStage.dismissedBriefing);
    expect(
      (await (await storage.database).query('vocab_progress'))
          .single['used_count'],
      1,
    );
    controller.dispose();
  });
  test('emergency phrase is 45–50 chars and skips learning progress', () async {
    expect(
      AlarmSessionController.emergencyPhrase.length,
      inInclusiveRange(45, 50),
    );
    final native = FakeNative();
    final c = AlarmSessionController(
      platform: native,
      vocabulary: VocabRepository(storage, loader: () async => [sample]),
      grader: ZVocabGrader(keyStorage: Keys()),
    );
    await c.sync(native.snapshot);
    await Future<void>.delayed(Duration.zero);
    await c.emergency();
    await c.submitEmergency('no');
    expect(native.calls, isNot(contains('dismissAlarmPermanently')));
    await c.submitEmergency(AlarmSessionController.emergencyPhrase);
    expect(c.stage, AlarmStage.dismissedBriefing);
    expect(await (await storage.database).query('vocab_progress'), isEmpty);
    c.dispose();
  });
  test('countdown checks duration and refuses stale cancellation', () async {
    final native = FakeNative();
    var current = true;
    Future<String?> run(Map<String, dynamic> args) => CountdownTool.execute(
      native,
      args,
      current: () async => current,
      confirm: (_) async {
        current = false;
        return true;
      },
      directStart: true,
    );
    for (final value in [null, 0, -4, 1.5, '60', 0x80000000]) {
      expect(
        await run({'action': 'start', 'seconds': value}),
        contains('bao lâu'),
      );
    }
    expect(native.calls, isEmpty);
    expect(await run({'action': 'status'}), contains('1 phút 5 giây'));
    expect(await run({'action': 'cancel'}), isNull);
    expect(native.calls, isNot(contains('cancelCountdown')));
  });

  test(
    'chat starts, checks and cancels a relative countdown without a Drive Hub',
    () async {
      var timerArgs = <String, dynamic>{'action': 'start', 'seconds': 900};
      final native = FakeNative();
      final provider = GeminiAiBrainProvider(
        apiKeyLoader: () async => 'test',
        configLoader: () async => const AiConfig(),
        alarmTool: ManageAlarmTool(native),
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'functionCall': {
                          'name': 'manage_countdown',
                          'args': timerArgs,
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      addTearDown(provider.dispose);
      final context = ChatActionContext(
        current: () async => true,
        confirm: (_) async => false,
      );
      final unattended = await provider.generateReply(
        prompt: 'Z, đếm ngược 15 phút',
      );
      expect(unattended.isError, true);
      expect(native.calls, isEmpty);
      final reply = await provider.generateReply(
        prompt: 'Z, đếm ngược 15 phút',
        actions: context,
      );
      expect(reply.isError, false);
      expect(reply.text, contains('15 phút'));
      expect(native.calls, ['startCountdown']);
      timerArgs = {'action': 'status'};
      final status = await provider.generateReply(
        prompt: 'Còn bao lâu?',
        actions: context,
      );
      expect(status.text, contains('1 phút 5 giây'));
      timerArgs = {'action': 'cancel'};
      final cancel = await provider.generateReply(
        prompt: 'Hủy bộ đếm',
        actions: context,
      );
      expect(cancel.text, contains('Đã hủy'));
      expect(native.calls, [
        'startCountdown',
        'getCountdown',
        'getCountdown',
        'cancelCountdown',
      ]);
    },
  );

  test('chat can schedule alarms without Drive Hub configured', () async {
    final native = FakeNative();
    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'test',
      configLoader: () async => const AiConfig(),
      alarmTool: ManageAlarmTool(native),
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body);
        expect(
          (body['tools'][0]['functionDeclarations'] as List).map(
            (tool) => tool['name'],
          ),
          containsAll(['manage_alarm', 'manage_countdown']),
        );
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'functionCall': {
                        'name': 'manage_alarm',
                        'args': {
                          'action': 'create',
                          'time_hhmm': '07:00',
                          'repeat_days': [1, 2, 3, 4, 5],
                        },
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final result = await provider.generateReply(
      actions: ChatActionContext(
        current: () async => true,
        confirm: (_) async => true,
      ),
      prompt: 'Đặt báo thức 7 giờ sáng ngày thường',
    );
    expect(result.isError, false);
    expect(native.alarms.single['time_hhmm'], '07:00');
    expect(native.alarms.single['englishMission'], true);
    provider.dispose();
  });

  test(
    'new tasks remain available locally if the Hub cannot be reached',
    () async {
      final hub = DriveHubService(
        configLoader: () async => const DriveHubConfig(),
      );
      final repo = BriefingRepository(storage, hub);
      await repo.rememberTask('Gửi bản báo cáo', '@gemini');
      await repo.rememberTask('Kiểm tra bản phát hành', '@claude');
      expect((await repo.cached()).map((t) => t['title']), [
        'Gửi bản báo cáo',
        'Kiểm tra bản phát hành',
      ]);
      await expectLater(repo.refresh(), throwsStateError);
      expect((await BriefingRepository(storage, hub).cached()).length, 2);
      hub.dispose();
    },
  );

  testWidgets('alarm list and cached briefing render with real task content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final native = FakeNative()
      ..alarms.add({
        'id': 'a1',
        'time_hhmm': '07:00',
        'label': 'Bắt đầu ngày mới',
        'enabled': true,
        'repeat_days': [1, 2, 3, 4, 5],
      });
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: AlarmListScreen(platform: native),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(_alarmGolden('list')),
    );
    // These are standalone screen fixtures. In the app the briefing inherits
    // the alarm route theme, never an animated swap of the root MaterialApp.
    await tester.pumpWidget(const SizedBox.shrink());
    final hub = DriveHubService(
      configLoader: () async => const DriveHubConfig(),
    );
    final repo = BriefingRepository(storage, hub);
    await tester.runAsync(
      () => repo.rememberTask('Gửi bản báo cáo cho nhóm', '@gemini'),
    );
    final c =
        AlarmSessionController(
            platform: native,
            vocabulary: VocabRepository(storage),
            grader: ZVocabGrader(keyStorage: Keys()),
          )
          ..stage = AlarmStage.dismissedBriefing
          ..word = sample
          ..sentence = 'We prepares fresh meals for our guests.'
          ..corrected = 'We prepare fresh meals for our guests.';
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: alarmTheme(),
        home: MorningBriefingScreen(
          controller: c,
          repository: repo,
          onDone: () {},
        ),
      ),
    );
    // SQLite FFI responds on the real event loop. Wait for the mounted
    // screen's query rather than issuing a second, unrelated query.
    for (
      var i = 0;
      i < 100 && find.text('Gửi bản báo cáo cho nhóm').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Gửi bản báo cáo cho nhóm'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(_alarmGolden('briefing')),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    hub.dispose();
  });

  testWidgets('mission keeps its example and draft while answering', (
    tester,
  ) async {
    final native = FakeNative();
    final c =
        AlarmSessionController(
            platform: native,
            vocabulary: VocabRepository(storage, loader: () async => [sample]),
            grader: ZVocabGrader(keyStorage: Keys()),
          )
          ..word = sample
          ..sessionId = 's1'
          ..stage = AlarmStage.graceMute;
    final screen = MaterialApp(home: AlarmMissionScreen(controller: c));
    await tester.pumpWidget(screen);
    expect(native.calls, isNot(contains('setAnswerPaused')));
    await tester.enterText(find.byType(TextField), 'I prepare my');
    await tester.pump();
    expect(find.text('Câu mẫu: ${sample.example}'), findsOneWidget);
    expect(native.snapshot['answerPaused'], true);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen);
    expect(find.text('I prepare my'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    expect(native.snapshot['answerPaused'], false);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets(
    'alarm screens render on small phones and large text without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final native = FakeNative();
      final c = AlarmSessionController(
        platform: native,
        vocabulary: VocabRepository(storage, loader: () async => [sample]),
        grader: ZVocabGrader(keyStorage: Keys()),
      );
      await tester.runAsync(() async {
        await c.vocabulary.pickDailyVocab('s1');
        await c.sync(native.snapshot);
        await c.vocabulary.pickDailyVocab('s1');
        c.word = sample;
      });
      for (final stage in [
        AlarmStage.ringing,
        AlarmStage.graceMute,
        AlarmStage.offlineFallback,
        AlarmStage.emergencyEscape,
      ]) {
        c.stage = stage;
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: alarmTheme(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 740),
                textScaler: TextScaler.linear(1.3),
              ),
              child: stage == AlarmStage.ringing
                  ? AlarmRingingScreen(
                      controller: c,
                      clock: () => DateTime(2026, 12, 11, 7),
                    )
                  : AlarmMissionScreen(key: ValueKey(stage), controller: c),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(_alarmGolden(stage.name)),
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
}
