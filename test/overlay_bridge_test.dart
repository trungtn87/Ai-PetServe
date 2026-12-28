import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:petserve/features/pet_overlay/voice_mode.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/constants/overlay_constants.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/pet_overlay/pet_overlay_view.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/renderer/zodiac_pet_pack.dart';
import 'package:petserve/features/pet_overlay/state/pet_state.dart';

class _LoopbackBridge implements OverlayBridge {
  final StreamController<OverlayMessage> incoming =
      StreamController<OverlayMessage>.broadcast();
  final List<OverlayMessage> sent = <OverlayMessage>[];

  @override
  Stream<OverlayMessage> get messages => incoming.stream;

  @override
  Future<void> send(OverlayMessage message) async => sent.add(message);

  @override
  Future<void> dispose() async => incoming.close();
}

/// Chạm đúp vào Z để mở Mini Chat (giữ Z giờ mở menu nhanh).
Future<void> openChat(WidgetTester tester) async {
  final pet = find.byType(GestureDetector).first;
  await tester.tap(pet);
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tap(pet);
}

void main() {
  test('OverlayMessage JSON round-trip keeps type, payload and timestamp', () {
    final original = OverlayMessage.now(
      type: OverlayMessageType.petTapped,
      payload: <String, dynamic>{'mood': 'happy'},
    );
    final restored = OverlayMessage.fromJson(original.toJson());
    expect(restored.type, OverlayMessageType.petTapped);
    expect(restored.payload['mood'], 'happy');
    expect(restored.timestamp, original.timestamp);
  });

  test('ZodiacPetPack falls back to idle for moods without art', () {
    const pack = ZodiacPetPack.goat2027;
    expect(pack.candidatesFor(PetMood.happy), <String>[
      'assets/pet/2027_goat/happy.png',
      'assets/pet/2027_goat/idle.png',
    ]);
    expect(pack.candidatesFor(PetMood.listening), <String>[
      'assets/pet/2027_goat/idle.png',
    ]);
  });

  Future<_LoopbackBridge> pumpOverlay(
    WidgetTester tester,
    List<List<Object>> resizes, {
    List<OverlayFlag>? flags,
    List<OverlayPosition>? moves,
    OverlayPosition initialPosition = const OverlayPosition(0, 0),
    OverlayPosition screenSize = const OverlayPosition(390, 840),
    Future<bool> Function()? appOpener,
    ChatMemoryRepository? memoryRepository,
  }) async {
    final bridge = _LoopbackBridge();
    var currentPos = initialPosition;
    const channel = MethodChannel('x-slayer/overlay_channel');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method != 'updateOverlay') return null;
      final args = call.arguments as Map;
      resizes.add(<Object>[args['width'], args['height'], args['enableDrag']]);
      currentPos = OverlayPosition(args['x'].toDouble(), args['y'].toDouble());
      moves?.add(currentPos);
      return true;
    });
    addTearDown(bridge.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          type: MaterialType.transparency,
          child: PetOverlayView(
            bridge: bridge,
            appOpener: appOpener,
            resizer: (w, h, drag) async => resizes.add(<Object>[w, h, drag]),
            flagUpdater: (flag) async => flags?.add(flag),
            positionReader: () async => currentPos,
            positionMover: (pos) async {
              currentPos = pos;
              moves?.add(pos);
            },
            screenSizeReader: () async => screenSize,
            rendererBuilder: (_) => const PlaceholderPetRenderer(),
            miniChatPetRendererBuilder: (size) =>
                PlaceholderPetRenderer(size: size),
            aiBrain: const MockAiBrainProvider(),
            memoryRepository: memoryRepository ?? InMemoryChatRepository(),
          ),
        ),
      ),
    );
    return bridge;
  }

  for (final launched in [true, false]) {
    testWidgets(
      'input icon vibrates, opens Gemini once and minimizes (launch=$launched)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(332, 430));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final haptics = <Object?>[];
        final calls = <String>[];
        final launch = Completer<bool>();
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments);
            }
            return null;
          },
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('petserve/app'),
          (call) async {
            calls.add(call.method);
            return launch.future;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('petserve/app'),
            null,
          );
        });
        final resizes = <List<Object>>[];
        final flags = <OverlayFlag>[];
        final moves = <OverlayPosition>[];
        await pumpOverlay(tester, resizes, flags: flags, moves: moves);
        await openChat(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ActionChip), findsNothing);
        expect(find.text('PetServe • Z'), findsOneWidget);
        expect(find.text('Xử lý trên máy'), findsOneWidget);
        expect(find.byKey(const Key('mini_chat_menu')), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
        expect(
          find.widgetWithText(TextField, 'Nhắn gì cho Z...'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'draft Gemini');
        final moveCount = moves.length;
        await tester.drag(
          find.byKey(const Key('mini_chat_avatar')),
          const Offset(30, 10),
        );
        await tester.pump();
        expect(calls, isEmpty);
        expect(moves.length, moveCount);
        haptics.clear();
        await tester.tap(find.byKey(const Key('mini_chat_gemini')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('mini_chat_gemini')));
        await tester.pump();
        expect(calls, ['openGemini']);
        expect(haptics, ['HapticFeedbackType.lightImpact']);
        expect(moves.length, moveCount);
        launch.complete(launched);
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(flags.last, OverlayFlag.defaultFlag);
        expect(resizes.last, [
          OverlayConstants.defaultWidth,
          OverlayConstants.defaultHeight,
          true,
        ]);
        await openChat(tester);
        await tester.pumpAndSettle();
        expect(find.text('draft Gemini'), findsOneWidget);
        final beforeDrag = calls.length;
        await tester.drag(
          find.byKey(const Key('mini_chat_drag_handle')),
          const Offset(20, 10),
        );
        await tester.pumpAndSettle();
        expect(moves.length, greaterThan(moveCount));
        expect(calls.length, beforeDrag);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('ping -> pong with mood and timestamps', (tester) async {
    final bridge = await pumpOverlay(tester, <List<Object>>[]);

    bridge.incoming.add(OverlayMessage.now(type: OverlayMessageType.ping));
    await tester.pump();

    final pong = bridge.sent.lastWhere(
      (m) => m.type == OverlayMessageType.pong,
    );
    expect(pong.type, OverlayMessageType.pong);
    expect(pong.payload['mood'], 'idle');
    expect(pong.payload['size'], isNotNull);
    expect(pong.payload['dpr'], isNotNull);
    expect(pong.payload['pongAt'], isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final mode in [VoiceMode.once, VoiceMode.conversation]) {
    testWidgets('old $mode.tap never opens a mic on tap or double tap', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        VoiceSettings.key: '${mode.name}.tap',
      });
      final bridge = await pumpOverlay(tester, <List<Object>>[]);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(VoiceInput.channel, null);
        SharedPreferences.setMockInitialValues({});
      });
      expect((await VoiceSettings.load()).mode, mode);
      await tester.tap(find.byType(GestureDetector).first);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        bridge.sent.map((m) => m.type),
        contains(OverlayMessageType.petTapped),
      );
      expect(find.byType(TextField), findsNothing);
      await openChat(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('tap sends petTapped, shows bubble and resizes window', (
    tester,
  ) async {
    final resizes = <List<Object>>[];
    final bridge = await pumpOverlay(tester, resizes);

    await tester.tap(find.byType(GestureDetector));
    // Wait past kDoubleTapTimeout so single-tap recognizer fires.
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      bridge.sent.map((m) => m.type),
      containsAll(<OverlayMessageType>[
        OverlayMessageType.petTapped,
        OverlayMessageType.moodChanged,
      ]),
    );
    expect(resizes.single[0], OverlayConstants.bubbleWidth);
    expect(resizes.single[1], OverlayConstants.bubbleHeight);

    await tester.pump(const Duration(seconds: 4));
    expect(resizes.last, <Object>[
      OverlayConstants.defaultWidth,
      OverlayConstants.defaultHeight,
      true,
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  for (final useGeminiToClose in [false, true]) {
    testWidgets(
      'goat expands Z chat without launching apps and preserves draft/sync (Gemini=$useGeminiToClose)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(332, 430));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final appCalls = <String>[];
        final haptics = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments);
            }
            return null;
          },
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('petserve/app'),
          (call) async {
            appCalls.add(call.method);
            return true;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('petserve/app'),
            null,
          );
        });
        final repo = InMemoryChatRepository();
        await repo.insertMessage(
          ChatMessage.now(
            role: ChatRole.user,
            content: 'history before maximize',
          ),
        );
        final resizes = <List<Object>>[];
        final moves = <OverlayPosition>[];
        final flags = <OverlayFlag>[];
        final bridge = await pumpOverlay(
          tester,
          resizes,
          moves: moves,
          flags: flags,
          memoryRepository: repo,
          initialPosition: const OverlayPosition(90, 240),
        );
        await openChat(tester);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          'keep draft when expanded',
        );
        haptics.clear();
        await tester.tap(find.byKey(const Key('mini_chat_avatar')));
        await tester.pumpAndSettle();
        expect(resizes.last, [390, 840, false]);
        expect(moves.last.x, 0);
        expect(moves.last.y, 0);
        expect(appCalls, isEmpty);
        expect(haptics, ['HapticFeedbackType.lightImpact']);
        await tester.binding.setSurfaceSize(const Size(390, 840));
        await tester.pumpAndSettle();
        expect(find.text('keep draft when expanded'), findsOneWidget);
        expect(find.text('history before maximize'), findsOneWidget);
        expect(find.byType(ActionChip), findsNothing);
        expect(find.byKey(const Key('mini_chat_menu')), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
          isTrue,
        );
        final resizeCount = resizes.length;
        final moveCount = moves.length;
        await tester.tap(find.byKey(const Key('mini_chat_avatar')));
        await tester.drag(
          find.byKey(const Key('mini_chat_drag_handle')),
          const Offset(30, 20),
        );
        await tester.pumpAndSettle();
        expect(resizes.length, resizeCount);
        expect(moves.length, moveCount);
        await repo.insertMessage(
          ChatMessage.now(
            role: ChatRole.model,
            content: 'synced while full screen',
          ),
        );
        bridge.incoming.add(
          OverlayMessage.now(type: OverlayMessageType.chatUpdated),
        );
        await tester.pumpAndSettle();
        expect(find.text('synced while full screen'), findsOneWidget);
        await tester.tap(
          useGeminiToClose
              ? find.byKey(const Key('mini_chat_gemini'))
              : find.byIcon(Icons.close_rounded),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(resizes.last, [
          OverlayConstants.defaultWidth,
          OverlayConstants.defaultHeight,
          true,
        ]);
        expect(flags.last, OverlayFlag.defaultFlag);
        expect(appCalls, useGeminiToClose ? ['openGemini'] : isEmpty);
        expect(moves.last.x, 90);
        expect(moves.last.y, 240);
        await openChat(tester);
        await tester.pumpAndSettle();
        expect(resizes.last, [
          OverlayConstants.miniChatWidth,
          OverlayConstants.miniChatHeight,
          false,
        ]);
        expect(find.text('keep draft when expanded'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'double tap opens MiniChatPanel at upper-center, supports header drag and restores position on close',
    (tester) async {
      final resizes = <List<Object>>[];
      final flags = <OverlayFlag>[];
      final moves = <OverlayPosition>[];
      await tester.binding.setSurfaceSize(const Size(360, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await pumpOverlay(
        tester,
        resizes,
        flags: flags,
        moves: moves,
        initialPosition: const OverlayPosition(120, 260),
        screenSize: const OverlayPosition(390, 840),
      );

      final gesture = find.byType(GestureDetector);
      await tester.tap(gesture);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(gesture);
      await tester.pumpAndSettle();

      expect(find.text('PetServe • Z'), findsOneWidget);
      expect(flags, <OverlayFlag>[OverlayFlag.focusPointer]);
      expect(resizes.last, <Object>[
        OverlayConstants.miniChatWidth,
        OverlayConstants.miniChatHeight,
        false,
      ]);
      // On 840dp screen: topMargin(80) + chatH/2(215) - screenH/2(420) = -125.
      expect(moves.first.x, 0);
      expect(moves.first.y, -125);

      // Dragging header handle calls moveOverlay with shifted coordinates.
      await tester.drag(
        find.byKey(const Key('mini_chat_drag_handle')),
        const Offset(40, 30),
      );
      await tester.pumpAndSettle();
      expect(moves.length, greaterThan(1));
      expect(moves.last.x, greaterThan(0));
      expect(moves.last.y, greaterThan(-125));

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('PetServe • Z'), findsNothing);
      expect(flags.last, OverlayFlag.defaultFlag);
      expect(resizes.last, <Object>[
        OverlayConstants.defaultWidth,
        OverlayConstants.defaultHeight,
        true,
      ]);
      expect(moves.last.x, 120);
      expect(moves.last.y, 260);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('setPetState from app updates Overlay mood (reflected in pong)', (
    tester,
  ) async {
    final bridge = await pumpOverlay(tester, <List<Object>>[]);

    bridge.incoming.add(
      OverlayMessage.now(
        type: OverlayMessageType.setPetState,
        payload: const PetState(mood: PetMood.thinking).toJson(),
      ),
    );
    await tester.pump();
    bridge.incoming.add(OverlayMessage.now(type: OverlayMessageType.ping));
    await tester.pump();

    final pong = bridge.sent.lastWhere(
      (m) => m.type == OverlayMessageType.pong,
    );
    expect(pong.payload['mood'], 'thinking');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'overlay menu collapses only on launch success and keeps draft across reopen',
    (tester) async {
      var launchSuccess = false;
      var appLaunches = 0;
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final resizes = <List<Object>>[];
      final bridge = await pumpOverlay(
        tester,
        resizes,
        appOpener: () async {
          appLaunches++;
          return launchSuccess;
        },
      );
      await openChat(tester);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'draft retained');
      Future<void> enterApp() async {
        await tester.tap(find.byKey(const Key('mini_chat_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vào app'));
        await tester.pumpAndSettle();
      }

      await enterApp();
      expect(appLaunches, 1);
      expect(find.text('draft retained'), findsOneWidget);
      expect(resizes.last.take(2), [
        OverlayConstants.miniChatWidth,
        OverlayConstants.miniChatHeight,
      ]);
      launchSuccess = true;
      await enterApp();
      expect(appLaunches, 2);
      expect(find.byType(TextField), findsNothing);
      expect(resizes.last, [
        OverlayConstants.defaultWidth,
        OverlayConstants.defaultHeight,
        true,
      ]);
      bridge.incoming.add(OverlayMessage.now(type: OverlayMessageType.ping));
      await tester.pump();
      await openChat(tester);
      await tester.pumpAndSettle();
      expect(find.text('draft retained'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
