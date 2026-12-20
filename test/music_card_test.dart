import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/music/music_card.dart';

class _FakeCard extends MusicCardPlatform {
  MusicCardStatus? next;
  int checks = 0, opened = 0;

  @override
  Future<MusicCardStatus?> status() async {
    checks++;
    return next;
  }

  @override
  Future<void> openSettings() async => opened++;
}

MusicCardStatus _status({
  bool app = true,
  bool channel = true,
  bool lock = false,
  bool shown = true,
  bool running = true,
  bool foreground = true,
}) => MusicCardStatus(
  appAllowed: app,
  channelAllowed: channel,
  lockHidden: lock,
  shown: shown,
  serviceRunning: running,
  serviceForeground: foreground,
);

void main() {
  testWidgets('Thông báo toàn app bị tắt được ưu tiên khi kênh nhạc cũng tắt', (
    tester,
  ) async {
    const channel = MethodChannel('petserve/music-card');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'status') {
        return {'appAllowed': false, 'channelAllowed': false, 'shown': false};
      }
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MusicCardBanner(playing: Stream.value(true))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Thông báo của PetServe đang tắt'),
      findsOneWidget,
    );
    await tester.tap(find.text('Mở cài đặt thông báo'));
    await tester.pump();
    expect(calls, ['status', 'openSettings']);
  });

  testWidgets('Không đọc được MediaStore thì báo tệp không khả dụng', (
    tester,
  ) async {
    const id = 'content://media/external/audio/media/42';
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LocalMusic.publicChannel,
      (call) async {
        calls.add(call);
        throw PlatformException(code: 'permission');
      },
    );
    expect(await LocalMusic.targetExists(id), isFalse);
    expect(calls.single.method, 'exists');
    expect(calls.single.arguments, id);
  });

  test('Nhạc nhập thêm được xếp theo tên, không phân biệt hoa thường', () {
    final tracks = [
      for (final name in ['b.mp3', 'C.mp3', 'a.mp3'])
        MusicTrack(name, name, Uri.file(name)),
    ]..sort(MusicTrack.compareByName);
    expect(tracks.map((t) => t.title), ['a', 'b', 'C']);
  });

  test('mỗi nguyên nhân có câu giải thích riêng', () {
    expect(_status().problem, isNull);
    expect(_status(app: false).problem, contains('Thông báo của PetServe'));
    expect(_status(channel: false).problem, contains('đang tắt'));
    expect(_status(shown: false, running: false).problem, contains('AS1'));
    expect(_status(shown: false, foreground: false).problem, contains('AS2'));
    expect(_status(shown: false).problem, contains('AS3'));
    // Không bảo Owner đi bật một mục cài đặt khi lỗi không nằm ở cài đặt.
    for (final s in [
      _status(shown: false, running: false),
      _status(shown: false),
    ]) {
      expect(s.problem, isNot(contains('bật mục')));
      expect(s.fixInSettings, isFalse);
    }
    expect(_status(channel: false).fixInSettings, isTrue);
    expect(_status(lock: true).problem, contains('màn hình khóa'));
    final map = MusicCardStatus.fromMap({
      'appAllowed': true,
      'channelAllowed': false,
      'lockHidden': false,
      'shown': true,
    });
    expect(map.channelAllowed, isFalse);
    expect(map.serviceRunning, isTrue);
    expect(
      MusicCardStatus.fromMap({'shown': false, 'serviceRunning': false})
          .problem,
      contains('AS1'),
    );
  });

  testWidgets('đang phát mà thẻ không hiện thì báo, dừng nhạc thì ẩn', (
    tester,
  ) async {
    final playing = StreamController<bool>.broadcast();
    addTearDown(playing.close);
    final card = _FakeCard()..next = _status(channel: false, shown: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MusicCardBanner(
            playing: playing.stream,
            platform: card,
            settle: const Duration(seconds: 2),
          ),
        ),
      ),
    );
    playing.add(true);
    await tester.pump();
    expect(find.byKey(const Key('music-card-banner')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(card.checks, 1);
    expect(find.textContaining('đang tắt'), findsOneWidget);

    await tester.tap(find.text('Mở cài đặt thông báo'));
    expect(card.opened, 1);

    playing.add(false);
    await tester.pump();
    expect(find.byKey(const Key('music-card-banner')), findsNothing);
  });

  testWidgets('thẻ hiện bình thường thì không báo gì', (tester) async {
    final playing = StreamController<bool>.broadcast();
    addTearDown(playing.close);
    final card = _FakeCard()..next = _status();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MusicCardBanner(playing: playing.stream, platform: card),
        ),
      ),
    );
    playing.add(true);
    await tester.pump(const Duration(seconds: 3));
    expect(card.checks, 1);
    expect(find.byKey(const Key('music-card-banner')), findsNothing);
  });

  testWidgets('lỗi trong app thì báo mã, không có nút mở cài đặt', (
    tester,
  ) async {
    final playing = StreamController<bool>.broadcast();
    addTearDown(playing.close);
    final card = _FakeCard()..next = _status(shown: false, foreground: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MusicCardBanner(playing: playing.stream, platform: card),
        ),
      ),
    );
    playing.add(true);
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('AS2'), findsOneWidget);
    expect(find.text('Mở cài đặt thông báo'), findsNothing);
  });
}
