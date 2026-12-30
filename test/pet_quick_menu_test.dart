import 'dart:async';

import 'package:flutter/services.dart';
import 'package:petserve/features/pet_overlay/edge_settings.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:petserve/features/pet_overlay/voice_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/constants/overlay_constants.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/pet_menu_items.dart';
import 'package:petserve/features/pet_overlay/pet_menu_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:petserve/features/pet_overlay/pet_overlay_view.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/state/pet_behavior_controller.dart';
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
  var updates = 0;
  var statusReads = 0;
  var appOpened = 0;
  var moneyOpened = 0;
  var healthOpened = 0;
  String status = 'đang tạm dừng';
  OverlayPosition position;
  _Harness(this.position);
}

Future<_Harness> _pump(
  WidgetTester tester, {
  OverlayPosition start = const OverlayPosition(170, -300),
  List<PetMenuItem> items = PetMenuSetup.defaultShown,
  PetBehaviorController? controller,
  OverlayFlagUpdater? flagUpdater,
  OverlayMusicStatus? musicStatus,
}) async {
  final h = _Harness(start);
  const channel = MethodChannel('x-slayer/overlay_channel');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    if (call.method != 'updateOverlay') return null;
    h.updates++;
    final args = call.arguments as Map;
    h.resizes.add(<Object>[args['width'], args['height'], args['enableDrag']]);
    h.position = OverlayPosition(args['x'].toDouble(), args['y'].toDouble());
    h.moves.add(h.position);
    return true;
  });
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
          controller: controller,
          resizer: (w, h2, drag) async => h.resizes.add(<Object>[w, h2, drag]),
          flagUpdater: flagUpdater ?? (_) async {},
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
          musicStatus: () async {
            h.statusReads++;
            return musicStatus == null ? h.status : await musicStatus();
          },
          menuItemsReader: () async => items,
          moneyOpener: () async {
            h.moneyOpened++;
            return true;
          },
          healthOpener: () async {
            h.healthOpened++;
            return true;
          },
          appOpener: () async {
            h.appOpened++;
            return true;
          },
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

  testWidgets('Giữ liên tiếp chỉ mở một menu và đọc trạng thái nhạc một lần', (
    tester,
  ) async {
    final status = Completer<String?>();
    final h = await _pump(tester, musicStatus: () => status.future);
    await _hold(tester);
    await _hold(tester);
    expect(h.statusReads, 1);
    status.complete('đang phát');
    await tester.pumpAndSettle();
    expect(h.statusReads, 1);
    expect(find.byTooltip('Tạm dừng'), findsOneWidget);
    expect(h.updates, 1);
    expect(h.resizes, [
      [264, 420, false],
    ]);
    expect(h.moves.single.y, -138);
    await tester.tap(find.byKey(const Key('pet-menu-close')));
    await tester.pumpAndSettle();
    expect(h.updates, 2);
    expect(h.resizes.last, [96, 96, true]);
    expect(h.moves.last.y, -300);
  });

  testWidgets('Phản ứng của Z không đổi kích thước menu đang mở', (
    tester,
  ) async {
    final controller = PetBehaviorController();
    addTearDown(controller.dispose);
    final h = await _pump(tester, controller: controller);
    await _hold(tester);
    controller.onTap();
    await tester.pump();
    expect(h.resizes, [
      [264, 420, false],
    ]);
    await tester.tap(find.byKey(const Key('pet-menu-close')));
    await tester.pumpAndSettle();
    expect(h.resizes.last, [96, 96, true]);
    expect(find.text(controller.bubbleText!), findsNothing);
  });

  testWidgets('Hết 30 giây đóng cả lựa chọn Tạm ẩn và menu, không ẩn Z', (
    tester,
  ) async {
    final calls = mockEdge(tester);
    final h = await _pump(tester);
    await _hold(tester);
    await tester.tap(find.byTooltip('Tạm ẩn Z'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 29));
    expect(find.text('Ẩn 15 phút'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Ẩn 15 phút'), findsNothing);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(calls, isEmpty);
    expect(h.resizes.last, [96, 96, true]);
    await _hold(tester);
    expect(find.byKey(const Key('pet-quick-menu')), findsOneWidget);
  });

  testWidgets(
    'Đóng khi đang mở Nói, kết quả cũ không di chuyển chat mới hay bật mic',
    (tester) async {
      final focus = Completer<void>();
      var first = true;
      final h = await _pump(
        tester,
        flagUpdater: (flag) async {
          if (flag == OverlayFlag.focusPointer && first) {
            first = false;
            await focus.future;
          }
        },
      );
      await _hold(tester);
      await tester.tap(find.text('Nói'));
      await tester.pumpAndSettle();
      final chat = find.byType(MiniChatPanel);
      tester.widget<MiniChatPanel>(chat).onClose();
      await tester.pumpAndSettle();
      await _hold(tester);
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      expect(h.updates, 4);
      focus.complete();
      await tester.pumpAndSettle();
      expect(h.moves.length, 4);
      expect(h.resizes.length, 4);
      expect(tester.widget<MiniChatPanel>(chat).startWithMic, isFalse);
    },
  );

  testWidgets('Tạm ẩn từ menu sau khi trả cửa sổ về cỡ Z', (tester) async {
    final calls = mockEdge(tester);
    final h = await _pump(tester);
    await tester.binding.setSurfaceSize(const Size(264, 420));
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

  testWidgets('giữ Z ở nửa trên: menu bật xuống ngay dưới Z', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);

    expect(find.byKey(const Key('pet-quick-menu')), findsOneWidget);
    for (final label in [
      'Chat',
      'Nói',
      'Ra lệnh',
      'Máy tính',
      'MoneyFlow',
      'Z def',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    // Đang tạm dừng nhạc: hai hàng nút chính và hàng nhạc.
    expect(find.byKey(const Key('pet-menu-music')), findsOneWidget);
    // Khung menu 96 + 2 × 72 + 84 cộng chỗ của Z 96.
    expect(h.resizes.last, [OverlayConstants.petMenuWidth, 420, false]);
    // Màn hình rộng 390, cửa sổ rộng 264: tâm lệch tối đa 63 khỏi giữa.
    expect(h.moves.last.x, 63);
    // Mép trên cửa sổ trùng mép trên của Z (-300 - 48).
    expect(h.moves.last.y, -138);
    // Z vẽ lại đúng chỗ cũ: sát mép phải, ở dải trên cùng.
    final z = tester.getRect(find.byKey(const Key('pet-menu-z')));
    expect(z.topLeft, const Offset(168, 0));
    final menu = tester.getRect(find.byKey(const Key('pet-quick-menu')));
    expect(menu.top, greaterThanOrEqualTo(96));
    expect(find.byTooltip('Phát nhạc'), findsOneWidget);
  });

  testWidgets('giữ Z ở nửa dưới: menu bật lên ngay trên Z', (tester) async {
    final h = await _pump(tester, start: const OverlayPosition(-147, 300));
    await _hold(tester);

    expect(h.moves.last.x, -63);
    // Mép dưới cửa sổ trùng mép dưới của Z (300 + 48).
    expect(h.moves.last.y, 138);
    final z = tester.getRect(find.byKey(const Key('pet-menu-z')));
    expect(z.topLeft, const Offset(0, 324));
    final menu = tester.getRect(find.byKey(const Key('pet-quick-menu')));
    expect(menu.bottom, lessThanOrEqualTo(324));
  });

  test('menu không ra ngoài màn hình khi Z sát mép', () {
    final p = PetMenuPlacement.around(
      const OverlayPosition(147, 372),
      const OverlayPosition(390, 840),
      3,
      music: true,
    );
    expect(p.above, isTrue);
    expect(p.height, 348);
    expect(p.window.x, 63);
    expect(p.window.y, 246);
    final z = p.petCenter(const OverlayPosition(147, 372), p.window);
    expect(z, const Offset(216, 300));
  });

  testWidgets('menu chỉ hiện các nút đã chọn, theo thứ tự đã xếp', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      items: const [PetMenuItem.openApp, PetMenuItem.chat, PetMenuItem.music],
    );
    await _hold(tester);

    expect(find.text('Nói'), findsNothing);
    expect(find.text('Ra lệnh'), findsNothing);
    final app = tester.getCenter(find.byKey(const Key('pet-menu-app')));
    final chat = tester.getCenter(find.byKey(const Key('pet-menu-chat')));
    final row = tester.getRect(find.byKey(const Key('pet-menu-music')));
    expect(app.dx, lessThan(chat.dx));
    // Mục Nhạc xếp sau nên hàng nhạc nằm dưới hàng nút chính.
    expect(row.top, greaterThan(chat.dy));

    await tester.tap(find.byKey(const Key('pet-menu-random')));
    await tester.pumpAndSettle();
    expect(h.music, ['random']);

    await tester.tap(find.byKey(const Key('pet-menu-app')));
    await tester.pumpAndSettle();
    expect(h.appOpened, 1);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(h.resizes.last, [
      OverlayConstants.defaultWidth,
      OverlayConstants.defaultHeight,
      true,
    ]);
  });

  testWidgets('không mở nhạc thì ẩn hàng nhạc và thu gọn menu', (tester) async {
    final h = await _pump(tester);
    h.status = 'chưa có bài';
    await _hold(tester);
    expect(find.byKey(const Key('pet-menu-music')), findsNothing);
    expect(find.byKey(const Key('pet-menu-play')), findsNothing);
    // Hai hàng nút: 96 + 2 × 72 cộng chỗ của Z 96.
    expect(h.resizes.last, [OverlayConstants.petMenuWidth, 336, false]);
  });

  testWidgets('chỉ chọn Nhạc thì vẫn hiện hàng nhạc, xếp đầu thì ở trên', (
    tester,
  ) async {
    var h = await _pump(tester, items: const [PetMenuItem.music]);
    h.status = 'chưa có bài';
    await _hold(tester);
    expect(find.byKey(const Key('pet-menu-music')), findsOneWidget);
    expect(h.resizes.last, [OverlayConstants.petMenuWidth, 276, false]);
    await tester.tap(find.byKey(const Key('pet-menu-close')));
    await tester.pumpAndSettle();

    h = await _pump(tester, items: const [PetMenuItem.music, PetMenuItem.chat]);
    await _hold(tester);
    final row = tester.getRect(find.byKey(const Key('pet-menu-music')));
    final chat = tester.getCenter(find.byKey(const Key('pet-menu-chat')));
    expect(row.bottom, lessThan(chat.dy));
  });

  testWidgets('MoneyFlow mở MoneyFlow; năm nút chính thì xuống hàng thứ hai', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      items: const [
        PetMenuItem.chat,
        PetMenuItem.voice,
        PetMenuItem.desk,
        PetMenuItem.money,
        PetMenuItem.openApp,
        PetMenuItem.music,
      ],
    );
    await _hold(tester);
    // Hai hàng nút chính và hàng nhạc: 96 + 144 + 84 cộng chỗ của Z 96.
    expect(h.resizes.last, [OverlayConstants.petMenuWidth, 420, false]);
    final chat = tester.getCenter(find.byKey(const Key('pet-menu-chat')));
    final app = tester.getCenter(find.byKey(const Key('pet-menu-app')));
    expect(app.dy, greaterThan(chat.dy));

    await tester.tap(find.byKey(const Key('pet-menu-money')));
    await tester.pumpAndSettle();
    expect(h.moneyOpened, 1);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
  });

  testWidgets('Z def đóng menu và chỉ gọi openZDef một lần', (tester) async {
    final calls = <String>[];
    const channel = MethodChannel('petserve/app');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final h = await _pump(tester);
    await _hold(tester);
    expect(find.byTooltip('Mở game Z def'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pet-menu-zdef')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(calls, ['openZDef']);
    expect(h.appOpened, 0);
    expect(h.healthOpened, 0);
    expect(h.moneyOpened, 0);
  });

  for (final y in [-372.0, 372.0]) {
    for (final music in [true, false]) {
      testWidgets('menu mặc định sát mép y=$y, nhạc=$music', (tester) async {
        final h = await _pump(tester, start: OverlayPosition(147, y));
        if (!music) h.status = 'chưa có bài';
        final height = music ? 420.0 : 336.0;
        await tester.binding.setSurfaceSize(Size(264, height));
        await tester.pump();
        await _hold(tester);
        expect(h.resizes.last, [264, height, false]);
        expect(h.moves.last.y.abs() + height / 2, 420);
        final menu = tester.getRect(find.byKey(const Key('pet-quick-menu')));
        final z = tester.getRect(find.byKey(const Key('pet-menu-z')));
        expect(menu.overlaps(z), isFalse);
        expect(menu.top, greaterThanOrEqualTo(0));
        expect(menu.bottom, lessThanOrEqualTo(height));
        expect(menu.left, greaterThanOrEqualTo(0));
        expect(menu.right, lessThanOrEqualTo(264));
        expect(
          find.byKey(const Key('pet-menu-zdef')).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pet-menu-play')).hitTestable(),
          music ? findsOneWidget : findsNothing,
        );
      });
    }
  }

  testWidgets('mục Đạp xe đóng menu và mở màn Sức khỏe', (tester) async {
    final h = await _pump(
      tester,
      items: const [PetMenuItem.chat, PetMenuItem.ride],
    );
    await _hold(tester);
    await tester.tap(find.byKey(const Key('pet-menu-ride')));
    await tester.pumpAndSettle();
    expect(h.healthOpened, 1);
    expect(h.appOpened, 0);
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
  });

  testWidgets('chạm khoảng trống cạnh Z thì đóng menu', (tester) async {
    final h = await _pump(tester);
    await _hold(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pet-quick-menu')), findsNothing);
    expect(h.moves.last.x, 170);
    expect(h.moves.last.y, -300);
  });

  testWidgets('Trạng thái nhạc đến muộn không đổi nút của lần mở menu sau', (
    tester,
  ) async {
    final delayed = Completer<String?>();
    var reads = 0;
    final h = await _pump(
      tester,
      musicStatus: () async {
        if (++reads == 2) return delayed.future;
        return 'đang tạm dừng';
      },
    );
    await _hold(tester);
    final play = find.byKey(const Key('pet-menu-play'));
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(play).onPressed, isNull);
    await tester.tap(find.byKey(const Key('pet-menu-close')));
    await tester.pumpAndSettle();
    await _hold(tester);
    expect(tester.widget<IconButton>(play).onPressed, isNotNull);
    delayed.complete('đang phát');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Phát nhạc'), findsOneWidget);
    expect(find.byKey(const Key('pet-menu-note')), findsNothing);
    expect(h.music, ['play']);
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

  group('Ra lệnh ngay trên Z nổi', () {
    const alarm = MethodChannel('com.petserve/alarm');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<bool> turns;
    late List<String> spoken;
    late List<String?> answers;
    late int started, ended, dictated;
    Completer<String?>? delayed;
    Completer<bool>? reading;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      answers = ['Đếm ngược một phút'];
      turns = [];
      spoken = [];
      started = ended = dictated = 0;
      delayed = null;
      reading = null;
      messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
        switch (call.method) {
          case 'beginCommands':
            return 'menu-token';
          case 'commandReady':
            return true;
          case 'endCommands':
            ended++;
            return null;
          case 'listen':
            if (call.arguments['command'] == null) {
              dictated++;
              return 'Đếm ngược một phút';
            }
            expect(call.arguments['command'], 'menu-token');
            turns.add(call.arguments['followUp']);
            if (delayed != null) return delayed!.future;
            return answers.isEmpty ? null : answers.removeAt(0);
          case 'speak':
            spoken.add(call.arguments['text']);
            if (reading != null) return reading!.future;
            return true;
          default:
            return null;
        }
      });
      messenger.setMockMethodCallHandler(alarm, (call) async {
        if (call.method == 'startCountdown') started++;
        return null;
      });
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(VoiceInput.channel, null);
      messenger.setMockMethodCallHandler(alarm, null);
      SharedPreferences.setMockInitialValues({});
    });
    Future<void> command(WidgetTester tester) async {
      await _hold(tester);
      expect(turns, isEmpty);
      expect(dictated, 0);
      await tester.tap(find.byKey(const Key('pet-menu-command')));
      await tester.pumpAndSettle();
      expect(find.byType(MiniChatPanel), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    }

    testWidgets('chạy thẳng một lệnh, đọc kết quả rồi trả Z về chỗ cũ', (
      tester,
    ) async {
      final flags = <OverlayFlag>[];
      final h = await _pump(
        tester,
        flagUpdater: (flag) async => flags.add(flag),
      );
      await command(tester);
      expect(turns, [false]);
      expect(flags, [OverlayFlag.clickThrough, OverlayFlag.defaultFlag]);
      expect(started, 1);
      expect(spoken.single, contains('Đã bắt đầu'));
      expect(find.text(spoken.single), findsOneWidget);
      expect(ended, 1);
      await tester.pump(OverlayConstants.petMenuIdle);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pet-command-result')), findsNothing);
      expect(h.moves.last.x, 170);
      expect(h.moves.last.y, -300);
    });

    testWidgets('hội thoại, nhắc lại và dừng không cần mở Chat', (
      tester,
    ) async {
      await VoiceSettings.setMenuConversation(true);
      answers.addAll(['Nói lại', 'Dừng nghe']);
      await _pump(tester);
      await command(tester);
      expect(turns, [false, true, true]);
      expect(spoken[1], spoken[0]);
      expect(started, 1);
      expect(ended, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Nói luôn nhập chữ, Ra lệnh không ghi đè nháp dù chưa hiểu', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        VoiceSettings.key: 'conversation.tap',
      });
      await _pump(tester);
      await _hold(tester);
      await tester.tap(find.text('Nói'));
      await tester.pumpAndSettle();
      expect(dictated, 1);
      expect(turns, isEmpty);
      expect(started, 0);
      expect(find.text('Đếm ngược một phút'), findsOneWidget);
      await tester.tap(find.byTooltip('Thu gọn khung chat'));
      await tester.pumpAndSettle();
      dictated = 0;
      answers = ['Câu thử chưa biết'];
      await command(tester);
      expect(spoken.single, contains('chưa hiểu'));
      expect(started, 0);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      await _hold(tester);
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      expect(find.text('Đếm ngược một phút'), findsOneWidget);
      expect(find.textContaining('Câu thử chưa biết'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('không tự mở chat để duyệt thẻ nhắc việc', (tester) async {
      answers = ['Mai bốn giờ chiều nhắc anh gọi điện'];
      await _pump(tester);
      await command(tester);
      expect(spoken.single, contains('thẻ'));
      await tester.tap(find.text('Xem thẻ trong Chat'));
      await tester.pumpAndSettle();
      expect(find.byType(MiniChatPanel), findsOneWidget);
      expect(turns, [false]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('đóng khi đang đọc chặn mở mic tiếp', (tester) async {
      await VoiceSettings.setMenuConversation(true);
      reading = Completer<bool>();
      await _pump(tester);
      await command(tester);
      await tester.tap(find.byTooltip('Dừng phiên nói'));
      await tester.pumpAndSettle();
      reading!.complete(true);
      await tester.pumpAndSettle();
      expect(turns, [false]);
      expect(ended, 1);
      expect(find.byKey(const Key('pet-command-result')), findsNothing);
    });

    testWidgets('kết quả đến trễ sau khi đóng overlay không chạy lệnh', (
      tester,
    ) async {
      delayed = Completer<String?>();
      final flags = <OverlayFlag>[];
      await _pump(tester, flagUpdater: (flag) async => flags.add(flag));
      await command(tester);
      await tester.pump(OverlayConstants.petMenuIdle);
      expect(ended, 0);
      await tester.pumpWidget(const SizedBox());
      delayed!.complete('Đếm ngược một phút');
      await tester.pumpAndSettle();
      expect(started, 0);
      expect(ended, 1);
      expect(flags.last, OverlayFlag.defaultFlag);
    });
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

  group('Menu giữ Z trong Cài đặt', () {
    test(
      'mặc định có Chat, Nói, Ra lệnh, Máy tính, MoneyFlow, Z def và Nhạc',
      () {
        final setup = PetMenuSetup.decode(null);
        expect(setup.items, PetMenuSetup.defaultShown);
        expect(setup.isStandard, isTrue);
      },
    );

    test('Z def sau MoneyFlow, thêm cuối cấu hình cũ và nhớ khi tắt', () async {
      expect(PetMenuSetup.decode(null).items.map((item) => item.id), [
        'chat',
        'voice',
        'command',
        'desk',
        'money',
        'zdef',
        'music',
      ]);
      final old = PetMenuSetup.decode('chat,voice,-app');
      expect(
        old.encode(),
        'chat,voice,command,-app,-desk,money,-music,-ride,zdef',
      );
      SharedPreferences.setMockInitialValues({});
      const store = PetMenuStore();
      final off = old.toggle(PetMenuItem.zDef, false)!;
      await store.save(off);
      final restored = await store.load(reload: true);
      expect(
        restored.encode(),
        'chat,voice,command,-app,-desk,money,-music,-ride,-zdef',
      );
      expect(restored.items, [
        PetMenuItem.chat,
        PetMenuItem.voice,
        PetMenuItem.command,
        PetMenuItem.money,
      ]);
    });

    test('bốn nút nhạc của bản trước gộp thành mục Nhạc', () {
      // Cấu hình bản trước chưa có MoneyFlow: thêm vào cuối, bật sẵn.
      final old = PetMenuSetup.decode(
        'chat,voice,desk,previous,play,next,-random,-app',
      );
      expect(old.items, [
        PetMenuItem.chat,
        PetMenuItem.voice,
        PetMenuItem.command,
        PetMenuItem.desk,
        PetMenuItem.music,
        PetMenuItem.money,
        PetMenuItem.zDef,
      ]);
      final off = PetMenuSetup.decode('chat,-previous,-play,-next,-random');
      expect(off.items, [
        PetMenuItem.chat,
        PetMenuItem.command,
        PetMenuItem.money,
        PetMenuItem.zDef,
      ]);
      final first = PetMenuSetup.decode('random,chat,-play,-money');
      expect(first.items, [
        PetMenuItem.music,
        PetMenuItem.chat,
        PetMenuItem.command,
        PetMenuItem.zDef,
      ]);
      expect(first.order.length, PetMenuItem.values.length);
    });

    test('nhạc chỉ hiện khi đang phát hoặc tạm dừng', () {
      expect(isMusicOpen('đang phát'), isTrue);
      expect(isMusicOpen('đang tạm dừng'), isTrue);
      expect(isMusicOpen('chưa có bài'), isFalse);
      expect(isMusicOpen(null), isFalse);
      expect(visibleMenuItems(PetMenuSetup.defaultShown, false), [
        PetMenuItem.chat,
        PetMenuItem.voice,
        PetMenuItem.command,
        PetMenuItem.desk,
        PetMenuItem.money,
        PetMenuItem.zDef,
      ]);
      expect(visibleMenuItems(const [PetMenuItem.music], false), [
        PetMenuItem.music,
      ]);
    });

    test('mục Đạp xe mới tắt sẵn và giữ nguyên thứ tự đã xếp', () {
      expect(PetMenuSetup.standard.shown, isNot(contains(PetMenuItem.ride)));
      final old = PetMenuSetup.decode('app,chat,-voice,desk,money,-music');
      expect(old.items, [
        PetMenuItem.openApp,
        PetMenuItem.chat,
        PetMenuItem.command,
        PetMenuItem.desk,
        PetMenuItem.money,
        PetMenuItem.zDef,
      ]);
      expect(old.order.sublist(7), [PetMenuItem.ride, PetMenuItem.zDef]);
    });

    test('menu cũ thêm Ra lệnh cạnh Nói và nhớ khi tắt riêng', () {
      final old = PetMenuSetup.decode(
        'money,voice,chat,-desk,-zdef,-app,-ride,-music',
      );
      expect(old.items, [
        PetMenuItem.money,
        PetMenuItem.voice,
        PetMenuItem.command,
        PetMenuItem.chat,
      ]);
      final hidden = old.toggle(PetMenuItem.command, false)!;
      expect(PetMenuSetup.decode(hidden.encode()).items, [
        PetMenuItem.money,
        PetMenuItem.voice,
        PetMenuItem.chat,
      ]);
    });

    test('giữ tùy chọn hội thoại cũ khi đổi chế độ mic trong Chat', () async {
      SharedPreferences.setMockInitialValues({
        VoiceSettings.key: 'conversation.tap',
      });
      expect(await VoiceSettings.menuConversation(), isTrue);
      await const VoiceSettings().save();
      expect(await VoiceSettings.menuConversation(), isTrue);
      await VoiceSettings.setMenuConversation(false);
      await const VoiceSettings(VoiceMode.conversation).save();
      expect(await VoiceSettings.menuConversation(), isFalse);
    });

    test('phải giữ ít nhất một mục, lưu và đọc lại thứ tự', () {
      var one = PetMenuSetup(PetMenuSetup.standard.order, {PetMenuItem.chat});
      expect(one.toggle(PetMenuItem.chat, false), isNull);
      one = one.move(0, PetMenuItem.values.length - 1);
      expect(one.order.last, PetMenuItem.chat);

      final setup = PetMenuSetup.standard
          .toggle(PetMenuItem.desk, false)!
          .toggle(PetMenuItem.openApp, true)!
          .move(PetMenuSetup.standard.order.indexOf(PetMenuItem.openApp), 0);
      final restored = PetMenuSetup.decode('${setup.encode()},lạ');
      expect(restored.order, setup.order);
      expect(restored.items, [
        PetMenuItem.openApp,
        PetMenuItem.chat,
        PetMenuItem.voice,
        PetMenuItem.command,
        PetMenuItem.money,
        PetMenuItem.zDef,
        PetMenuItem.music,
      ]);
      expect(
        PetMenuSetup.decode('-chat,-voice,-desk,-money,-zdef,-music')
            .isStandard,
        isTrue,
      );
    });

    testWidgets('cài đặt cho biết vì sao mở màn nghe của Google', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
        calls.add(call.method);
        return call.method == 'route' ? 'Google Speech Services: lỗi 13' : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(VoiceInput.channel, null),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PetMenuSettings())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menu giữ Z'));
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('pet-menu-voice-route'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(find.textContaining('lỗi 13'), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(calls, ['route', 'forgetRoute']);
      expect(row, findsNothing);
    });

    testWidgets('trang cài đặt bật tắt mục và về mặc định', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PetMenuSettings())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đang bật 7/9 mục'), findsOneWidget);
      await tester.tap(find.text('Menu giữ Z'));
      await tester.pumpAndSettle();
      expect(find.text('Nhạc (hiện khi đang mở nhạc)'), findsOneWidget);

      await tester.ensureVisible(find.text('Máy tính'));
      await tester.tap(find.text('Máy tính'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mở app PetServe Z'));
      await tester.tap(find.text('Mở app PetServe Z'));
      await tester.pumpAndSettle();
      var saved = await const PetMenuStore().load();
      expect(saved.items, contains(PetMenuItem.openApp));
      expect(saved.items, isNot(contains(PetMenuItem.desk)));

      final follow = find.byKey(const Key('pet-menu-follow-up'));
      await tester.ensureVisible(follow);
      await tester.pumpAndSettle();
      await tester.tap(follow);
      await tester.pumpAndSettle();
      expect(await VoiceSettings.menuConversation(), isTrue);
      await tester.ensureVisible(find.byKey(const Key('pet-menu-reset')));
      await tester.tap(find.byKey(const Key('pet-menu-reset')));
      await tester.pumpAndSettle();
      saved = await const PetMenuStore().load();
      expect(saved.isStandard, isTrue);
      expect(await VoiceSettings.menuConversation(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(PetMenuStore.key), isFalse);
    });
  });
}
