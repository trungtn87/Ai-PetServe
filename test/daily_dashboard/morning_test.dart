import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/alarm/data/alarm_storage.dart';
import 'package:petserve/features/alarm/data/briefing_repository.dart';
import 'package:petserve/features/alarm/data/vocab_repository.dart';
import 'package:petserve/features/alarm/domain/alarm_state.dart';
import 'package:petserve/features/alarm/domain/z_vocab_grader.dart';
import 'package:petserve/features/alarm/presentation/alarm_host.dart';
import 'package:petserve/features/alarm/presentation/alarm_ringing_screen.dart';
import 'package:petserve/features/alarm/presentation/alarm_theme.dart';
import 'package:petserve/features/alarm/presentation/morning_briefing_screen.dart';
import 'package:petserve/features/daily_dashboard/daily_gate.dart';
import 'package:petserve/features/daily_dashboard/drive_section.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'capture.dart';
import 'fixtures.dart';

class _Drive extends DriveHubService {
  _Drive({required super.configLoader});
  late final result = Completer<List<Map<String, dynamic>>>();
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchPriorityTasks() {
    calls++;
    return result.future;
  }
}

class _NoKeys implements SecureKeyStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => fail('Unexpected key access');
}

const _word = Vocab(
  id: 'demo',
  word: 'plan',
  pos: 'verb',
  ipa: '',
  meaningVi: 'lên kế hoạch',
  example: 'I plan my day.',
  category: 'life',
);

class _Vocabulary extends VocabRepository {
  _Vocabulary(super.storage);
  @override
  Future<Vocab> pickDailyVocab(String sessionId, {DateTime? now}) async =>
      _word;
}

class _TwoAlarms extends AlarmPlatform {
  _TwoAlarms(this.phone)
    : super(channel: const MethodChannel('test/daily_alarms'));
  final FakePhone phone;
  int dismissed = 0;
  @override
  bool get supported => true;
  @override
  Future<Map<String, dynamic>?> active() async => dismissed >= 2
      ? null
      : {
          'sessionId': 'alarm-$dismissed',
          'alarmId': 'id-$dismissed',
          'stage': 'RINGING',
          'label': 'Chuông ${dismissed + 1}',
          'remainingMillis': 60000,
        };
  @override
  Future<T?> invoke<T>(String method, [Map<String, dynamic>? args]) async {
    if (method == 'dismissAlarmPermanently') {
      expect(args!['sessionId'], 'alarm-$dismissed');
      dismissed++;
      return null;
    }
    return await phone.native(MethodCall(method, args)) as T?;
  }
}

Future<void> waitFor(WidgetTester t, Finder finder) async {
  for (int i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 16));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await t.pumpAndSettle();
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadFonts();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  late FakePhone phone;
  late DriveHubConfig config;
  late _Drive hub;
  late AlarmStorage db;
  late BriefingRepository repo;
  setUp(() async {
    phone = FakePhone()..install();
    config = const DriveHubConfig.google('test-a');
    db = AlarmStorage(path: inMemoryDatabasePath);
    hub = _Drive(configLoader: () async => config);
    repo = BriefingRepository(db, hub);
    await (await db.database).insert('hub_briefing', {
      'scope': config.cacheScope,
      'payload': jsonEncode([
        {'date': '2026-12-27', 'title': 'Chuẩn bị tài liệu', 'ai': 'Nhóm thử'},
      ]),
      'updated_at': time(-5, 35),
    });
  });
  tearDown(() async {
    hub.dispose();
    await db.close();
  });
  AlarmSessionController controller(AlarmPlatform platform) =>
      AlarmSessionController(
        platform: platform,
        vocabulary: _Vocabulary(db),
        grader: ZVocabGrader(keyStorage: _NoKeys()),
      );

  testWidgets(
    'learning and local three before Drive, offline stale cache with time',
    (t) async {
      final c = controller(AlarmPlatform.instance)
        ..stage = AlarmStage.dismissedBriefing
        ..word = _word
        ..sentence = 'She plan her day.'
        ..corrected = 'She plans her day.';
      addTearDown(c.dispose);
      final source = SampleSource();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(412, 1110);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        RepaintBoundary(
          key: const Key('capture'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: alarmTheme(),
            home: DailyGate(
              source: source,
              child: MorningBriefingScreen(
                controller: c,
                repository: repo,
                daily: source,
                onDone: () {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('She plans her day.'), findsOneWidget);
      expect(find.text('Trên máy · Còn 4'), findsOneWidget);
      expect(find.text('Họp dự án'), findsOneWidget);
      expect(find.text('Ghé thư viện'), findsNothing);
      await waitFor(t, find.text('Chuẩn bị tài liệu'));
      expect(hub.calls, 1);
      hub.result.completeError(StateError('offline'));
      await waitFor(t, find.textContaining('Không kết nối được'));
      expect(
        find.textContaining('Bản lưu đã cũ · 26/12 · 19:35'),
        findsOneWidget,
      );
      expect(phone.changes, 0);
      await capture(t, '02-Ban-tin-sang');
    },
  );

  testWidgets(
    'change of account while refreshing removes cache and discards response',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DriveSection(morning: repo, clock: () => noon),
          ),
        ),
      );
      await waitFor(t, find.text('Chuẩn bị tài liệu'));
      config = const DriveHubConfig.google('test-b');
      hub.result.complete([
        {'date': '2026-12-27', 'title': 'Sai tài khoản'},
      ]);
      await waitFor(t, find.textContaining('Đã đổi tài khoản'));
      expect(find.text('Chuẩn bị tài liệu'), findsNothing);
      expect(find.text('Sai tài khoản'), findsNothing);
      final tasks = await t.runAsync(repo.cached);
      expect(tasks, isEmpty);
    },
  );

  testWidgets('empty fresh Drive is distinct from failure', (t) async {
    hub.result.complete([]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriveSection(morning: repo, clock: DateTime.now),
        ),
      ),
    );
    await waitFor(t, find.text('Không có việc Drive hôm nay.'));
    expect(find.textContaining('Đã đồng bộ'), findsOneWidget);
    expect(find.textContaining('Chưa đọc được'), findsNothing);
  });

  testWidgets(
    'next alarm owns the same route, only final dismissal reads tasks',
    (t) async {
      final platform = _TwoAlarms(phone);
      final c = controller(platform);
      addTearDown(c.dispose);
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        AlarmHost(
          navigatorKey: key,
          controller: c,
          briefing: repo,
          child: MaterialApp(
            navigatorKey: key,
            home: const Scaffold(body: Text('Trang thử')),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(c.sessionId, 'alarm-0');
      await c.submitEmergency(AlarmSessionController.emergencyPhrase);
      await t.pump();
      await t.pump(const Duration(milliseconds: 550));
      await t.pumpAndSettle();
      expect(c.sessionId, 'alarm-1');
      expect(find.byType(AlarmRingingScreen), findsOneWidget);
      expect(find.byType(MorningBriefingScreen), findsNothing);
      expect(phone.reads, 0);
      await c.submitEmergency(AlarmSessionController.emergencyPhrase);
      await t.pumpAndSettle();
      expect(find.byType(MorningBriefingScreen), findsOneWidget);
      expect(phone.reads, 1);
      expect(platform.dismissed, 2);
      await t.pump(const Duration(seconds: 2));
      expect(phone.reads, 1);
      await t.scrollUntilVisible(find.text('Xong, bắt đầu ngày mới'), 230);
      await waitFor(t, find.textContaining('Bản lưu'));
      await t.tap(find.text('Xong, bắt đầu ngày mới'));
      await t.pumpAndSettle();
      expect(find.text('Trang thử'), findsOneWidget);
      expect(key.currentState!.canPop(), isFalse);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
