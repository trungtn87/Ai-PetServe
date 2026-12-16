import 'dart:async';

import 'package:flutter/services.dart';
import 'package:petserve/features/pet_overlay/edge_settings.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/constants/overlay_constants.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/pet_overlay_view.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';

class _Bridge implements OverlayBridge {
  final incoming = StreamController<OverlayMessage>.broadcast();

  @override
  Stream<OverlayMessage> get messages => incoming.stream;

  @override
  Future<void> send(OverlayMessage message) async {}

  @override
  Future<void> dispose() async => incoming.close();
}

class _Harness {
  final resizes = <List<Object>>[];
  final moves = <OverlayPosition>[];
  final music = <String>[];
  String status = 'đang tạm dừng';
  OverlayPosition position;
  _Harness(this.position);
}

Future<_Harness> _pump(
  WidgetTester tester, {
  OverlayPosition start = const OverlayPosition(170, -300),
}) async {
  final h = _Harness(start);
  final bridge = _Bridge();
  addTearDown(bridge.dispose);
  await tester.binding.setSurfaceSize(const Size(332, 430));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        type: MaterialType.transparency,
        child: PetOverlayView(
          bridge: bridge,
          resizer: (w, h2, drag) async => h.resizes.add(<Object>[w, h2, drag]),
          flagUpdater: (_) async {},
          positionReader: () async => h.position,
          positionMover: (pos) async {
            h.position = pos;
            h.moves.add(pos);
          },
          screenSizeReader: () async => const OverlayPosition(390, 840),
          rendererBuilder: (_) => const PlaceholderPetRenderer(),
          miniChatPetRendererBuilder: (size) =>
              PlaceholderPetRenderer(size: size),
          aiBrain: const MockAiBrainProvider(),
          memoryRepository: InMemoryChatRepository(),
          musicStatus: () async => h.status,
          musicCommand: (action, value) async {
            h.music.add(action);
            if (action == 'play') h.status = 'đang phát';
            if (action == 'pause') h.status = 'đang tạm dừng';
            return AiResponse(text: 'Kết quả $action.', modelUsed: 'Z');
          },
        ),
      ),
    ),
  );
  return h;
}

Future<void> _hold(WidgetTester tester) async {
  await tester.longPress(find.byType(GestureDetector).first);
  await tester.pumpAndSettle();
}

List<MethodCall> mockEdge(WidgetTester tester) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(PetEdge.channel, (call) async {
    calls.add(call);
    if (call.method == 'read') return {'supported': true, 'delay': 10};
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(PetEdge.channel, null));
  return calls;
}

void main() {
  testWidgets('Z nép cạnh nhận một chạm để hiện, hai chạm để mở chat', (
    tester,
  ) async {
    final calls = mockEdge(tester);
    await _pump(tester);
    await tester.binding.setSurfaceSize(const Size(17, 96));
    await tester.pumpAndSettle();
    final edge = find.byKey(const Key('z-edge'));
    expect(tester.getSize(edge).width, 17);
    await tester.tap(edge);
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls.single.method, 'resume');
    expect(find.byType(MiniChatPanel), findsNothing);
    await tester.tap(edge);
    await tester.pump(const Duration(milliseconds: 90));
    await tester.binding.setSurfaceSize(const Size(332, 430));
    await tester.tap(edge);
    await tester.pumpAndSettle();
    expect(calls.length, 2);
    expect(find.byType(MiniChatPanel), findsOneWidget);
  });

  testWidgets('Tạm ẩn từ menu sau khi trả cửa sổ về cỡ Z', (tester) async {
    final calls = mockEdge(tester);
    final h = await _pump(tester);
    await tester.binding.setSurfaceSize(const Size(264, 240));
    await tester.pump();
    await _hold(tester);
    await tester.tap(find.byTooltip('Tạm ẩn Z'));
    await tester.pumpAndSettle();
    await tester.pump(OverlayConstants.petMenuIdle);
    expect(find.byKey(const Key('pet-quick-menu')), findsOneWidget);
    for (final label in [
      'Ẩn 15 phút',
      'Ẩn 30 phút',
      'Ẩn 1 giờ',
      'Ẩn đến khi gọi lại',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Ẩn 30 phút'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'pause');
    expect(calls.single.arguments, 30);
    expect(h.resizes.last, [96, 96, true]);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
  });

  testWidgets('Hiển thị Z đọc cấu hình đã lưu và tắt tự nép', (tester) async {
    final calls = mockEdge(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: EdgeSettings())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hiển thị Z'));
    await tester.pumpAndSettle();
    expect(find.text('10 giây'), findsOneWidget);
    await tester.tap(find.text('Tự động nép cạnh'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'set');
    expect(calls.last.arguments, {'key': 'auto', 'value': 0});
    expect(find.text('10 giây'), findsNothing);
  });

  testWidgets('giữ Z hiện menu nằm trọn trong màn hình', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);

    expect(find.byKey(const Key('pet-quick-menu')), findsOneWidget);
    for (final label in ['Chat', 'Nói', 'Máy tính']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(h.resizes.last, [
      OverlayConstants.petMenuWidth,
      OverlayConstants.petMenuHeight,
      false,
    ]);
    // Màn hình rộng 390, menu rộng 264: tâm menu lệch tối đa 63 khỏi giữa.
    expect(h.moves.last.x, 63);
    expect(h.moves.last.y, -300);
    expect(find.byTooltip('Phát nhạc'), findsOneWidget);
  });

  testWidgets('nút nhạc gửi lệnh và đổi phát/dừng', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);

    await tester.tap(find.byKey(const Key('pet-menu-play')));
    await tester.pumpAndSettle();
    expect(h.music, ['play']);
    expect(find.text('Kết quả play.'), findsOneWidget);
    expect(find.byTooltip('Tạm dừng'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pet-menu-play')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pet-menu-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pet-menu-previous')));
    await tester.pumpAndSettle();
    expect(h.music, ['play', 'pause', 'next', 'previous']);
    expect(find.byTooltip('Phát nhạc'), findsOneWidget);
  });

  testWidgets('đang phát thì menu hiện nút tạm dừng ngay', (tester) async {
    final h = await _pump(tester);
    h.status = 'đang phát';
    await _hold(tester);
    expect(find.byTooltip('Tạm dừng'), findsOneWidget);
  });

  testWidgets('Chat mở Mini Chat, đóng chat thì Z về chỗ cũ', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();

    final panel = tester.widget<MiniChatPanel>(find.byType(MiniChatPanel));
    expect(panel.startWithMic, isFalse);
    expect(panel.startWithDesk, isFalse);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(h.resizes.last, [
      OverlayConstants.miniChatWidth,
      OverlayConstants.miniChatHeight,
      false,
    ]);

    panel.onClose();
    await tester.pumpAndSettle();
    expect(h.resizes.last, [
      OverlayConstants.defaultWidth,
      OverlayConstants.defaultHeight,
      true,
    ]);
    expect(h.moves.last.x, 170);
    expect(h.moves.last.y, -300);
  });

  testWidgets('Nói mở chat với mic, Máy tính mở chat bật giao việc', (
    tester,
  ) async {
    await _pump(tester);
    await _hold(tester);
    await tester.tap(find.text('Nói'));
    await tester.pumpAndSettle();
    var panel = tester.widget<MiniChatPanel>(find.byType(MiniChatPanel));
    expect(panel.startWithMic, isTrue);
    panel.onClose();
    await tester.pumpAndSettle();

    await _hold(tester);
    await tester.tap(find.text('Máy tính'));
    await tester.pumpAndSettle();
    panel = tester.widget<MiniChatPanel>(find.byType(MiniChatPanel));
    expect(panel.startWithDesk, isTrue);
    expect(panel.startWithMic, isFalse);
  });

  testWidgets('nút đóng và hết giờ chờ đều trả Z về chỗ cũ', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);
    await tester.tap(find.byKey(const Key('pet-menu-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(h.resizes.last, [
      OverlayConstants.defaultWidth,
      OverlayConstants.defaultHeight,
      true,
    ]);
    expect(h.moves.last.x, 170);

    await _hold(tester);
    expect(find.byKey(const Key('pet-quick-menu')), findsOneWidget);
    await tester.pump(OverlayConstants.petMenuIdle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(h.moves.last.x, 170);
  });
}
