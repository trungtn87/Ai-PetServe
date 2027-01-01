import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/ai_brain/action_claim.dart';
import 'package:petserve/features/ai_brain/chat_question.dart';

// Câu nói thường ngày. Toàn bộ là dữ liệu giả, không gọi AI hay dịch vụ nào.
final _now = DateTime(2027, 1, 1, 7, 20);
Plan? _parse(String text) => Planner.parse(text, 1, _now);

void main() {
  group('Đếm ngược', () {
    for (final (text, seconds, rounds, rest) in [
      // Câu Owner gửi ngày 1/1/2027.
      ('tạo bộ đếm ngược 15p liên tục 8 lượt', 900, 8, 0),
      ('Z ơi, tạo bộ đếm ngược 15p liên tục 8 lượt', 900, 8, 0),
      ('Tạo bộ đếm ngược 15 phút, liên tục 8 lượt.', 900, 8, 0),
      ('tạo cho mình bộ đếm ngược 15 phút lặp lại 8 lần', 900, 8, 0),
      ('đặt đếm ngược 15 phút 8 lượt', 900, 8, 0),
      ('bật đếm ngược 15 phút x8', 900, 8, 0),
      ('bắt đầu đếm ngược 15 phút lặp lại liên tục 8 lần', 900, 8, 0),
      ('đếm ngược 8 lượt mỗi lượt 15 phút', 900, 8, 0),
      ('đếm ngược 15 phút 8 lượt không nghỉ', 900, 8, 0),
      ('8 lượt đếm ngược 15 phút', 900, 8, 0),
      ('đếm ngược mười lăm phút liên tục tám lượt nhé', 900, 8, 0),
      ('tao bo dem nguoc 15p lien tuc 8 luot', 900, 8, 0),
      ('đếm ngược 15 phút nghỉ 2 phút 8 lượt', 900, 8, 120),
      ('chạy đếm ngược 45 giây 10 vòng nghỉ 15 giây', 45, 10, 15),
      ('hẹn giờ cho mình 25 phút 4 hiệp nghỉ 5 phút', 1500, 4, 300),
      (
        'đếm ngược 15 phút rồi nghỉ 2 phút rồi đếm ngược 15 phút 3 lần',
        900,
        3,
        120,
      ),
      ('tạo đếm ngược nửa tiếng 3 lượt', 1800, 3, 0),
      ('bật đồng hồ đếm ngược 20 phút', 1200, null, null),
      ('mở bộ đếm 10 phút', 600, null, null),
      ('đặt timer 5 phút', 300, null, null),
      ('15 phút đếm ngược', 900, null, null),
      ('tạo bộ đếm ngược 1 tiếng rưỡi', 5400, null, null),
      ('đếm ngược 15 phút để luộc trứng', 900, null, null),
    ]) {
      test(text, () {
        final plan = _parse(text)!;
        final step = plan.steps.single;
        expect(plan.immediate, isTrue);
        expect(step.kind, Kind.countdown);
        expect(
          (step.data['seconds'], step.data['rounds'], step.data['restSeconds']),
          (seconds, rounds, rest),
        );
      });
    }

    for (final (text, ask) in [
      ('tạo bộ đếm ngược', 'bao lâu'),
      ('tạo bộ đếm ngược liên tục', 'bao lâu'),
      ('tạo bộ đếm ngược 15 phút liên tục', 'mấy lượt'),
      ('tạo bộ đếm ngược 15 phút 200 lượt', 'mấy lượt'),
      ('tạo bộ đếm ngược đến 23 giờ', 'chưa hiểu'),
    ]) {
      test('$text thì hỏi lại', () {
        final step = _parse(text)!.steps.single;
        expect(step.stage, Stage.clarify);
        expect(step.label, contains(ask));
      });
    }

    for (final text in [
      'bộ đếm ngược hoạt động thế nào',
      'làm bộ đếm ngược trong Excel',
      'còn bao nhiêu ngày đến Tết',
      'Hẹn 3 giờ chiều gặp Lan',
      'đêm 3 giờ',
    ]) {
      test('$text không phải lệnh đếm', () => expect(_parse(text), isNull));
    }

    test('đếm ngược rồi làm việc khác vẫn tách hai phần', () {
      expect(_parse('đếm ngược 15 phút rồi mở nhạc')!.steps.map((s) => s.kind), [
        Kind.countdown,
        Kind.music,
      ]);
    });
  });

  group('Nhắc việc', () {
    for (final (text, title, time, rule, day) in [
      // Câu Owner gửi ngày 1/1/2027, giữ nguyên lỗi gõ.
      (
        'lên lịch nhắc nhập ghu chi hàng ngày vào 23 hàng ngày',
        'nhập ghu chi',
        '23:00',
        'daily',
        null,
      ),
      for (final text in [
        'lên lịch nhắc nhập thu chi hàng ngày vào 23 giờ hàng ngày',
        'lên lịch nhắc nhập thu chi vào 23h hàng ngày',
        'lên lịch nhắc nhập thu chi 23:00 mỗi ngày',
        'lên lịch nhắc nhập thu chi vào hai mươi ba giờ hàng ngày',
        'lên lịch nhắc nhập thu chi vào hai mươi ba hàng ngày',
        'nhắc mình nhập thu chi lúc 11 giờ tối hàng ngày',
        'hàng ngày 23 giờ nhắc mình nhập thu chi',
        '23 giờ hàng ngày nhắc nhập thu chi',
        'mỗi tối 11 giờ nhắc mình nhập thu chi',
      ])
        (text, 'nhập thu chi', '23:00', 'daily', null),
      (
        'tạo lời nhắc uống nước lúc 9 giờ sáng hàng ngày',
        'uống nước',
        '09:00',
        'daily',
        null,
      ),
      (
        'đặt nhắc nhở uống thuốc lúc 7 sáng mỗi ngày',
        'uống thuốc',
        '07:00',
        'daily',
        null,
      ),
      (
        'ngày nào cũng nhắc mình tập thể dục lúc 6 giờ sáng',
        'tập thể dục',
        '06:00',
        'daily',
        null,
      ),
      (
        'tối nào cũng nhắc mình khóa cửa lúc 22 giờ',
        'khóa cửa',
        '22:00',
        'daily',
        null,
      ),
      (
        'lên lịch nhắc ăn trưa lúc 12 giờ trưa mỗi ngày',
        'ăn trưa',
        '12:00',
        'daily',
        null,
      ),
      (
        'nhắc mình họp nhóm thứ 2 hàng tuần lúc 8 giờ sáng',
        'họp nhóm',
        '08:00',
        'weekly',
        1,
      ),
      (
        'thêm việc nhắc đóng tiền điện ngày 5 hàng tháng lúc 9 giờ sáng',
        'đóng tiền điện',
        '09:00',
        'monthly',
        5,
      ),
      (
        'nhắc sinh nhật mẹ 5/3 hàng năm lúc 8 giờ sáng',
        'sinh nhật mẹ',
        '08:00',
        'yearly',
        5,
      ),
      ('nhớ nhắc mình gọi mẹ lúc 8 giờ tối', 'gọi mẹ', '20:00', null, null),
      ('báo mình đi đón con lúc 4 giờ chiều', 'đi đón con', '16:00', null, null),
      ('lên lịch họp 9 giờ sáng mai', 'họp', '09:00', null, null),
    ]) {
      test(text, () {
        final plan = _parse(text)!;
        final step = plan.steps.single;
        // Lời nhắc luôn chờ bấm xác nhận trên thẻ.
        expect(plan.immediate, isFalse);
        expect(step.kind, Kind.remind);
        expect(step.label, title);
        expect(
          (step.data['localTime'], step.data['rule'], step.data['ruleDay']),
          (time, rule, day),
        );
        expect(step.ready, isTrue);
      });
    }

    test('hẹn sau mấy phút thì nhắc', () {
      for (final text in [
        '15 phút nữa nhắc mình tắt bếp',
        'hẹn 15 phút nữa nhắc mình tắt bếp',
        'đếm ngược 15 phút để nhắc mình tắt bếp',
      ]) {
        final step = _parse(text)!.steps.single;
        expect(step.kind, Kind.remind, reason: text);
        expect(step.label, 'tắt bếp', reason: text);
        expect(step.at, _now.add(const Duration(minutes: 15)), reason: text);
      }
      // "Hẹn 9 giờ" là lúc 9 giờ, không phải 9 giờ nữa.
      final clock = _parse('hẹn 9 giờ tối nhắc mình họp')!.steps.single;
      expect(clock.data['localTime'], '21:00');
      expect(clock.data['delayMs'], isNull);
    });

    test('chưa nói giờ thì để trống, ngày trong tháng không bị coi là giờ', () {
      final empty = _parse('lên lịch nhắc uống nước')!.steps.single;
      expect((empty.label, empty.at), ('uống nước', null));
      final day = _parse('nhắc nộp báo cáo vào 23 hàng tháng')!.steps.single;
      expect(
        (day.label, day.at, day.data['rule'], day.data['ruleDay']),
        ('nộp báo cáo', null, 'monthly', 23),
      );
    });

    for (final (text, notice) in [
      ('nhắc mình uống nước mỗi 2 tiếng', 'khoảng giờ'),
      ('2 tiếng một lần nhắc uống nước', 'khoảng giờ'),
      ('nhắc uống thuốc 8 giờ sáng và 8 giờ tối mỗi ngày', 'một giờ'),
      (
        'thứ 2 đến thứ 6 hàng tuần nhắc mình dậy lúc 6 giờ sáng',
        'một thứ',
      ),
    ]) {
      test('$text thì nói rõ là chưa làm được', () {
        final step = _parse(text)!.steps.single;
        expect(step.kind, Kind.unknown);
        expect(step.label, contains(notice));
      });
    }

    for (final text in [
      'tạo lịch học tiếng Anh 1 giờ mỗi ngày',
      'lên lịch ăn kiêng cho tôi',
      'lên lịch trình tập gym cho tôi vào 6 giờ sáng',
      'báo mình biết thời tiết lúc 9 giờ tối nay',
      'viết email nhắc nhân viên nộp báo cáo lúc 9 giờ',
    ]) {
      test('$text vẫn là câu nhờ AI', () => expect(_parse(text), isNull));
    }
  });

  group('AI không được nhận vơ', () {
    for (final (question, answer) in [
      (
        'tạo bộ đếm ngược 15p liên tục 8 lượt',
        'Đã bắt đầu đếm ngược 15 phút.',
      ),
      ('đặt báo thức 6h', 'Ok, mình đã đặt báo thức lúc 6 giờ nhé!'),
      (
        'len lich nhac uong nuoc 9 gio sang',
        'Vâng, Z sẽ nhắc bạn uống nước lúc 9 giờ.',
      ),
    ]) {
      test(answer, () => expect(ActionClaim.made(question, answer), isTrue));
    }
    for (final (question, answer) in [
      (
        'đặt báo thức trên iPhone thế nào',
        'Bạn mở Đồng hồ. Sau khi đã đặt báo thức thì bấm Lưu.',
      ),
      ('tạo lịch học tiếng Anh', 'Mình đã tạo lịch học cho bạn:\n- Thứ 2'),
      ('gợi ý nhạc buổi sáng', 'Bạn nghe nhạc nhẹ nhé.'),
      ('Kể chuyện nhà Lý', 'Nhà Lý đã dời đô.'),
    ]) {
      test(answer, () => expect(ActionClaim.made(question, answer), isFalse));
    }

    test('lượt cũ nhận vơ không gửi lại cho AI', () {
      expect(
        ChatQuestion.historyForAi([
          'user: Chào Z',
          'model: Z nghe đây',
          'user: tạo bộ đếm ngược 15p liên tục 8 lượt',
          'model: Đã bắt đầu đếm ngược 15 phút.',
          'user: Thủ đô nước Pháp ở đâu?',
          'model: Paris',
        ]),
        [
          'user: Chào Z',
          'model: Z nghe đây',
          'user: Thủ đô nước Pháp ở đâu?',
          'model: Paris',
        ],
      );
    });
  });
}
