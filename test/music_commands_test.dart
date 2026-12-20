import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/music/music_commands.dart';

void main() {
  test('overlay music calls return immediately after unregister', () async {
    const portName = 'petserve.local_music';
    const limit = Duration(milliseconds: 50);
    addTearDown(unregisterMusicCommands);
    registerMusicCommands();
    expect(IsolateNameServer.lookupPortByName(portName), isNotNull);

    unregisterMusicCommands();
    final timer = Stopwatch()..start();
    final status = await musicPlaybackContext();
    timer.stop();
    expect(timer.elapsed, lessThan(limit));
    expect(status, isNull);

    timer
      ..reset()
      ..start();
    final response = await dispatchMusicCommand('play', '');
    timer.stop();
    expect(timer.elapsed, lessThan(limit));
    expect(response.isError, isTrue);
    expect(response.text, contains('mở Petserve'));
    expect(IsolateNameServer.lookupPortByName(portName), isNull);
  });

  test(
    'download commands preserve the video ID and ordinary links stay in chat',
    () {
      const link = 'https://youtu.be/AbCdEf12345';
      expect(parseMusicCommand('Z ơi, tải bài này $link'), ('download', link));
      expect(parseMusicCommand('Bạn thấy bài này thế nào? $link'), isNull);
    },
  );

  test('Z recognizes accented and unaccented shuffle commands', () {
    expect(parseMusicCommand('Z ơi, mở nhạc ngẫu nhiên!'), ('random', ''));
    expect(parseMusicCommand('Z ơi, tắt nhạc!'), ('stop', ''));
    expect(parseMusicCommand('tạm dừng nhạc'), ('pause', ''));
    expect(parseMusicCommand('mo nhac random'), ('random', ''));
    expect(parseMusicCommand('tắt phát ngẫu nhiên'), ('linear', ''));
  });

  test('song titles are normalized and ordinary chat stays with the AI', () {
    expect(parseMusicCommand('Phát bài Đêm Mưa'), ('title', 'dem mua'));
    expect(parseMusicCommand('Làm thế nào để mở nhạc?'), isNull);
    expect(parseMusicCommand('mở bài'), isNull);
  });
}
