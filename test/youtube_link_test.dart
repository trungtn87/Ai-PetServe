import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/music/music_commands.dart';
import 'package:petserve/features/music/youtube_link.dart';

const _link = 'https://youtube.com/watch?v=_2pWIy4vG-A';

// Mã video là giả. Không có mạng, không gọi AI.
void main() {
  for (final text in [
    _link,
    ' $_link\n',
    'youtu.be/_2pWIy4vG-A',
    'http://www.youtube.com/watch?v=_2pWIy4vG-A',
    'https://youtu.be/_2pWIy4vG-A?si=abc_20k',
    'https://music.youtube.com/watch?v=_2pWIy4vG-A&list=RD',
    'https://youtube.com/shorts/_2pWIy4vG-A',
    'tải cái này $_link',
    'tải giúp mình $_link',
    'cho pc tải $_link',
    '$_link tải giúp anh nhé',
    '$_link tải đi',
    'Z ơi, tải bài này $_link',
    'Z ơi tải nhạc: $_link',
    'tai bai nay $_link',
    'down bài này về máy $_link',
    'pc tải hộ cái link này $_link',
    'bài này nha $_link',
    'kéo về điện thoại cho mình $_link',
    'mình muốn tải bài này về để nghe $_link',
    'nhờ PC tải giúp $_link',
    'Xem "Đừng Quên Em" trên YouTube $_link',
    'Watch "Song (Live)" on YouTube\n$_link',
    'Tên Bài Hát - YouTube\n$_link',
    '(tải nhạc $_link)',
    'Hãy tải video này sang điện thoại giúp em $_link',
  ]) {
    test('tải ngay · $text', () {
      final command = parseMusicCommand(text);
      expect(command?.$1, 'download');
      expect(command?.$2, startsWith('https://'));
      expect(command?.$2, contains('_2pWIy4vG-A'));
    });
  }

  for (final text in [
    'tải giúp mình được không $_link',
    'tải cái này? $_link',
    'Mưa Rơi · Ca sĩ mẫu\n$_link',
    'bài này hay $_link',
    'mở bài này $_link',
    'nghe bài này $_link',
    'lưu bài này $_link',
    'tải bài này rồi chuyển sang loa $_link',
    'mình tải bài này rồi $_link',
    'tai nghe này $_link',
  ]) {
    test('hỏi lại, không tự tải · $text', () {
      expect(parseMusicCommand(text)?.$1, isNot('download'));
      expect(readYoutube(text)!.wanted, isTrue);
      final idea = Ideas.near(text).single;
      expect((idea.use, idea.text), (IdeaUse.download, 'Tải nhạc $_link'));
    });
  }

  for (final text in [
    'đừng tải $_link',
    'không tải bài này $_link',
    'chưa tải $_link',
    'Bạn thấy bài này thế nào? $_link',
    'bài này của ai $_link',
    'tóm tắt video này $_link',
    'Dịch tên bài này $_link',
    'nhắc mình tải $_link lúc 9 giờ tối',
    'nhớ link này $_link',
    'tải https://example.invalid/x $_link',
    'tải https://evil.test/youtube.com/watch?v=_2pWIy4vG-A',
    'Vì sao bài này bị chặn $_link',
    'tải nhạc $_link và xóa lịch nhắc',
  ]) {
    test('không tải, không gợi ý trước AI · $text', () {
      expect(parseMusicCommand(text), isNull);
      expect(readYoutube(text)?.wanted ?? false, isFalse);
    });
  }

  test('bỏ dấu câu ở cuối, chỉ nhận đúng trang YouTube', () {
    expect(
      youtubeLinks(
        'youtu.be/_2pWIy4vG-A. và (http://m.youtube.com/watch?v=_2pWIy4vG-A)',
      ),
      [
        'https://youtu.be/_2pWIy4vG-A',
        'https://m.youtube.com/watch?v=_2pWIy4vG-A',
      ],
    );
    expect(youtubeLinks('https://notyoutube.com/watch?v=_2pWIy4vG-A'), isEmpty);
    expect(manyYoutube('tải giúp mình $_link và https://youtu.be/AbCdEf12345'), isFalse);
    expect(manyYoutube('$_link https://youtu.be/AbCdEf12345'), isTrue);
  });

  test('nhờ tải mà chưa có link', () {
    for (final text in ['tải nhạc', 'Tải bài này cho mình nhé', 'down nhạc youtube']) {
      expect(asksMusicWithoutLink(text), isTrue, reason: text);
      expect(Planner.localNotice(text), contains('Dán link'), reason: text);
    }
    for (final text in [
      'tải nhạc thế nào',
      'đừng tải nhạc',
      'tai nghe bài này hay',
      'tải báo cáo',
      'mở nhạc',
    ]) {
      expect(asksMusicWithoutLink(text), isFalse, reason: text);
    }
  });
}
