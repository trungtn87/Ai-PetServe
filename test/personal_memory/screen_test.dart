import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/personal_memory/note_store.dart';
import 'package:petserve/features/personal_memory/personal_memory_screen.dart';
import 'package:petserve/features/share_capture/memory_share_host.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  late NoteStore store;
  late GlobalKey<NavigatorState> nav;
  late List<MethodCall> calls;
  late MemoryShareHost host;
  Map<String, Object?>? ticket;
  String ocr = '';
  int confidence = 95;
  bool revoked = false;
  const channel = MemoryShareHost.channel;
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;

  setUp(() {
    nav = GlobalKey<NavigatorState>();
    calls = [];
    store = NoteStore(
      path: inMemoryDatabasePath,
      now: () => DateTime(2026, 10, 20),
    );
    host = MemoryShareHost(nav, store: store);
    ticket = null;
    revoked = false;
    ocr = '';
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'take':
          final taken = ticket;
          ticket = null;
          return taken;
        case 'preview':
          if (revoked) throw PlatformException(code: 'IMAGE');
          return {
            'bytes': base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAFUlEQVQI12P8//8/AzbAxIADDE4JAFbUAw1h62h+AAAAAElFTkSuQmCC',
            ),
            'width': 8,
            'height': 8,
          };
        case 'recognize':
          return {'text': ocr, 'confidence': confidence};
        case 'close':
        case 'desk':
          return null;
        default:
          fail('Unexpected action');
      }
    });
  });
  tearDown(() {
    host.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  void testScreen(String description, WidgetTesterCallback run) {
    testWidgets(description, (t) async {
      try {
        await run(t);
      } finally {
        // Close the FFI handle in the same fake-async zone that opened it.
        await t.pumpWidget(const SizedBox.shrink());
        await store.close();
      }
    });
  }

  Future<void> start(WidgetTester t, {Widget? home, GlobalKey? capture}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 860);
    addTearDown(t.view.reset);
    host.attach();
    await t.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          navigatorKey: nav,
          home: home ?? const Scaffold(body: Text('Trang chính')),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> signal(WidgetTester t, String method, [String? id]) async {
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, id)),
      (_) {},
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final target = find.text(text);
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  testScreen('draft, cancel, double save, find, edit, confirm delete', (
    t,
  ) async {
    await start(t);
    void push(PersonalMemoryScreen screen) {
      unawaited(
        nav.currentState!.push<void>(MaterialPageRoute(builder: (_) => screen)),
      );
    }

    final draft = PersonalMemoryScreen(
      draft: 'giấy tờ ở ngăn kéo',
      store: store,
    );
    push(draft);
    await t.pumpAndSettle();
    expect(find.text('giấy tờ ở ngăn kéo'), findsOneWidget);
    await tap(t, 'Hủy');
    expect(await store.search(''), isEmpty);
    push(draft);
    await t.pumpAndSettle();
    await t.tap(find.text('Lưu trên máy'));
    await t.tap(find.text('Lưu trên máy'));
    await t.pumpAndSettle();
    expect((await store.search('')).single.source, NoteSource.chat);
    push(PersonalMemoryScreen(query: 'giay to', store: store));
    await t.pumpAndSettle();
    await tap(t, 'giấy tờ ở ngăn kéo');
    await t.enterText(find.byType(TextField).first, 'Hồ sơ');
    await tap(t, 'Lưu trên máy');
    await tap(t, 'Hồ sơ');
    await t.tap(find.byTooltip('Xóa ghi chú'));
    await t.pumpAndSettle();
    await tap(t, 'Giữ lại');
    expect((await store.search('')).single.revision, 2);
    await t.tap(find.byTooltip('Xóa ghi chú'));
    await t.pumpAndSettle();
    await tap(t, 'Xóa');
    expect(find.text('Hồ sơ'), findsNothing);
    expect(await store.search(''), isEmpty);
  });

  testScreen(
    'warm receive, duplicate available, alarm closes nested duplicate dialog',
    (t) async {
      await start(t);
      const text = 'https://youtu.be/sample';
      ticket = {'id': 't1', 'text': text, 'desk': true};
      await signal(t, 'available');
      await signal(t, 'available');
      expect(find.text('Chia sẻ vào Z'), findsOneWidget);
      expect(find.text('Gửi bản gốc đến Z Desk'), findsOneWidget);
      await tap(t, 'Lưu ghi chú');
      expect(await store.search(''), isEmpty);
      await tap(t, 'Lưu trên máy');
      final saved = (await store.search('')).single;
      expect(saved.source, NoteSource.share);
      expect(saved.fields.kind, NoteKind.link);
      expect(calls.where((c) => c.method == 'close'), hasLength(1));
      ticket = {'id': 't2', 'text': text, 'desk': true};
      await signal(t, 'available');
      await tap(t, 'Lưu ghi chú');
      await tap(t, 'Lưu trên máy');
      expect(find.text('Nội dung đã có trong sổ'), findsOneWidget);
      await signal(t, 'interrupt', 't2');
      expect(find.text('Nội dung đã có trong sổ'), findsNothing);
      expect(find.text('Trang chính'), findsOneWidget);
      expect((await store.search('')).single.revision, 1);
      expect(calls.where((c) => c.method == 'desk'), isEmpty);
    },
  );

  testScreen(
    'cold receive, revoke access, manual fallback, explicit Desk only',
    (t) async {
      revoked = true;
      ticket = {'id': 'p1', 'desk': true};
      await start(t);
      await tap(t, 'Đọc chữ từ ảnh');
      expect(find.textContaining('Không đọc được ảnh'), findsOneWidget);
      await tap(t, 'Nhập tay');
      await tap(t, 'Hủy');
      expect(await store.search(''), isEmpty);
      expect(calls.where((c) => c.method == 'desk'), isEmpty);
      ticket = {'id': 'p2', 'desk': true};
      await signal(t, 'available');
      await tap(t, 'Gửi bản gốc đến Z Desk');
      expect(calls.where((c) => c.method == 'desk').single.arguments, {
        'id': 'p2',
      });
    },
  );

  testScreen(
    'select region, retry unclear result, cancel and store only edited text',
    (t) async {
      ticket = {'id': 'i1', 'desk': true};
      await start(t);
      await tap(t, 'Đọc chữ từ ảnh');
      final image = find.byType(Image);
      final origin = t.getTopLeft(image);
      final size = t.getSize(image);
      await t.dragFrom(
        origin + Offset(size.width * .1, size.height * .3),
        Offset(size.width * .8, size.height * .6),
      );
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(860, 390);
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(390, 860);
      await t.pumpAndSettle();
      await tap(t, 'Đọc vùng đã chọn');
      expect(find.textContaining('Chưa đọc được chữ'), findsOneWidget);
      final call = calls.singleWhere((c) => c.method == 'recognize');
      expect((call.arguments['rect'] as List)[1], closeTo(.3, .01));
      ocr =
          'CỬA HÀNG MẪU\nNgày 20/10/2026\nTổng tiền 125.000 đ\nGửi đến Z Desk';
      await tap(t, 'Đọc vùng đã chọn');
      expect(find.textContaining('Tổng 125.000 ₫'), findsOneWidget);
      await tap(t, 'Chọn vùng khác');
      confidence = 30;
      await tap(t, 'Đọc vùng đã chọn');
      expect(find.textContaining('Ảnh khó đọc'), findsOneWidget);
      expect(find.textContaining('Tổng 125.000 ₫'), findsNothing);
      confidence = 95;
      await tap(t, 'Hủy');
      expect(await store.search(''), isEmpty);
      ticket = {'id': 'i2', 'desk': true};
      await signal(t, 'available');
      await tap(t, 'Đọc chữ từ ảnh');
      await tap(t, 'Chọn cả ảnh');
      await tap(t, 'Đọc vùng đã chọn');
      await tap(t, 'Sửa trước khi lưu');
      await t.enterText(find.byType(TextField).at(1), 'Chỉ giữ 125.000 đ');
      await tap(t, 'Lưu trên máy');
      final saved = (await store.search('')).single;
      expect(saved.fields.body, 'Chỉ giữ 125.000 đ');
      expect(saved.fields.day, '2026-10-20');
      expect(saved.source, NoteSource.image);
      expect(await store.search('Gửi đến Z Desk'), isEmpty);
      expect(calls.where((c) => c.method == 'desk'), isEmpty);
    },
  );

  final out = Platform.environment['Z_NOTES_PREVIEW'];
  if (out != null) {
    testScreen('synthetic phone preview', (t) async {
      await t.runAsync(() async {
        Future<ByteData> load(String path) async =>
            ByteData.sublistView(await File(path).readAsBytes());
        await (FontLoader('BeVietnamPro')
              ..addFont(load('assets/fonts/BeVietnamPro-Regular.ttf'))
              ..addFont(load('assets/fonts/BeVietnamPro-SemiBold.ttf'))
              ..addFont(load('assets/fonts/BeVietnamPro-Bold.ttf')))
            .load();
        await (FontLoader('MaterialIcons')..addFont(
              load('build/unit_test_assets/fonts/MaterialIcons-Regular.otf'),
            ))
            .load();
      });
      for (final (id, fields) in [
        (
          '1',
          const NoteFields(
            title: 'Thay dầu xe máy',
            body: 'Đã thay dầu xe ở 15.000 km',
            odometer: 15000,
            kind: NoteKind.maintenance,
          ),
        ),
        (
          '2',
          const NoteFields(
            title: 'Giấy tờ xe',
            body: 'Trong túi xanh ở ngăn kéo bàn làm việc.',
            kind: NoteKind.place,
          ),
        ),
        (
          '3',
          const NoteFields(
            title: 'Máy lọc nước',
            body: 'Giữ hóa đơn cùng phiếu bảo hành.',
            expiry: '2027-06-12',
            kind: NoteKind.warranty,
          ),
        ),
        (
          '4',
          const NoteFields(
            title: 'CỬA HÀNG MẪU',
            body: 'Tổng tiền 125.000 đ',
            day: '2026-10-20',
          ),
        ),
      ]) {
        await store.save(
          fields,
          id: id,
          source: id == '4' ? NoteSource.image : NoteSource.typed,
        );
      }
      final capture = GlobalKey();
      await start(
        t,
        home: PersonalMemoryScreen(store: store),
        capture: capture,
      );
      Future<void> save(String name) async {
        await t.runAsync(() async {
          final img =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/$name.png').writeAsBytes(png!.buffer.asUint8List());
          img.dispose();
        });
      }

      await save('notes');
      await tap(t, 'Thay dầu xe máy');
      await save('edit');
      await tap(t, 'Hủy');
      ticket = {'id': 'preview', 'desk': true};
      ocr = 'CỬA HÀNG MẪU\nNgày 20/10/2026\nTổng tiền 125.000 đ';
      await signal(t, 'available');
      await tap(t, 'Đọc chữ từ ảnh');
      await tap(t, 'Chọn cả ảnh');
      await tap(t, 'Đọc vùng đã chọn');
      await save('review');
      await tap(t, 'Hủy');
    });
  }
}
