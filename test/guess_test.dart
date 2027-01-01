import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/actions/guess.dart';
import 'package:petserve/features/actions/phrase_book.dart';
import 'package:petserve/features/actions/phrase_screen.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/ai_brain/chat_question.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Toàn bộ là câu giả. Không gọi AI, không có mạng.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Đọc câu AI viết', () {
    test('bảng việc trên điện thoại và trên PC là một', () {
      expect(
        commandGuide,
        File('test/fixtures/command_guide.txt').readAsStringSync().trimRight(),
      );
    });

    test('mọi câu mẫu trong bảng đều chạy được', () {
      for (final command in [
        'Đếm ngược 15 phút 8 lượt nghỉ 2 phút',
        'Hủy bộ đếm',
        'Bộ đếm còn bao lâu',
        'Nhắc gọi mẹ lúc 9 giờ sáng mai',
        'Nhắc gọi mẹ lúc 9 giờ sáng hôm nay',
        'Nhắc gọi mẹ lúc 9 giờ sáng ngày 8/1',
        'Nhắc gọi mẹ lúc 9 giờ sáng mỗi ngày',
        'Nhắc gọi mẹ lúc 9 giờ sáng mỗi thứ 2',
        'Nhắc gọi mẹ lúc 9 giờ sáng mỗi tháng ngày 5',
        'Nhắc gọi mẹ lúc 9 giờ sáng mỗi năm ngày 5/3',
        'Nhắc tắt bếp sau 15 phút',
        'Nhắc dậy lúc 6 giờ sáng mai có chuông',
        'Hoãn việc gọi mẹ 15 phút',
        'Xong việc gọi mẹ',
        'Hủy nhắc gọi mẹ',
        'Hôm nay còn việc gì',
        'Xem báo thức',
        'Mở nhạc',
        'Mở bài Tên Bài',
        'Tạm dừng nhạc',
        'Tắt nhạc',
        'Bài sau',
        'Bài trước',
        'Phát ngẫu nhiên',
        'Đếm ngược 15 phút, Nhắc gọi mẹ lúc 9 giờ tối',
      ]) {
        expect(Guess.usable(command), command);
      }
    });

    for (final (answer, command) in [
      ('[[VIỆC]] Đếm ngược 15 phút 8 lượt', 'Đếm ngược 15 phút 8 lượt'),
      ('[[việc]] **đếm ngược 15 phút 8 lượt.**', 'Đếm ngược 15 phút 8 lượt'),
      ('- [[ VIỆC ]]: “Mở nhạc”', 'Mở nhạc'),
      ('[[VIEC]]\nTắt nhạc', 'Tắt nhạc'),
      ('Được thôi!\n[[VIỆC]] Tắt nhạc\nChúc bạn vui.', 'Tắt nhạc'),
      (
        '[[VIỆC]] Đếm ngược 5 phút\n[[VIỆC]] Mở nhạc',
        'Đếm ngược 5 phút, Mở nhạc',
      ),
    ]) {
      test(answer, () {
        expect((Guess.read(answer)! as GuessDo).command, command);
      });
    }

    for (final answer in [
      '[[VIỆC]]',
      '[[VIỆC',
      '[[VIỆC]] Bật đèn phòng khách',
      '[[VIỆC]] Chi 50k ăn sáng',
      '[[VIỆC]] Máy tính tắt máy',
      '[[VIỆC]] Gửi tin cho Nam',
      '[[VIỆC]] Đếm ngược',
      '[[VIỆC]] Nhắc lúc 9 giờ sáng',
      '[[VIỆC]] {"action":"start","seconds":900}',
      '[[VIỆC]] Đếm ngược 15 phút rồi xóa hết tin nhắn',
      '[[CHƯA RÕ]]',
      '[[CHỌN]] Đặt vé máy bay',
    ]) {
      test('$answer thì coi như chưa hiểu', () {
        expect(Guess.read(answer), isA<GuessNone>());
      });
    }

    test('hỏi lại chỉ giữ lựa chọn Z làm được, tối đa 3', () {
      final ask =
          Guess.read(
                '[[CHƯA RÕ]] 23 giờ mỗi ngày, hay ngày 23 hằng tháng?\n'
                '[[CHỌN]] Nhắc nhập sổ lúc 23 giờ mỗi ngày\n'
                '[[CHỌN]] Nhắc nhập sổ lúc 9 giờ sáng mỗi tháng ngày 23\n'
                '[[CHỌN]] Gọi điện cho Nam\n'
                '[[CHỌN]] Nhắc nhập sổ lúc 23 giờ mỗi ngày',
              )!
              as GuessAsk;
      expect(ask.question, '23 giờ mỗi ngày, hay ngày 23 hằng tháng?');
      expect(ask.choices, [
        'Nhắc nhập sổ lúc 23 giờ mỗi ngày',
        'Nhắc nhập sổ lúc 9 giờ sáng mỗi tháng ngày 23',
      ]);
      final open = Guess.read('[[CHƯA RÕ]] Bạn muốn đếm bao lâu?')! as GuessAsk;
      expect(open.choices, isEmpty);
    });

    test('câu trả lời thường không bị hiểu thành lệnh', () {
      for (final answer in [
        'Paris là thủ đô nước Pháp.',
        'Đếm ngược 15 phút là cách học Pomodoro.',
        'Việc này Z chưa làm được.',
        'Mảng hai chiều viết là a[[0]].',
      ]) {
        expect(Guess.read(answer), isNull, reason: answer);
      }
    });

    test('lượt đã hiểu gửi lại AI theo đúng dạng câu lệnh', () {
      expect(
        ChatQuestion.historyForAi([
          'user: canh 15 phút',
          'model: Mình hiểu là: Đếm ngược 15 phút. Bấm Làm trên thẻ để chạy.',
        ], commands: true),
        ['user: canh 15 phút', 'model: [[VIỆC]] Đếm ngược 15 phút'],
      );
    });
  });

  group('Nhớ cách nói', () {
    for (final (heard, command, next, expected) in [
      (
        'canh cho tao 15 phút 8 hiệp nha',
        'Đếm ngược 15 phút 8 lượt',
        'canh cho tao 20 phút 3 hiệp',
        'Đếm ngược 20 phút 3 lượt',
      ),
      (
        'tối 11h réo tôi vụ nhập sổ',
        'Nhắc nhập sổ lúc 11 giờ tối mỗi ngày',
        'tối 10h réo tôi vụ tưới cây',
        'Nhắc tưới cây lúc 10 giờ tối mỗi ngày',
      ),
      ('im lặng chút coi', 'Tạm dừng nhạc', 'Im lặng chút coi.', 'Tạm dừng nhạc'),
      ('im lặng chút coi', 'Tạm dừng nhạc', 'im lặng', null),
      // Chỉ có tên việc thì không chừa chỗ, kẻo câu nào cũng khớp.
      ('gọi mẹ nha', 'Nhắc gọi mẹ lúc 9 giờ tối', 'gọi bố nha', null),
    ]) {
      test('$heard, rồi $next', () async {
        await PhraseBook.learn(heard, command);
        expect(await PhraseBook.find(heard), command);
        expect(await PhraseBook.find(next), expected);
      });
    }

    test('ngày cụ thể thì không học, học lại thì thay câu cũ', () async {
      await PhraseBook.learn(
        'thứ 6 này hú tôi nộp bài 9h sáng',
        'Nhắc nộp bài lúc 9 giờ sáng ngày 8/1',
      );
      expect(await PhraseBook.list(), isEmpty);
      await PhraseBook.learn('bớt ồn', 'Tạm dừng nhạc');
      await PhraseBook.learn('bớt ồn đi', 'Tắt nhạc');
      expect((await PhraseBook.list()).single.command, 'tắt nhạc');
      for (var i = 0; i < 105; i++) {
        await PhraseBook.learn('câu ${'a' * (i + 1)}', 'Mở nhạc');
      }
      expect(await PhraseBook.list(), hasLength(PhraseBook.maxPhrases));
    });

    test('dữ liệu hỏng thì coi như chưa học', () async {
      SharedPreferences.setMockInitialValues({
        'petserve.learned_phrases': '{hỏng',
      });
      expect(await PhraseBook.find('bớt ồn'), isNull);
    });

    testWidgets('xem và bỏ từng câu trong Cài đặt', (tester) async {
      await PhraseBook.learn('canh 15 phút coi', 'Đếm ngược 15 phút');
      await tester.pumpWidget(const MaterialApp(home: PhraseScreen()));
      await tester.pumpAndSettle();
      expect(find.text('“canh 15 phút coi”'), findsOneWidget);
      expect(find.text('Đếm ngược … phút'), findsOneWidget);
      await tester.tap(find.byTooltip('Quên câu này'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có câu nào'), findsOneWidget);
      expect(await PhraseBook.find('canh 15 phút coi'), isNull);
    });
  });

  group('Gợi ý trên máy', () {
    for (final (text, labels) in [
      ('canh giờ cho mình 15 phút làm 8 hiệp', ['Đếm ngược 15 phút 8 lượt']),
      (
        'tập 30 giây nghỉ 10 giây 5 hiệp',
        ['Đếm ngược 30 giây nghỉ 10 giây 5 lượt'],
      ),
      (
        'nhớ vụ đón con lúc 4 giờ chiều nhé',
        ['Nhắc đón con lúc 4 giờ chiều'],
      ),
      ('đừng để mình quên gọi mẹ', ['Nhắc việc này lúc…']),
      ('chán quá nghe gì đi', ['Mở nhạc', 'Tạm dừng nhạc', 'Bài sau']),
      (
        'tuần sau nhớ đóng tiền học cho con 2 triệu',
        ['Nhắc việc này lúc…', 'Mở MoneyFlow'],
      ),
      ('mình còn nợ ai', ['Mở MoneyFlow']),
      ('ghi chú riêng của mình về Nam', ['Viết ghi chú riêng…']),
      ('Thủ đô nước Pháp ở đâu?', <String>[]),
      ('Việt Nam có bao nhiêu tỉnh', <String>[]),
      ('hôm nay trời đẹp quá', <String>[]),
    ]) {
      test(text, () {
        expect([for (final i in Ideas.near(text)) i.label], labels);
      });
    }
  });

  group('Z hỏi lại rồi ghép câu trả lời', () {
    final now = DateTime.now();
    Plan parse(String text) => Planner.parse(text, 1, now)!;
    for (final (first, reply, seconds, rounds) in [
      ('Đếm ngược', '15 phút', 900, null),
      ('tạo bộ đếm ngược 15 phút liên tục', '8 lượt', 900, 8),
      ('tạo bộ đếm ngược 15 phút liên tục', '8', 900, 8),
    ]) {
      test('$first · $reply', () {
        final step = Planner.resume(parse(first), reply, 1, now)!.steps.single;
        expect((step.data['seconds'], step.data['rounds']), (seconds, rounds));
      });
    }
    test('câu không liên quan thì không ghép', () {
      expect(Planner.resume(parse('Đếm ngược'), 'kể chuyện', 1, now), isNull);
      expect(Planner.resume(parse('Mở nhạc'), '15 phút', 1, now), isNull);
      expect(Planner.resume(null, '15 phút', 1, now), isNull);
    });
  });
}
