import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/screen_control.dart';
import 'package:petserve/features/remote_desktop/screen_control_screen.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';

const int _now = 1765700000000;

RemoteDesktopState _stateWith(int start) => RemoteDesktopState(
  deviceId: 'phone-$start',
  keys: DeviceKeys(
    signSeed: List<int>.generate(32, (i) => (start + i) & 0xff),
    agreeSeed: List<int>.generate(32, (i) => (start + 50 + i) & 0xff),
  ),
);

void main() {
  testWidgets(
    'máy chính: chạm lên ảnh gửi đúng điểm, nút trong danh sách bấm theo chữ',
    (tester) async {
      final fake = _FakeClient();
      await tester.pumpWidget(
        MaterialApp(
          home: ScreenControlScreen(
            store: InMemoryRemoteDesktopStore(_stateWith(20)),
            station: const PairedPeer(
              name: 'Trạm',
              host: '127.0.0.1',
              port: 1,
              peerKey: 'k',
            ),
            label: 'SMS Gate',
            client: fake,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.sent.first.$1, 'screen.view');
      expect(find.text('Điều khiển SMS Gate'), findsOneWidget);

      final image = find.byKey(const Key('screen-image'));
      final box = tester.getRect(image);
      await tester.tapAt(
        box.topLeft + Offset(box.width * 0.5, box.height * 0.25),
      );
      await tester.pumpAndSettle();
      expect(fake.sent.last.$1, 'screen.tap');
      expect(fake.sent.last.$2['x'] as double, closeTo(0.5, 0.02));
      expect(fake.sent.last.$2['y'] as double, closeTo(0.25, 0.02));

      await tester.tap(find.text('Tạm dừng'));
      await tester.pumpAndSettle();
      expect(fake.sent.last.$1, 'screen.press');
      expect(fake.sent.last.$2, <String, Object?>{'text': 'Tạm dừng'});

      fake.failNext = const RemoteResult.fail(
        'OTHER_APP',
        'Trên trạm đang hiện app khác.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Làm mới'));
      await tester.pumpAndSettle();
      expect(find.text('Trên trạm đang hiện app khác.'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Mở app'));
      await tester.pumpAndSettle();
      expect(fake.sent.last.$1, 'screen.open');
      expect(find.text('Trên trạm đang hiện app khác.'), findsNothing);
    },
  );
}

/// Ảnh PNG 1x1, đủ để Image.memory vẽ trong test.
final Uint8List _png = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  0x00,
  0x00,
  0x00,
  0x0d,
  0x49,
  0x48,
  0x44,
  0x52, //
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1f,
  0x15,
  0xc4, //
  0x89,
  0x00,
  0x00,
  0x00,
  0x0d,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9c,
  0x63,
  0xf8,
  0xcf,
  0xc0,
  0xf0, //
  0x1f,
  0x00,
  0x05,
  0x00,
  0x01,
  0xff,
  0x89,
  0x99,
  0x3d,
  0x1d,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45, //
  0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
]);

class _FakeClient extends ZDeskClient {
  _FakeClient() : super(store: InMemoryRemoteDesktopStore(_stateWith(30)));

  final List<(String, Map<String, Object?>)> sent =
      <(String, Map<String, Object?>)>[];
  RemoteResult? failNext;

  @override
  Future<(ScreenFrame?, RemoteResult)> screen(
    PairedPeer station,
    String action, {
    Map<String, Object?> extra = const <String, Object?>{},
  }) async {
    sent.add((action, extra));
    final fail = failNext;
    failNext = null;
    if (fail != null) return (null, fail);
    return (
      ScreenFrame(
        jpeg: _png,
        width: 360,
        height: 800,
        buttons: const <ScreenButton>[
          ScreenButton(text: 'Tạm dừng', x: 0.5, y: 0.5),
        ],
        at: _now,
      ),
      const RemoteResult.ok(null),
    );
  }
}
