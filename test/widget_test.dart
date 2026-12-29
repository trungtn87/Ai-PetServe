import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/permissions/overlay_permission_service.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/chat_log/app_secrets.dart';
import 'package:petserve/features/chat_log/chat_log_store.dart';
import 'package:petserve/features/chat_log/secret_redactor.dart';
import 'package:petserve/features/control_panel/app_log.dart';
import 'package:petserve/features/control_panel/widgets/feature_grid.dart';
import 'package:petserve/features/control_panel/widgets/log_section.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/conversation_events.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:petserve/features/health/health_screen.dart';
import 'package:petserve/features/alarm/presentation/countdown_screen.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart';
import 'package:petserve/features/daily_dashboard/daily_dashboard_screen.dart';
import 'package:petserve/features/personal_memory/personal_memory_screen.dart';
import 'package:petserve/features/personal_insights/personal_insights_screen.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/z_def.dart';
import 'package:petserve/features/z_def/prefs_storage.dart';
import 'package:petserve/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LongLog extends AppLog {
  @override
  Future<List<String>> lines() async =>
      List.generate(1000, (i) => '2026-12-17 dòng $i');
}

/// Bộ nhớ thử có nhật ký chat, như kho SQLite thật.
class _LogRepository extends InMemoryChatRepository implements ChatLogStore {
  @override
  Future<ChatLogLease?> tryAcquireSyncLease() async => null;

  @override
  Future<List<ChatLogEntry>> pendingEntries({int limit = 50, ChatLogEntry? after}) async => [];

  @override
  Future<List<ChatLogDelete>> pendingDeletes() async => [];

  @override
  Future<ChatLogCounts> counts() async =>
      const ChatLogCounts(pending: 0, deletes: 0);

  @override
  Future<List<ChatLogSession>> sessions({
    String query = '',
    int limit = 200,
  }) async => const [
    ChatLogSession(
      id: 'mau',
      startedAt: 0,
      endedAt: 0,
      count: 2,
      preview: 'Phiên mẫu',
      pending: 0,
    ),
  ];

  @override
  Future<List<ChatLogEntry>> entries(String session) async => [];

  @override
  Future<bool> deleteSession(String session) async => false;
}

class _FakeOverlayBridge implements OverlayBridge {
  final StreamController<OverlayMessage> _controller =
      StreamController<OverlayMessage>.broadcast();

  @override
  Stream<OverlayMessage> get messages => _controller.stream;

  @override
  Future<void> send(OverlayMessage message) async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _FakePermissionService implements OverlayPermissionService {
  @override
  Future<bool> isGranted() async => false;

  @override
  Future<bool> request() async => true;
}

class _ControlledPermission implements OverlayPermissionService {
  bool granted = false;
  int requests = 0;
  final result = Completer<bool>();
  @override
  Future<bool> isGranted() async => granted;
  @override
  Future<bool> request() {
    requests++;
    return result.future;
  }
}

class _InMemoryKeyStorage implements SecureKeyStorage {
  String? _key;

  @override
  Future<void> deleteApiKey() async => _key = null;

  @override
  Future<bool> hasApiKey() async => _key != null && _key!.isNotEmpty;

  @override
  Future<String?> readApiKey() async => _key;

  @override
  Future<void> saveApiKey(String apiKey) async => _key = apiKey.trim();
}

class _InMemoryDriveHubStorage implements DriveHubStorage {
  DriveHubConfig _config = const DriveHubConfig();

  @override
  Future<void> deleteConfig() async => _config = const DriveHubConfig();

  @override
  Future<bool> isConfigured() async => _config.isConfigured;

  @override
  Future<DriveHubConfig> readConfig() async => _config;

  @override
  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  }) async {
    _config = DriveHubConfig(
      webhookUrl: webhookUrl.trim(),
      secretToken: secretToken.trim(),
    );
  }
}

Future<void> _pumpApp(
  WidgetTester tester, {
  OverlayPermissionService? permission,
  ChatMemoryRepository? memory,
}) async {
  final bridge = _FakeOverlayBridge();
  addTearDown(bridge.dispose);

  final hubStorage = _InMemoryDriveHubStorage();
  final hubService = DriveHubService.withStorage(storage: hubStorage);
  addTearDown(hubService.dispose);

  await tester.pumpWidget(
    PetserveApp(
      bridge: bridge,
      permissionService: permission ?? _FakePermissionService(),
      keyStorage: _InMemoryKeyStorage(),
      driveHubStorage: hubStorage,
      driveHubService: hubService,
      memoryRepository: memory ?? InMemoryChatRepository(),
      aiBrain: const MockAiBrainProvider(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  FlutterSecureStorage.setMockInitialValues({});
  testWidgets('Trang chủ mở Hôm nay, Trí nhớ và Phân tích sau khi hết chuông', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const alarm = MethodChannel('com.petserve/alarm');
    final messenger = tester.binding.defaultBinaryMessenger;
    var ringing = true;
    messenger.setMockMethodCallHandler(dailyChannel, (call) async => true);
    messenger.setMockMethodCallHandler(alarm, (call) async {
      if (call.method == 'getActiveAlarm' && ringing) return {'id': 'sample'};
      if (call.method == 'loadTasksSnapshot') {
        return {'active': [], 'done': [], 'missed': [], 'mode': 'exact'};
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(alarm, null);
      messenger.setMockMethodCallHandler(dailyChannel, null);
    });
    await _pumpApp(tester);
    final today = find.text('Hôm nay');
    await tester.ensureVisible(today);
    await tester.pumpAndSettle();
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(find.byType(DailyDashboardScreen), findsNothing);
    ringing = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(find.byType(DailyDashboardScreen), findsOneWidget);
    for (final (label, screen) in [
      ('Trí nhớ', PersonalMemoryScreen),
      ('Phân tích', PersonalInsightsScreen),
    ]) {
      final entry = find.text(label);
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      if (screen == PersonalMemoryScreen) {
        // No SQLite plugin in this host. The route can still retry and exit.
        final retry = find.text('Chưa đọc được sổ. Thử lại');
        expect(retry, findsOneWidget);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(retry, findsOneWidget);
      }
      if (screen == PersonalInsightsScreen) {
        expect(find.text('Hiện số tiền'), findsOneWidget);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('measure overlay toggle latency across five confirmed shows', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final permission = _ControlledPermission()..granted = true;
    var active = false;
    const channel = MethodChannel('x-slayer/overlay_channel');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'isOverlayActive') return active;
      if (call.method == 'showOverlay') active = true;
      if (call.method == 'closeOverlay') active = false;
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await _pumpApp(tester, permission: permission);
    final toggle = find.byKey(const Key('toggle_pet'));
    final samples = <int>[];
    for (var i = 0; i < 5; i++) {
      await tester.tap(toggle);
      await tester.pump();
      var elapsed = 0;
      while (tester.widget<FilledButton>(toggle).onPressed == null &&
          elapsed < 6000) {
        await tester.pump(const Duration(milliseconds: 50));
        elapsed += 50;
      }
      expect(active, isTrue);
      expect(find.text('Ẩn Z'), findsOneWidget);
      samples.add(elapsed);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }
    debugPrint('toggle confirmation (widget clock, ms): $samples');
    expect(samples.every((ms) => ms <= 250), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'all saved-message labels show total 51 and refresh to zero after clear',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = InMemoryChatRepository();
      for (var i = 0; i < 51; i++) {
        await repo.insertMessage(
          ChatMessage.now(role: ChatRole.user, content: '$i'),
        );
      }
      await _pumpApp(tester, memory: repo);
      expect(find.text('51'), findsOneWidget);
      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-ai')));
      await tester.pumpAndSettle();
      expect(find.text('51 tin nhắn đã lưu cục bộ'), findsOneWidget);
      await ConversationEvents.clear(repo);
      await tester.pumpAndSettle();
      expect(find.text('0 tin nhắn đã lưu cục bộ'), findsOneWidget);
      await tester.tap(find.text('Trang chủ'));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'toggle blocks double taps and returns to Show after permission denial',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var shows = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('x-slayer/overlay_channel'),
        (call) async {
          if (call.method == 'isOverlayActive') return false;
          if (call.method == 'showOverlay') shows++;
          return false;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('x-slayer/overlay_channel'),
          null,
        ),
      );
      final permission = _ControlledPermission();
      await _pumpApp(tester, permission: permission);
      final toggle = find.byKey(const Key('toggle_pet'));
      await tester.tap(toggle);
      await tester.pump();
      expect(find.text('Đang hiện…'), findsOneWidget);
      expect(tester.widget<FilledButton>(toggle).onPressed, isNull);
      await tester.tap(toggle);
      await tester.pump();
      expect(permission.requests, 1);
      permission.result.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Hiện Z'), findsOneWidget);
      expect(tester.widget<FilledButton>(toggle).onPressed, isNotNull);
      expect(shows, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'toggle hides once, rereads native state and refreshes after resume',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var active = true;
      var closes = 0;
      final close = Completer<bool>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('x-slayer/overlay_channel'),
        (call) async {
          if (call.method == 'isOverlayActive') return active;
          if (call.method == 'closeOverlay') {
            closes++;
            return close.future;
          }
          return false;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('x-slayer/overlay_channel'),
          null,
        ),
      );
      await _pumpApp(tester);
      final toggle = find.byKey(const Key('toggle_pet'));
      expect(find.text('Ẩn Z'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pump();
      expect(find.text('Đang ẩn…'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pump();
      expect(closes, 1);
      close.complete(true);
      await tester.pump();
      expect(find.text('Đang ẩn…'), findsOneWidget);
      active = false;
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Hiện Z'), findsOneWidget);
      active = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Ẩn Z'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Z def vào căn cứ, lưu riêng trên thiết bị và không hiện kỷ lục', (
    tester,
  ) async {
    const oldKey = 'giu_cong.records.v1';
    SharedPreferences.setMockInitialValues({
      oldKey: 'v0.1',
      'z_def.best.v1': 412,
    });
    const storage = PrefsZDefStorage();
    expect(await storage.read(), isNull);
    const saved =
        '{"parts":120,"towers":{},"ammo":{},"skills":{},"modules":{},"passives":{},"stars":{},"won":[]}';
    await storage.write(saved);
    expect(await storage.read(), saved);

    await _pumpApp(tester);
    expect(find.text('Giữ Cổng'), findsNothing);
    final tile = find.byKey(const Key('feature-z_def'));
    expect(find.text('Z def'), findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Cây tiến hóa'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.textContaining('Kỷ lục'), findsNothing);
    await tester.tap(find.text('Chiến dịch'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('stage-5')));
    await tester.tap(find.byKey(const ValueKey('stage-5')));
    await tester.pumpAndSettle();
    expect(find.text('Bài 5 · Nữ chúa xuất hiện'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('stage-1')));
    await tester.tap(find.byKey(const ValueKey('stage-1')));
    await tester.pumpAndSettle();
    expect(find.text('Bài 1 · Dấu chân lạ'), findsOneWidget);
    await tester.tap(find.text('Trinh sát'));
    await tester.pumpAndSettle();
    expect(find.text('Trinh sát · Bài 1 · 3 đợt'), findsOneWidget);
    expect(find.text('Súng băng'), findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getInt('z_def.best.v1'),
      412,
    );
    expect((await SharedPreferences.getInstance()).getString(oldKey), 'v0.1');
    await tester.pumpWidget(const SizedBox());
  });

  final homes = find.byType(ZDefHome, skipOffstage: false);
  final healthScreens = find.byType(HealthScreen, skipOffstage: false);

  Future<Future<void> Function(String)> pumpRoutes(
    WidgetTester tester, {
    String? initial,
  }) async {
    // Tránh dùng lại Future đọc màn chơi thuộc đồng hồ giả của test trước.
    rootBundle.clear();
    // Có bản lưu trên máy để game không tự tìm bản sao Drive khi vào lần đầu.
    SharedPreferences.setMockInitialValues({
      PrefsZDefStorage.key: Progress().encode(),
    });
    final messenger = tester.binding.defaultBinaryMessenger;
    const alarm = MethodChannel('com.petserve/alarm');
    String? pending = initial;
    messenger.setMockMethodCallHandler(alarm, (call) async {
      if (call.method != 'takeTasksRoute') return null;
      final route = pending;
      pending = null;
      return route;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(alarm, null));
    await _pumpApp(tester);
    expect(pending, isNull);
    return (String route) async {
      pending = route;
      await messenger.handlePlatformMessage(
        'petserve/tasks-route',
        const StandardMethodCodec().encodeMethodCall(const MethodCall('open')),
        (_) {},
      );
      await tester.pump();
      expect(homes.evaluate().length, lessThanOrEqualTo(1));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(pending, isNull);
    };
  }

  Future<PlayScreenState> startBattle(WidgetTester tester) async {
    expect(homes, findsOneWidget);
    expect(ModalRoute.of(tester.element(homes))!.settings.name, 'z_def');
    for (final text in ['Chiến dịch', 'Trinh sát', 'Vào trận', 'Bắt đầu']) {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
    expect(play.game.fighting, isTrue);
    return play;
  }

  testWidgets('mở lạnh Đếm ngược, chạm lại thông báo không mở chồng', (tester) async {
    final open = await pumpRoutes(tester, initial: 'countdown');
    final screens = find.byType(CountdownScreen, skipOffstage: false);
    expect(screens, findsOneWidget);
    final route = ModalRoute.of(tester.element(screens));
    expect(route!.settings.name, 'countdown');
    await open('countdown');
    expect(screens, findsOneWidget);
    expect(ModalRoute.of(tester.element(screens)), same(route));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screens, findsNothing);
  });

  testWidgets('mở lạnh Z def đúng một lần, Quay lại về Trang chủ', (
    tester,
  ) async {
    final open = await pumpRoutes(tester, initial: 'z_def');
    final home = tester.state(homes);
    await open('z_def');
    expect(tester.state(homes), same(home));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(homes, findsNothing);
    expect(find.byKey(const Key('feature-z_def')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mở lại khi đang Quay lại không tạo hai ZDefHome', (
    tester,
  ) async {
    final open = await pumpRoutes(tester, initial: 'z_def');
    final old = tester.state(homes);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(old.mounted, isTrue);
    await open('z_def');
    await tester.pumpAndSettle();
    expect(old.mounted, isFalse);
    expect(homes, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final fromHome in [true, false]) {
    testWidgets('giữ nguyên trận khi gọi lại Z def (từ Trang chủ: $fromHome)', (
      tester,
    ) async {
      final open = await pumpRoutes(tester);
      if (fromHome) {
        final tile = find.byKey(const Key('feature-z_def'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
      } else {
        await open('z_def');
      }
      await tester.pumpAndSettle();
      final play = await startBattle(tester);
      final game = play.game;
      await open('z_def');
      expect(homes, findsOneWidget);
      expect(
        tester.state<PlayScreenState>(find.byType(PlayScreen)).game,
        same(game),
      );
      await open('notices');
      expect(find.byType(PlayScreen), findsNothing);
      await open('health');
      expect(healthScreens, findsOneWidget);
      await open('z_def');
      expect(healthScreens, findsNothing);
      expect(homes, findsOneWidget);
      expect(
        tester.state<PlayScreenState>(find.byType(PlayScreen)).game,
        same(game),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Sức khỏe → Z def → Đạp xe chỉ có một Sức khỏe và giữ trận', (
    tester,
  ) async {
    final open = await pumpRoutes(tester, initial: 'health');
    expect(healthScreens, findsOneWidget);
    await open('z_def');
    await tester.pumpAndSettle();
    final play = await startBattle(tester);
    await open('health');
    expect(healthScreens, findsOneWidget);
    expect(find.byType(HealthScreen), findsOneWidget);
    expect(homes, findsOneWidget);
    expect(
      tester.state(find.byType(PlayScreen, skipOffstage: false)),
      same(play),
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(healthScreens, findsNothing);
    expect(tester.state(find.byType(PlayScreen)), same(play));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('thông báo chuyến đạp mở Sức khỏe một lần, không chồng màn', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final messenger = tester.binding.defaultBinaryMessenger;
    const alarm = MethodChannel('com.petserve/alarm');
    messenger.setMockMethodCallHandler(
      alarm,
      (call) async => call.method == 'takeTasksRoute' ? 'health' : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(alarm, null));
    await _pumpApp(tester);
    expect(find.text('Sức khỏe'), findsOneWidget);
    expect(find.byKey(const Key('feature-health')), findsNothing);
    // Bấm thông báo lần nữa khi màn đang mở.
    await messenger.handlePlatformMessage(
      'petserve/tasks-route',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('open')),
      (_) {},
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feature-health')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Trang chủ gom thẻ Z, lưới chức năng và tổng quan', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpApp(tester);

    expect(find.text('PetServe Z'), findsOneWidget);
    expect(find.text('Mốc 5'), findsNothing);
    expect(find.text('Hiện Z'), findsOneWidget);
    expect(find.text('Ẩn Z'), findsNothing);
    expect(find.byKey(const Key('toggle_pet')), findsOneWidget);
    // Chưa cấp quyền nổi nên có cảnh báo.
    expect(find.byKey(const Key('permission-warning')), findsOneWidget);
    expect(
      tester
          .widget<FeatureGrid>(find.byType(FeatureGrid))
          .features
          .map((feature) => feature.id),
      <String>[
        'chat',
        'desk',
        'money',
        'music',
        'alarm',
        'tasks',
        'z_def',
        'health',
      ],
    );
    for (final label in <String>['Nói', 'Chuyển tệp', 'Lịch sử chat']) {
      expect(find.text(label), findsNothing, reason: label);
    }
    expect(find.text('Tin nhắn đã lưu'), findsOneWidget);
    expect(find.text('Trang chủ'), findsOneWidget);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Nhật ký'), findsNothing);
    expect(find.text('Tổng quan'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('có nhật ký chat: Trang chủ không có ô, Cài đặt vẫn mở được', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpApp(tester, memory: _LogRepository());
    expect(find.byKey(const Key('feature-history')), findsNothing);
    expect(find.text('Lịch sử chat'), findsNothing);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-drive')));
    await tester.pumpAndSettle();
    final open = find.byKey(const Key('open_chat_history'));
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat_history_search')), findsOneWidget);
    expect(find.text('Phiên mẫu'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chạm ô Chat thì mic tắt, giữ ô Chat thì nghe luôn', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const voice = MethodChannel('petserve/voice');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(voice, (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        voice,
        null,
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await _pumpApp(tester);
    final tile = find.byKey(const Key('feature-chat'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();

    await tester.tap(tile);
    await settle();
    var panel = tester.widget<MiniChatPanel>(find.byType(MiniChatPanel));
    expect(panel.startWithMic, isFalse);
    expect(calls, isNot(contains('listen')));
    panel.onClose();
    await settle();
    expect(find.byType(MiniChatPanel), findsNothing);

    await tester.longPress(tile);
    await settle();
    panel = tester.widget<MiniChatPanel>(find.byType(MiniChatPanel));
    expect(panel.startWithMic, isTrue);
    expect(calls, contains('listen'));
    panel.onClose();
    await settle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chạm thông báo chuyển tệp vẫn mở thẳng màn Chuyển tệp', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const alarm = MethodChannel('com.petserve/alarm');
    const transfers = MethodChannel('petserve/transfers');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? route = 'transfers';
    messenger.setMockMethodCallHandler(alarm, (call) async {
      if (call.method != 'takeTasksRoute') throw MissingPluginException();
      final taken = route;
      route = null;
      return taken;
    });
    messenger.setMockMethodCallHandler(transfers, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(alarm, null);
      messenger.setMockMethodCallHandler(transfers, null);
    });
    await _pumpApp(tester);
    expect(route, isNull);
    expect(find.text('Chọn tệp gửi tới PC'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cảnh báo quyền nổi ẩn khi đã cấp quyền', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const channel = MethodChannel('x-slayer/overlay_channel');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'isOverlayActive' ? false : true,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await _pumpApp(tester, permission: _ControlledPermission()..granted = true);
    expect(find.byKey(const Key('permission-warning')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Cài đặt là danh sách, mỗi dòng mở một trang con', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpApp(tester);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    for (final id in <String>[
      'pet',
      'ai',
      'drive',
      'actions',
      'look',
      'advanced',
    ]) {
      expect(find.byKey(Key('settings-$id')), findsOneWidget, reason: id);
    }
    expect(find.text('Cấu hình AI'), findsNothing);

    await tester.tap(find.byKey(const Key('settings-ai')));
    await tester.pumpAndSettle();
    expect(find.text('Trí tuệ AI'), findsOneWidget);
    expect(find.text('Cấu hình AI'), findsOneWidget);
    expect(find.text('Test kết nối AI'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-drive')));
    await tester.pumpAndSettle();
    expect(find.text('Kết nối Google Drive Hub'), findsOneWidget);
    expect(find.text('Đồng bộ từ Drive'), findsOneWidget);
    expect(find.text('Đồng bộ gần nhất: Chưa đồng bộ'), findsOneWidget);
    expect(find.text('Test đẩy 1 task mẫu'), findsOneWidget);

    // Bấm lại Cài đặt ở thanh dưới thì về danh sách.
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-look')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-look')));
    await tester.pumpAndSettle();
    expect(find.text('Tự động'), findsOneWidget);
    expect(find.text('Sáng'), findsOneWidget);
    expect(find.text('Tối'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-pet')));
    await tester.pumpAndSettle();
    expect(find.text('Biểu cảm của Z'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-advanced')));
    await tester.pumpAndSettle();
    expect(find.text('Nhật ký'), findsOneWidget);
    expect(find.byKey(const Key('log-export')), findsOneWidget);
    expect(find.text('Ping Overlay'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nút Quay lại của Android: trang con, danh sách rồi Trang chủ', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpApp(tester);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-ai')));
    await tester.pumpAndSettle();
    expect(find.text('Cấu hình AI'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-ai')), findsOneWidget);
    expect(find.text('Cấu hình AI'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feature-chat')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Redesigned UI fits 375x667 small phone in Dark theme without overflow',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_theme_mode': 'dark',
      });
      await tester.binding.setSurfaceSize(const Size(375, 667));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _pumpApp(tester);
      expect(find.text('PetServe Z'), findsOneWidget);
      expect(find.byKey(const Key('feature-z_def')), findsOneWidget);

      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-drive')));
      await tester.pumpAndSettle();
      expect(find.text('Đồng bộ từ Drive'), findsOneWidget);
    },
  );

  group('Nhật ký trên máy', () {
    test('kho khóa lỗi: AppLog vẫn ghi, che theo mẫu và báo một lần', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      var broken = true;
      final log = AppLog(
        directory: () async => dir,
        secrets: () async {
          if (broken) throw PlatformException(code: 'read');
          return const ['fake-station-token'];
        },
      );
      log.add('mở trạm');
      log.add('khóa AIzaSyFAKE0000000000000000000000000000000');
      await log.flush();
      broken = false;
      log.add('token fake-station-token');
      await log.flush();
      final lines = (await File(
        '${dir.path}/${AppLog.fileName}',
      ).readAsLines()).map((line) => line.substring(11)).toList();
      expect(lines, [
        AppLog.storeErrorNotice,
        'mở trạm',
        'khóa ${SecretRedactor.mask}',
        'token ${SecretRedactor.mask}',
      ]);
      expect(await log.lines(), hasLength(4));
    });

    test('AppLog che từng mẫu trước khi ghi và khi chia sẻ văn bản', () async {
      final cases = jsonDecode(
        await File('test/fixtures/secret_redaction.json').readAsString(),
      ) as Map<String, dynamic>;
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final log = AppLog(directory: () async => dir);
      for (final line in cases.keys) {
        log.add(line);
      }
      await log.flush();
      final file = File('${dir.path}/${AppLog.fileName}');
      expect(
        (await file.readAsLines()).map((line) => line.substring(11)),
        cases.values,
      );

      const channel = MethodChannel('petserve/app');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? shared;
      messenger.setMockMethodCallHandler(channel, (call) async {
        shared = call.arguments['text'] as String;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(await shareLogText(cases.keys.join('\n')), isTrue);
      expect(shared, cases.values.join('\n'));
    });

    test('che bí mật đã lưu ngay từ dòng đầu, cả sau khi đổi khóa', () async {
      const storage = FlutterSecureStorage();
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      addTearDown(() => storage.deleteAll());
      final log = AppLog(directory: () async => dir);
      const secrets = [
        'fake-gemini',
        'fake-claude',
        'fake-hub',
        'https://example.invalid/old',
        'fake-sign',
        'fake-agree',
        '100.64.0.1',
        '100.127.0.9',
        '02:ab:cd:00:01:ff',
        'fake-db',
        '987 654 321',
        'fake-station',
      ];
      await storage.write(key: 'gemini_api_key', value: secrets[0]);
      await storage.write(key: 'claude_api_key', value: secrets[1]);
      await storage.write(
        key: 'drive_connection_v2',
        value: jsonEncode({
          'token': secrets[2],
          'url': secrets[3],
          'revision': 'test',
        }),
      );
      await storage.write(
        key: 'remote_desktop_v1',
        value: jsonEncode({
          'signSeed': secrets[4],
          'agreeSeed': secrets[5],
          'desk': {'host': secrets[6], 'wakeMac': secrets[8]},
          'station': {'host': secrets[7]},
          'lastRemoteId': secrets[10],
          'stationToken': secrets[11],
        }),
      );
      await storage.write(key: 'database_key', value: secrets[9]);
      expect(await loadAppSecrets(), unorderedEquals(secrets));
      log.add(secrets.join(' | '));
      log.add('pin điện thoại yếu');
      final file = File('${dir.path}/${AppLog.fileName}');
      await log.flush();
      // Sau khi đã có cache, thay khóa rồi kiểm tra trực tiếp tệp trước khi Xem.
      await storage.write(key: 'gemini_api_key', value: 'next-key-fake');
      log.add('next-key-fake');
      await log.flush();
      final lines = await file.readAsLines();
      expect(
        lines.first,
        endsWith(List.filled(secrets.length, '[đã ẩn]').join(' | ')),
      );
      expect(lines[1], endsWith('pin điện thoại yếu'));
      expect(lines.last, endsWith('[đã ẩn]'));
    });

    test('lọc lại tệp cũ và văn bản trước khi chia sẻ, kể cả khi cắt 64 KB', () async {
      const storage = FlutterSecureStorage();
      await storage.write(key: 'database_key', value: 'fake-key-legacy');
      addTearDown(() => storage.deleteAll());
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/${AppLog.fileName}');
      final day = AppLog.dayOf(DateTime.now());
      final log = AppLog(directory: () async => dir);
      await log.lines();
      final raw = '$day fake-key-legacy mật khẩu wifi là Fake123';
      await file.writeAsString('$raw\n');
      const channel = MethodChannel('petserve/app');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(await log.shareLogFile([raw]), isTrue);
      expect(calls.single.method, 'shareLogFile');
      expect(
        await file.readAsString(),
        '$day [đã ẩn] mật khẩu wifi là [đã ẩn]\n',
      );
      expect(
        await shareLogText(
          'fake-key-legacy${'x' * (65536 - utf8.encode(raw).length - 8)}\n$raw',
        ),
        isTrue,
      );
      final shared = calls.last.arguments['text'] as String;
      expect(shared, endsWith('$day [đã ẩn] mật khẩu wifi là [đã ẩn]'));
      expect(shared, isNot(contains('legacy')));
      expect(utf8.encode(shared).length, lessThanOrEqualTo(65536));
    });

    test('dòng dài hơn cả tệp vẫn giữ được dòng trước và sau', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final log = AppLog(directory: () async => dir);
      log.add('trước');
      log.add('a${'🐾' * 70000}');
      log.add('sau');

      final lines = await log.lines();
      expect(lines, hasLength(3));
      expect(lines.first, endsWith('trước'));
      expect(lines[1].length, lessThanOrEqualTo(2000));
      expect(lines[1], endsWith('🐾…'));
      expect(lines.last, endsWith('sau'));
      expect(await File('${dir.path}/${AppLog.fileName}').readAsLines(), lines);
    });

    test('thử lại thư mục và ghi bù các dòng trong bộ nhớ', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      var attempts = 0;
      final log = AppLog(
        directory: () async {
          attempts++;
          if (attempts == 1) throw const FileSystemException('tạm thời');
          if (attempts == 2) return null;
          return dir;
        },
        now: () => DateTime(2026, 12, 17),
      );
      log.add('một');
      expect(await log.lines(), ['2026-12-17 một']);
      log.add('hai');
      final lines = await log.lines();
      expect(lines, ['2026-12-17 một', '2026-12-17 hai']);
      expect(await File('${dir.path}/${AppLog.fileName}').readAsLines(), lines);
      expect(attempts, 3);
    });

    test('lines giữ đúng thứ tự khi lọc và ghi tiếp sau rename', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/${AppLog.fileName}');
      await file.writeAsString(
        '2026-12-10 cũ\n2026-12-11 còn\n2026-12-17 mới\n',
      );
      final log = AppLog(
        directory: () async => dir,
        now: () => DateTime(2026, 12, 17),
      );
      final reading = log.lines();
      log.add('tiếp');
      final kept = ['2026-12-11 còn', '2026-12-17 mới'];
      expect(await reading, kept);
      expect(await log.lines(), [...kept, '2026-12-17 tiếp']);
      expect(await file.readAsLines(), [...kept, '2026-12-17 tiếp']);
      expect(await File('${file.path}.tmp').exists(), isFalse);
    });

    test('không ghi đè tệp gốc nếu chưa ghi được tệp tạm', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/${AppLog.fileName}');
      const original = '2026-12-01 cũ\n2026-12-17 còn\n';
      await file.writeAsString(original);
      final blocked = await Directory('${file.path}.tmp').create();
      final log = AppLog(
        directory: () async => dir,
        now: () => DateTime(2026, 12, 17),
      );
      await log.lines();
      expect(await file.readAsString(), original);
      await blocked.delete();
      expect(await log.lines(), ['2026-12-17 còn']);
    });

    test('chỉ chuyển văn bản tối đa 64 KB UTF-8 khi không có tệp', () async {
      const channel = MethodChannel('petserve/app');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var hasFile = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'shareLogFile' ? hasFile : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final log = AppLog(directory: () async => dir);
      final file = File('${dir.path}/${AppLog.fileName}');
      final day = AppLog.dayOf(DateTime.now());
      final sample = '$day ${'🐾' * 508}\n' * 128;
      await file.writeAsString('$sample$day cuối\n');
      final lines = await log.lines();
      expect(await log.shareLogFile(lines), isTrue);
      expect(calls.single.method, 'shareLogFile');
      expect(calls.single.arguments, isNull);

      hasFile = false;
      calls.clear();
      expect(await log.shareLogFile(lines), isTrue);
      expect(calls.map((c) => c.method), ['shareLogFile', 'shareText']);
      final text = calls.last.arguments['text'] as String;
      expect(utf8.encode(text).length, inInclusiveRange(65533, 65536));
      expect(text, isNot(contains('\uFFFD')));
      expect(text, endsWith('cuối'));
    });

    testWidgets('Xem 1.000 dòng chỉ dựng vùng đang cuộn', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(child: LogSection(log: _LongLog())),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('log-view')));
      await tester.pumpAndSettle();
      final box = find.byKey(const Key('log-lines'));
      final list = find.descendant(of: box, matching: find.byType(ListView));
      final rows = find.descendant(of: list, matching: find.byType(Text));
      expect(tester.getSize(box).height, 360);
      expect(tester.widget<ListView>(list).shrinkWrap, isFalse);
      expect(
        tester.widget<ListView>(list).childrenDelegate.estimatedChildCount,
        1000,
      );
      expect(find.text('2026-12-17 dòng 999'), findsOneWidget);
      expect(rows.evaluate().length, lessThan(100));
      await tester.fling(list, const Offset(0, -300), 1500);
      await tester.pumpAndSettle();
      expect(find.text('2026-12-17 dòng 999'), findsNothing);
      expect(rows.evaluate().length, inInclusiveRange(1, 99));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Xem mới nhất trước, Xuất qua bảng chia sẻ, Xóa có hỏi', (
      tester,
    ) async {
      final log = AppLog(directory: () async => null);
      final shared = <String>[];
      log.add('[10:00:00] dòng cũ');
      log.add('[10:00:01] khóa sk-ant-abcdefghijklmnopqrstuvwxyz lọt vào');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: LogSection(
                log: log,
                share: (text) async {
                  shared.add(text);
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('log-view')));
      await tester.pumpAndSettle();
      final texts = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(const Key('log-lines')),
              matching: find.byType(Text),
            ),
          )
          .map((t) => t.data!)
          .toList();
      expect(texts.first, contains('lọt vào'));
      expect(texts.first, isNot(contains('sk-ant-')));
      expect(texts.last, contains('dòng cũ'));

      await tester.tap(find.byKey(const Key('log-export')));
      await tester.pumpAndSettle();
      expect(shared, hasLength(1));
      expect(shared.single, contains('dòng cũ'));
      expect(shared.single, isNot(contains('sk-ant-')));

      await tester.tap(find.byKey(const Key('log-clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có dòng nào.'), findsOneWidget);
    });

    test('bỏ dòng quá 7 ngày và giữ dưới giới hạn dung lượng', () async {
      final dir = await Directory.systemTemp.createTemp('applog');
      addTearDown(() => dir.delete(recursive: true));
      final now = DateTime(2026, 12, 17, 9);
      final log = AppLog(
        directory: () async => dir,
        now: () => now,
        maxBytes: 2000,
      );
      log.add('cũ quá', at: DateTime(2026, 12, 1));
      log.add('vừa trong hạn', at: DateTime(2026, 12, 11));
      var lines = await log.lines();
      expect(lines, <String>['2026-12-11 vừa trong hạn']);

      for (var i = 0; i < 200; i++) {
        log.add('dòng số $i ${'x' * 30}');
      }
      lines = await log.lines();
      final file = File('${dir.path}/${AppLog.fileName}');
      expect(await file.length(), lessThanOrEqualTo(2000));
      expect(lines.last, contains('dòng số 199'));
      expect(lines.first, isNot(contains('dòng số 0 ')));
    });

    test('nội dung nhiều dòng gộp thành một dòng có ngày', () async {
      final log = AppLog(
        directory: () async => null,
        now: () => DateTime(2026, 12, 17),
      );
      log.add('lỗi\n  ở dòng 2');
      expect(await log.lines(), <String>['2026-12-17 lỗi | ở dòng 2']);
    });
  });
}
