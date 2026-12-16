import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/permissions/overlay_permission_service.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/conversation_events.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      expect(find.text('Ẩn Pet'), findsOneWidget);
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
      expect(find.text('51 tin nhắn đã lưu cục bộ'), findsOneWidget);
      await ConversationEvents.clear(repo);
      await tester.pumpAndSettle();
      expect(find.text('0 tin nhắn đã lưu cục bộ'), findsOneWidget);
      await tester.tap(find.text('Tổng quan'));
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
      expect(find.text('Hiện Pet'), findsOneWidget);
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
      expect(find.text('Ẩn Pet'), findsOneWidget);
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
      expect(find.text('Hiện Pet'), findsOneWidget);
      active = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Ẩn Pet'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('ControlPanelScreen renders redesigned 3-tab UI cleanly', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpApp(tester);

    // Tab 0: Tổng quan
    expect(find.text('PetServe • Z'), findsOneWidget);
    expect(find.text('Hiện Pet'), findsOneWidget);
    expect(find.text('Ẩn Pet'), findsNothing);
    expect(find.byKey(const Key('toggle_pet')), findsOneWidget);
    expect(find.text('Tự động'), findsOneWidget);
    expect(find.text('Sáng'), findsOneWidget);
    expect(find.text('Tối'), findsOneWidget);
    expect(find.text('Tổng quan'), findsOneWidget);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Nhật ký'), findsOneWidget);

    // Tab 1: Cài đặt
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('Cấu hình AI'), findsOneWidget);
    expect(find.text('Test kết nối AI'), findsOneWidget);
    expect(find.text('Kết nối Google Drive Hub'), findsOneWidget);
    expect(find.text('Đồng bộ từ Drive'), findsOneWidget);
    expect(find.text('Đồng bộ gần nhất: Chưa đồng bộ'), findsOneWidget);
    expect(find.text('Test đẩy 1 task mẫu'), findsOneWidget);

    // Tab 2: Nhật ký
    await tester.tap(find.text('Nhật ký'));
    await tester.pumpAndSettle();
    expect(find.text('Overlay Bridge Log'), findsOneWidget);
    expect(find.text('Ping Overlay'), findsOneWidget);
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
      expect(find.text('PetServe • Z'), findsOneWidget);

      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      expect(find.text('Đồng bộ từ Drive'), findsOneWidget);
    },
  );
}
