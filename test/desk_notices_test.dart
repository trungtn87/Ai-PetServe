import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/remote_desktop/desk_notices.dart';
import 'package:petserve/features/remote_desktop/notices_screen.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 21, 10);
  late Directory dir;
  late List<String> calls;
  late List<DeskNotice> shown;
  late Map<String, Object?> lastListParams;
  late List<Map<String, Object?>> served;
  late bool ackFails;

  Map<String, Object?> row(String id, {String title = 'FPT chạm 92.000', String body = 'ok', String muc = 'thuong', int? at}) => <String, Object?>{
        'id': id,
        'nguon': 'z-stock',
        'muc': muc,
        'tieuDe': title,
        'noiDung': body,
        'luc': at ?? now.millisecondsSinceEpoch,
        'hienLuc': at ?? now.millisecondsSinceEpoch,
        'soLan': 1,
      };

  DeskNotices make({bool paired = true, RemoteRole role = RemoteRole.main}) {
    final state = RemoteDesktopState.fresh()..role = role;
    if (paired) {
      state.desk = const PairedPeer(name: 'PC', host: '127.0.0.1', port: 1, peerKey: 'fixture');
    }
    return DeskNotices.forTesting(
      store: InMemoryRemoteDesktopStore(state),
      testRoot: dir,
      now: () => now,
      show: (n, {summary}) async => shown.add(n),
      command: (action, params) async {
        calls.add(action);
        if (action == 'notice.list') {
          lastListParams = params;
          return <String, dynamic>{'now': now.millisecondsSinceEpoch, 'notices': served};
        }
        if (ackFails) throw StateError('mất mạng');
        return <String, dynamic>{'acked': (params['ids']! as List).length};
      },
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notices');
    calls = <String>[];
    shown = <DeskNotice>[];
    served = <Map<String, Object?>>[];
    ackFails = false;
    lastListParams = <String, Object?>{};
  });
  tearDown(() => dir.delete(recursive: true));

  test('lấy tin mới, lưu trên máy, hiện thông báo rồi báo đã nhận', () async {
    served = <Map<String, Object?>>[row('n_1'), row('n_2', title: 'HPG dưới 25.000', muc: 'gap')];
    final notices = make();
    expect(await notices.fetch(), 2);
    expect(calls, <String>['notice.list', 'notice.ack']);
    expect(shown.map((n) => n.title), <String>['FPT chạm 92.000', 'HPG dưới 25.000']);
    expect(shown.last.urgent, isTrue);
    final saved = jsonDecode(await File('${dir.path}/desk-notices.json').readAsString()) as Map;
    expect((saved['notices'] as List).length, 2);
    expect(notices.items.length, 2);
  });

  test('tin lặp mã không hiện lại, kể cả khi báo đã nhận lần trước thất bại', () async {
    served = <Map<String, Object?>>[row('n_1')];
    ackFails = true;
    final notices = make();
    expect(await notices.fetch(), 1);
    expect(await notices.fetch(), 0);
    expect(shown.length, 1);
    expect(notices.items.length, 1);
  });

  test('chưa ghép máy tính, hoặc là trạm: không hỏi gì', () async {
    expect(await make(paired: false).fetch(), 0);
    expect(await make(role: RemoteRole.station).fetch(), 0);
    expect(calls, isEmpty);
  });

  test('gỡ ghép khi đang lấy tin: bỏ phản hồi cũ và ngừng hỏi PC', () async {
    final store = make().store;
    final notices = DeskNotices.forTesting(
      store: store,
      testRoot: dir,
      now: () => now,
      show: (n, {summary}) async => shown.add(n),
      command: (action, params) async {
        calls.add(action);
        final state = await store.load();
        state.desk = null;
        await store.save(state);
        return {'notices': [row('late')]};
      },
    );
    expect(await notices.fetch(), 0);
    expect(await notices.fetch(), 0);
    expect(calls, ['notice.list']);
    expect(shown, isEmpty);
    await notices.reload();
    expect(notices.items, isEmpty);
  });

  test('lỗi hiển thị bất đồng bộ vẫn lưu tin và báo nhận', () async {
    final notices = DeskNotices.forTesting(
      store: make().store,
      testRoot: dir,
      now: () => now,
      show: (n, {summary}) async => throw StateError('Đã tắt thông báo'),
      command: (action, params) async {
        calls.add(action);
        return {'notices': [row('silent')]};
      },
    );
    expect(await notices.fetch(), 1);
    expect(calls, ['notice.list', 'notice.ack']);
    expect(notices.items.single.id, 'silent');
  });

  test('lỗi mạng không ném lỗi, chờ lần sau', () async {
    final notices = DeskNotices.forTesting(
      store: InMemoryRemoteDesktopStore(RemoteDesktopState.fresh()..desk = const PairedPeer(name: 'PC', host: '127.0.0.1', port: 1, peerKey: 'k')),
      testRoot: dir,
      command: (a, p) async => throw StateError('Chờ mạng'),
    );
    expect(await notices.fetch(), 0);
  });

  test('tin đã xóa khi chờ PC không xuất hiện lại cùng phản hồi', () async {
    served = [row('old')];
    final inbox = make();
    await inbox.fetch();
    final worker = DeskNotices.forTesting(
      store: inbox.store,
      testRoot: dir,
      now: () => now,
      show: (n, {summary}) async => shown.add(n),
      command: (action, params) async {
        if (action == 'notice.list') await inbox.remove('old');
        return {'notices': [row('old'), row('new')]};
      },
    );
    expect(await worker.fetch(), 1);
    await inbox.reload();
    expect(inbox.items.single.id, 'new');
    expect(shown.map((n) => n.id), ['old', 'new']);
  });

  test('chỉ giữ 7 ngày, nội dung bị cắt và ký tự điều khiển bị bỏ, tin hỏng bị bỏ qua', () async {
    final old = now.subtract(const Duration(days: 8)).millisecondsSinceEpoch;
    served = <Map<String, Object?>>[
      row('n_old', at: old),
      row('n_long', title: 'T' * 100, body: 'x\u0000y${'z' * 400}'),
      <String, Object?>{'id': 5},
      row('bad-date', at: 8640000000000001),
      <String, Object?>{'id': 'n_notitle', 'hienLuc': 1, 'tieuDe': ''},
    ];
    final notices = make();
    await notices.fetch();
    await notices.reload();
    expect(notices.items.map((n) => n.id), <String>['n_long']);
    expect(shown.map((n) => n.id), ['n_long']);
    expect(notices.items.single.title.length, 60);
    expect(notices.items.single.body.length, 300);
    expect(notices.items.single.body.contains('\u0000'), isFalse);
  });

  test('nhiều tin cùng lúc: hiện tối đa 5 tin và một tin tóm tắt', () async {
    served = <Map<String, Object?>>[for (var i = 0; i < 8; i++) row('n_$i', title: 'Tin $i', at: now.millisecondsSinceEpoch + i)];
    final notices = make();
    expect(await notices.fetch(), 8);
    expect(shown.length, 6);
    expect(shown.last.title, 'Còn 3 thông báo từ máy tính');
  });

  test('lần hỏi sau gửi since lùi một phút so với tin mới nhất', () async {
    served = <Map<String, Object?>>[row('n_1')];
    final notices = make();
    await notices.fetch();
    served = <Map<String, Object?>>[];
    await notices.fetch();
    expect(lastListParams['since'], now.millisecondsSinceEpoch - 60000);
  });

  test('xóa từng tin và xóa hết', () async {
    served = <Map<String, Object?>>[row('n_1'), row('n_2')];
    final notices = make();
    await notices.fetch();
    await notices.remove('n_1');
    expect(notices.items.map((n) => n.id), <String>['n_2']);
    await notices.clear();
    expect(notices.items, isEmpty);
  });

  testWidgets('màn Thông báo từ PC hiện chữ thường, không có link bấm được', (tester) async {
    served = <Map<String, Object?>>[row('n_1', body: 'Mở https://example.com ngay')];
    final notices = make();
    await tester.runAsync(notices.fetch);
    await tester.pumpWidget(MaterialApp(home: NoticesScreen(notices: notices)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('FPT chạm 92.000'), findsOneWidget);
    expect(find.textContaining('https://example.com'), findsOneWidget);
    expect(find.byType(InkWell), findsWidgets);
    await tester.tap(find.text('FPT chạm 92.000'));
    await tester.pump();
    expect(find.byType(NoticesScreen), findsOneWidget);
  });
}
