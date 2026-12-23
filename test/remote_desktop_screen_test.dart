import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/file_transfers.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_screen.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';

class _BrokenStore extends InMemoryRemoteDesktopStore {
  @override
  Future<RemoteDesktopState> load() async => throw StateError('khóa hỏng');
}

RemoteDesktopState _paired() => RemoteDesktopState.fresh()
  ..desk = const PairedPeer(name: 'May nha', host: '127.0.0.1', port: 9, peerKey: 'x');

void main() {
  testWidgets('chưa ghép thì mời quét mã máy tính', (tester) async {
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore())));
    await tester.pumpAndSettle();
    expect(find.text('Quét mã máy tính'), findsOneWidget);
    expect(find.text('Chưa ghép trạm ở nhà'), findsOneWidget);
  });

  testWidgets('quét xong cần xác nhận tên và IP Tailscale, bấm Thôi giữ nguyên ghép cặp', (tester) async {
    final store = InMemoryRemoteDesktopStore();
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: store)));
    await tester.pumpAndSettle();
    for (final desk in [true, false]) {
      final scan = find.text(desk ? 'Quét mã máy tính' : 'Quét mã');
      await tester.ensureVisible(scan);
      await tester.tap(scan);
      tester.state<NavigatorState>(find.byType(Navigator)).pop(PairingCode(
        kind: desk ? PairingCode.deskKind : PairingCode.stationKind,
        name: 'Máy thử', host: '100.64.0.5', port: 47231, token: 'test', peerKey: 'key',
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Máy thử'), findsOneWidget);
      expect(find.textContaining('100.64.0.5'), findsOneWidget);
      expect(find.text('Ghép cặp'), findsOneWidget);
      await tester.tap(find.text('Thôi'));
      await tester.pumpAndSettle();
      expect(find.text('Ghép cặp'), findsNothing);
      expect((await store.load()).desk, isNull);
      expect((await store.load()).station, isNull);
    }
  });

  testWidgets('tắt máy phải qua hộp xác nhận', (tester) async {
    final state = RemoteDesktopState.fresh()
      ..desk = const PairedPeer(name: 'May nha', host: '127.0.0.1', port: 9, peerKey: 'x');
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore(state))));
    await tester.pumpAndSettle();
    expect(find.text('May nha'), findsOneWidget);
    await tester.tap(find.text('Tắt máy'));
    await tester.pumpAndSettle();
    expect(find.text('Tắt May nha?'), findsOneWidget);
    await tester.tap(find.text('Thôi'));
    await tester.pumpAndSettle();
    expect(find.text('Tắt May nha?'), findsNothing);
  });

  testWidgets('thẻ máy tính hiện ID UltraViewer lần trước, không có mật khẩu', (tester) async {
    final state = RemoteDesktopState.fresh()
      ..desk = const PairedPeer(name: 'May nha', host: '127.0.0.1', port: 9, peerKey: 'x')
      ..rememberRemoteId('ultraviewer', '123 456 789', DateTime(2026, 1, 2, 8, 30).millisecondsSinceEpoch);
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore(state))));
    await tester.pumpAndSettle();
    expect(find.textContaining('UltraViewer lần trước: 123 456 789'), findsOneWidget);
    expect(find.byTooltip('Chép ID'), findsOneWidget);
  });

  testWidgets('máy từng làm trạm chuyển về điện thoại chính và chỉ sang Z mini', (tester) async {
    final store = InMemoryRemoteDesktopStore(RemoteDesktopState.fresh()..role = RemoteRole.station);
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('Trạm ở nhà đã chuyển sang app Z mini'), findsOneWidget);
    expect(find.text('Quét mã máy tính'), findsOneWidget);
    expect(find.text('Bật trạm'), findsNothing);
    expect((await store.load()).role, RemoteRole.main);
  });

  testWidgets('không còn nút chọn chế độ trạm', (tester) async {
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore())));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<RemoteRole>), findsNothing);
    expect(find.text('Trạm ở nhà đã chuyển sang app Z mini'), findsNothing);
  });

  for (final (name, store) in [
    ('chưa ghép máy tính', InMemoryRemoteDesktopStore()),
    ('đã ghép máy tính', InMemoryRemoteDesktopStore(_paired())),
    ('không đọc được kho khóa', _BrokenStore()),
  ]) {
    testWidgets('thẻ Chuyển tệp mở được khi $name', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DeskTransfers.native, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(DeskTransfers.native, null));
      await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: store)));
      await tester.pumpAndSettle();
      if (store is _BrokenStore) {
        expect(find.textContaining('Không đọc được kho khóa'), findsOneWidget);
      }
      final card = find.byKey(const Key('desk-files'));
      expect(find.descendant(of: card, matching: find.text('Gửi, nhận tệp và tải nhạc')), findsOneWidget);
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Chọn tệp gửi tới PC'), findsOneWidget);
    });
  }

  testWidgets('thẻ Chuyển tệp nằm dưới thẻ máy tính và đếm việc còn lại', (tester) async {
    final transfers = DeskTransfers.instance;
    final oldKey = transfers.peerKey;
    addTearDown(() {
      transfers.items.clear();
      transfers.peerKey = oldKey;
    });
    await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore(_paired()))));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('desk-files'));
    expect(tester.getTopLeft(card).dy, greaterThan(tester.getTopLeft(find.text('Tắt máy')).dy));
    expect(tester.getTopLeft(card).dy, lessThan(tester.getTopLeft(find.text('Chưa ghép trạm ở nhà')).dy));

    transfers.peerKey = 'x';
    transfers.items.addAll({
      'a': {'id': 'a', 'peer': 'x', 'name': 'a.bin', 'state': 'receive'},
      'b': {'id': 'b', 'peer': 'x', 'name': 'b.bin', 'state': 'request'},
      'c': {'id': 'c', 'peer': 'x', 'name': 'c.bin', 'state': 'done'},
    });
    transfers.notifyListeners();
    await tester.pump();
    expect(find.text('Còn 2 việc'), findsOneWidget);
  });

  testWidgets(
    'ngoài Android không có thẻ Chuyển tệp',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: RemoteDesktopScreen(store: InMemoryRemoteDesktopStore())));
      await tester.pumpAndSettle();
      expect(find.text('Quét mã máy tính'), findsOneWidget);
      expect(find.byKey(const Key('desk-files')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
