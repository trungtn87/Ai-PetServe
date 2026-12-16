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
