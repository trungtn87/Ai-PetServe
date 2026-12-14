import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/music/music_commands.dart';

void main() {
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
