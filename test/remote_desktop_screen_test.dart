import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_screen.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';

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
}
