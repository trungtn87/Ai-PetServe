import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/renderer/placeholder_pet_renderer.dart';
import 'package:petserve/features/pet_overlay/widgets/mini_chat_panel.dart';
import 'package:petserve/features/shared_memory/controller.dart';
import 'package:petserve/features/shared_memory/model.dart';
import 'package:petserve/features/shared_memory/screen.dart';
import 'package:petserve/features/shared_memory/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../health_chat_test.dart' show capture, prepare;

/// Kho trong bộ nhớ, để bài thử giao diện không chờ tệp thật.
class _Store extends SharedMemoryStore {
  MemoryBook book = const MemoryBook();
  bool broken = false;
  @override
  Future<MemoryBook> read() async =>
      broken ? throw const SharedMemoryIssue('Kho hỏng.') : book;
  @override
  Future<MemoryBook> update(MemoryBook Function(MemoryBook) run) async =>
      book = run(await read());
  @override
  Future<String?> lease() async => 'x';
  @override
  Future<bool> renew(String owner) async => true;
  @override
  Future<void> release(String owner) async {}
}

void main() {
  late _Store store;
  late SharedMemory memory;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = _Store();
    memory = SharedMemory(store: store, debounce: Duration.zero);
    SharedMemory.instance = memory;
  });
  tearDown(() {
    memory.dispose();
    SharedMemory.instance = null;
  });

  Future<void> show(
    WidgetTester tester,
    Widget home, {
    bool dark = false,
    double scale = 1,
  }) async {
    await prepare(tester, scale: scale);
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<InMemoryChatRepository> chat(
    WidgetTester tester, {
    bool overlay = false,
  }) async {
    final repo = InMemoryChatRepository();
    await show(
      tester,
      Scaffold(
        body: MiniChatPanel(
          aiBrain: const DisabledAiBrain(),
          memoryRepository: repo,
          onClose: () {},
          onOpenApp: overlay ? () async => true : null,
          petRendererBuilder: (_) => const PlaceholderPetRenderer(),
        ),
      ),
    );
    return repo;
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
  }

  for (final overlay in [false, true]) {
    testWidgets(
      'N1 N9: nhớ, đổi nhóm, hoàn tác, hỏi, quên trong Chat (Z nổi: $overlay)',
      (tester) async {
        final repo = await chat(tester, overlay: overlay);
        await send(tester, 'Nhớ giúp mình: báo cáo tuần viết dưới 80 từ');
        expect(
          find.text('Đã nhớ · Cách làm: báo cáo tuần viết dưới 80 từ'),
          findsOneWidget,
        );
        expect(store.book.items.single.by, MemorySide.phone);
        expect(
          find.text('Mở Điều Z nhớ'),
          overlay ? findsNothing : findsOneWidget,
        );
        await capture(tester, 'chat-nho-$overlay');
        await tester.tap(find.widgetWithText(ChoiceChip, 'Dự án'));
        await tester.pumpAndSettle();
        expect(store.book.items.single.kind, MemoryKind.project);
        await tester.tap(find.byKey(const Key('memory-undo')));
        await tester.pumpAndSettle();
        expect(memory.items, isEmpty);
        expect(find.byKey(const Key('memory-reply')), findsNothing);

        await send(tester, 'Ghi nhớ 22Mau dùng Flutter');
        await send(tester, 'z nho gi ve 22mau?');
        expect(find.text('Z nhớ về “22mau”'), findsOneWidget);
        expect(find.text('22Mau dùng Flutter'), findsOneWidget);
        await send(tester, 'Quên chuyện 22Mau');
        await tester.tap(find.widgetWithText(TextButton, 'Quên'));
        await tester.pumpAndSettle();
        expect(memory.items, isEmpty);
        await tester.tap(find.widgetWithText(TextButton, 'Lấy lại'));
        await tester.pumpAndSettle();
        expect(memory.items, hasLength(1));
        // Lệnh bộ nhớ không vào lịch sử chat nên không lên nhật ký Drive.
        expect((await repo.readConversation()).messages, isEmpty);
      },
    );
  }

  testWidgets('N6 N7: bí mật, khoản tiền, số đo sức khỏe không được lưu', (
    tester,
  ) async {
    await chat(tester);
    for (final (text, why) in [
      ('Nhớ giúp mình: mật khẩu wifi là hoa-sen-88', 'mật khẩu'),
      ('Ghi nhớ hôm nay chi 50k cà phê', 'MoneyFlow'),
      ('Nhớ giúp mình: cân nặng 70 kg', 'Sức khỏe'),
      ('Nhớ giúp mình:', 'Viết điều cần nhớ'),
    ]) {
      await send(tester, text);
      expect(find.textContaining(why), findsWidgets, reason: text);
      expect(store.book.items, isEmpty, reason: text);
    }
    store.broken = true;
    await send(tester, 'Ghi nhớ thử kho hỏng');
    expect(find.text('Kho hỏng.'), findsOneWidget);
  });

  testWidgets('màn Điều Z nhớ: thêm, tìm, ghim, sửa, chọn bản, quên', (
    tester,
  ) async {
    await memory.add('Báo cáo tuần viết dưới 80 từ', kind: MemoryKind.how);
    await memory.add('Đang chờ thử bản mới', kind: MemoryKind.now);
    store.book = store.book.copyWith(
      items: [
        for (final i in store.book.items)
          i.kind == MemoryKind.how
              ? i.copyWith(alt: ['Báo cáo tuần viết dưới 60 từ'], pin: true)
              : i,
      ],
    );
    await show(tester, SharedMemoryScreen(memory: memory));
    expect(find.textContaining('Có 2 bản'), findsOneWidget);
    expect(find.textContaining('hết hạn'), findsOneWidget);
    await capture(tester, 'dieu-z-nho');
    await tester.tap(find.text('Báo cáo tuần viết dưới 80 từ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Dùng').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Có 2 bản'), findsNothing);
    expect(find.text('Báo cáo tuần viết dưới 60 từ'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('memory-search')), 'bao cao');
    await tester.pumpAndSettle();
    expect(find.text('Đang chờ thử bản mới'), findsNothing);
    await tester.tap(find.byTooltip('Xóa chữ tìm'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Đang làm'));
    await tester.pumpAndSettle();
    expect(find.text('Báo cáo tuần viết dưới 60 từ'), findsNothing);

    await tester.tap(find.byKey(const Key('memory-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('memory-text')), 'OTP 123456');
    await tester.tap(find.byKey(const Key('memory-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('nên Z không lưu'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('memory-text')),
      'Đang sửa màn ví',
    );
    await tester.tap(find.byKey(const Key('memory-save')));
    await tester.pumpAndSettle();
    expect(memory.items.where((i) => i.kind == MemoryKind.now), hasLength(2));

    await tester.tap(find.byTooltip('Tùy chọn').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quên'));
    await tester.pumpAndSettle();
    expect(memory.items, hasLength(2));
    expect(find.text('Đã quên trong 7 ngày (1)'), findsOneWidget);
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(memory.items, hasLength(3));
  });

  testWidgets('N10: xem lại ghi nhớ cũ một lần, chỉ lưu điều được chọn', (
    tester,
  ) async {
    const old =
        '- Dự án Mẫu A dùng Flutter\n- Dự án Mẫu B đã dừng\n- Mật khẩu wifi là hoa-sen-88';
    await show(tester, SharedMemoryScreen(memory: memory, legacy: old));
    expect(find.text('Xem lại ghi nhớ cũ'), findsOneWidget);
    expect(find.textContaining('hoa-sen'), findsNothing);
    expect(find.textContaining('Đã bỏ 1 điều'), findsOneWidget);
    await capture(tester, 'xem-lai');
    await tester.tap(find.text('Dự án Mẫu B đã dừng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu 1 điều'));
    await tester.pumpAndSettle();
    expect(
      [for (final i in memory.items) i.text],
      ['Dự án Mẫu A dùng Flutter'],
    );
    await show(tester, const SizedBox());
    await show(tester, SharedMemoryScreen(memory: memory, legacy: old));
    expect(find.text('Xem lại ghi nhớ cũ'), findsNothing);
  });

  testWidgets('chữ to 200% và nền tối không tràn', (tester) async {
    await memory.add('Báo cáo tuần viết dưới 80 từ');
    await show(
      tester,
      SharedMemoryScreen(memory: memory),
      dark: true,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Báo cáo tuần viết dưới 80 từ'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Báo cáo tuần viết dưới 80 từ'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await capture(tester, 'sua-200');
  });
}
