import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/command.dart';
import 'package:petserve/features/chat_log/vietnamese_fold.dart';
import 'package:petserve/features/health/health_question.dart';
import 'package:petserve/features/health/health_summary.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:petserve/features/memory/models/chat_message.dart';

const moneyExamples = [
  'chi 200k cho xe đạp hôm nay',
  'hôm nay mua gối ngủ 300k',
  'hôm nay chi 500k giày đi bộ',
  'mình trả 150k gửi xe đạp tháng này',
  'tháng này mình chi cho xe đạp bao nhiêu',
  'hôm nay ăn trưa 60k rồi đi bộ về',
];

void main() {
  final now = DateTime(2026, 12, 26, 12);
  const sleep = HealthPart.sleep,
      steps = HealthPart.steps,
      rides = HealthPart.rides;
  final cases = <Set<HealthPart>, List<String>>{
    {sleep}: [
      'tuần này mình ngủ thế nào',
      'phân tích chi tiết giấc ngủ tuần này',
      'Z ơi tối qua mình ngủ được mấy tiếng',
      'tuan nay minh ngu the nao',
      'dem qua toi ngu nhu the nao',
      'tuan nay minh ngu qua it khong',
      'phan tich chi tiet giac ngu tuan nay',
      'dem qua ngu duoc may tieng',
      'em ngủ có đủ không dạo này',
      'anh ngủ ngon không',
      'trung bình giờ ngủ',
      'tháng này mình ngủ ít hơn không',
      'giấc ngủ của tôi',
      'Sức khỏe: ngủ',
      'Suc khoe: gio ngu',
      'so với tuần trước giấc ngủ thay đổi thế nào',
      'Đêm qua mình ngủ bao lâu?',
      'hôm nay tôi ngủ đủ chưa',
    ],
    {steps}: [
      'hôm nay mình đi được bao nhiêu bước',
      'mục tiêu bước chân mình đạt bao nhiêu ngày',
      'hom nay minh di duoc bao nhieu buoc',
      'trung binh so buoc',
      'bước chân tuần này',
      'bước chân của anh',
      'Em đi bộ bao nhiêu',
      'Sức khỏe: bước',
      'suc khoe: di bo',
      'muc tieu buoc chan minh dat bao nhieu ngay',
      'dạo này tôi đi bộ thế nào',
      'Tuần này mình đi được mấy bước',
      'hôm nay mình đi được 5000 bước chưa',
    ],
    {rides}: [
      'tháng này mình đạp nhiều hơn tháng trước không',
      'thang nay minh dap nhieu hon thang truoc khong',
      'hôm nay mình đạp xe bao xa',
      'suc khoe: dap xe',
      'Sức khỏe: đạp',
      'chuyến đạp tuần này',
      'tôi đạp được bao nhiêu km',
      'hom nay minh dap duoc bao nhieu cay so',
      'tuan nay anh dap bao xa',
      'em đạp xe mấy lần',
      'trung bình đạp xe',
      'tuần này anh đạp mấy chuyến',
    ],
    HealthPart.values.toSet(): [
      'dạo này sức khỏe mình sao',
      'Sức khỏe:',
      'SỨC KHỎE: tổng quan',
      'dao nay suc khoe minh sao',
      'vận động tuần này',
      'suc khoe: xem giup',
    ],
    {sleep, steps}: ['tuần này mình ngủ và đi bộ thế nào'],
    {}: [
      'ngủ mấy tiếng là đủ',
      'các bước nấu phở',
      'bước tiếp theo là gì',
      'sức khỏe tài chính của mình',
      'nhắc mình ngủ sớm lúc 22 giờ',
      'đặt báo thức 6 giờ',
      'ghi nhớ giúp mình tuần này ngủ ít',
      'tháng này mình tiêu bao nhiêu',
      'cac buoc nau pho',
      'buoc tiep theo la gi',
      'ngu may tieng la du',
      'tuần này mình học ngữ pháp',
      'hôm nay mình cần đáp án',
      'hôm nay mình buộc dây giày',
      'dap',
      'ngu',
      'buoc',
      'mình ngu quá',
      'hom nay minh ngu qua',
      'đêm qua mình ngu quá',
      'mình ngu tiếng Anh',
      'toi ngu tieng phap',
      'hôm nay mình làm được bao nhiêu bước của kế hoạch',
      'chúc mình ngủ ngon nhé',
      'kể chuyện cho mình ngủ',
      'hôm nay mình cần sơn phòng ngủ',
      'con tôi ngủ thế nào',
      'bảo hiểm sức khỏe của anh',
      'hôm nay tôi đáp chuyến bay',
      'hôm nay mình cần bao nhiêu bước cài đặt',
      'mình làm bánh mất bao nhiêu bước',
      'tôi cần làm theo bao nhiêu bước',
      'chi 500k mua xe đạp hôm nay',
      'hôm nay mình đáp máy bay',
      'tháng này mình mua xe đạp hết bao nhiêu',
      'nhớ giúp mình giấc ngủ tuần này',
      'sân vận động mình đang ở đâu',
      'tuan nay minh hoc ngoai ngu',
      'bắt buộc mình phải đi làm hôm nay',
      'dap an cua toi',
      'ngon ngu cua minh',
      'mở nhạc ngủ cho mình hôm nay',
      'ghi nho giup minh tuan nay ngu it',
      'hôm nay sức khỏe pin ra sao',
      'mình muốn các bước cài app',
      'ngủ ngon nhé',
      'anh giải đáp giúp tôi',
      'nhắc mình đạp xe',
      'đặt lịch đi bộ hôm nay',
      'sức khỏe doanh nghiệp tháng này',
      'dịch sang tiếng Anh hôm nay tôi đi bộ',
      'hôm nay tiêu bao nhiêu tiền',
      'còn tuần trước thì sao',
      'còn thời tiết thì sao',
      'Sáng nay ăn phở 45k',
      'Vừa nhận lương 20 triệu',
      'Cho Nam vay 2,5 triệu',
      'chi 50.000 đ',
      'chi 50k và 70k',
      'Còn bao nhiêu tiền trong ví?',
      '/moneyflow nội dung riêng',
      'Z ơi mở nhạc',
      'nhắc uống 2 ly nước',
      'chuyển 500k',
      '/moneyflow chi năm nghìn',
      'Nhắc anh trả thẻ ngày 20',
    ],
  };
  for (final entry in cases.entries) {
    for (final input in entry.value) {
      test('Nhận câu · $input', () {
        if (entry.key.isNotEmpty) expect(mayAskHealth(input), isTrue);
        expect(
          healthQuestion(input, [], now)?.parts ?? <HealthPart>{},
          entry.key,
        );
      });
    }
  }
  List<ChatMessage> pair(String text, int seconds) => [
    for (final role in ChatRole.values)
      ChatMessage(
        role: role,
        private: true,
        content: role == ChatRole.user ? text : 'Trả lời mẫu',
        createdAt: now
            .subtract(Duration(seconds: seconds))
            .millisecondsSinceEpoch,
      ),
  ];
  final history = pair('giấc ngủ của mình', 600);
  for (final input in [
    'còn tuần trước',
    'thế còn tháng này',
    'vậy nên làm gì',
    'so với tuần trước thì sao',
    'vì sao',
    'tai sao lai it hon',
  ]) {
    test('Hỏi nối · $input', () {
      expect(healthQuestion(input, history, now)?.parts, {sleep});
      expect(
        healthQuestion(
          input,
          history,
          now.add(const Duration(milliseconds: 1)),
        ),
        isNull,
      );
      expect(healthQuestion(input, history.take(1).toList(), now), isNull);
    });
  }
  test('Nối chủ đề và chặn ngữ cảnh ngoài 3 cặp', () {
    final many = [
      ...history,
      for (var i = 3; i > 0; i--) ...pair('vậy thì sao', i),
    ];
    final next = healthQuestion('còn đạp xe', many, now)!;
    expect(next.parts, {rides});
    expect(next.history, hasLength(6));
    expect(healthQuestion('còn thời tiết thì sao', many, now), isNull);
    expect(
      healthQuestion('còn tháng này mình tiêu bao nhiêu', many, now),
      isNull,
    );
    expect(healthQuestion('còn mục tiêu thì sao', many, now)?.parts, {sleep});
    expect(healthQuestion('vậy còn tiền trong ví', many, now), isNull);
    expect(healthQuestion('vậy bản nhạc tuần trước', many, now), isNull);
    expect(healthQuestion('vậy giá cà phê', many, now), isNull);
    expect(healthQuestion('còn tuần này', many, now)?.parts, {sleep});
    expect(
      healthQuestion('hôm nay tôi đi bộ bao nhiêu', many, now)?.history,
      isEmpty,
    );
  });

  const groupA = [
    'mình đi ngủ đây',
    'chúc mình ngủ ngon nhé',
    'Z ơi mình đi ngủ đây, tối nay mệt quá',
    'mình buồn ngủ quá',
    'hôm nay mình không ngủ được, kể chuyện đi',
    'kể chuyện cho mình trước khi ngủ',
    'gợi ý phim cho mình xem trước khi ngủ',
    'viết cho mình bài thơ về giấc ngủ',
    'vợ mình ngủ ngáy thì làm sao',
    'con mèo của mình ngủ nhiều quá có sao không',
    'bạn mình đi bộ bao nhiêu bước một ngày',
    'mua cho mình cái đồ ngủ',
    'phòng ngủ của mình nên sơn màu gì',
    'thiết kế phòng ngủ cho mình',
    'thuốc ngủ mình uống được không',
    'chỉ mình 5 bước cài app',
    'mình cần mấy bước để làm bánh',
    'có bao nhiêu bước trong quy trình này',
    'so bước 1 và bước 2 giúp mình',
    'đường nào đạp xe đẹp cho mình cuối tuần',
    'xe đạp nào tốt cho mình',
    'luật xe đạp điện hôm nay',
    'gợi ý cung đường đi bộ cho mình ở Hà Nội',
    'chỗ nào đi bộ đẹp hôm nay',
    'tin tức sức khỏe hôm nay',
    'sức khỏe của ông mình dạo này yếu',
    'viết đơn xin nghỉ ốm vì sức khỏe của mình',
    'chúc sếp mình nhiều sức khỏe',
    'khám sức khỏe cho mình ở đâu',
    'bảo hiểm sức khỏe của mình',
    'cuộc vận động hôm nay',
    'trung bình một người ngủ bao nhiêu tiếng',
    'người Nhật đi bộ trung bình bao nhiêu bước',
    'đạp xe đốt bao nhiêu calo',
    'đi bộ từ Hồ Gươm đến Văn Miếu bao nhiêu km',
    'đạp xe Hà Nội Ba Vì bao nhiêu km',
    'xe đạp giá bao nhiêu',
    'tháng này đạp xe tốn bao nhiêu',
  ];
  for (final input in groupA) {
    test('A · $input', () {
      expect(healthQuestion(input, [], now), isNull);
      expect(healthQuestion(input, history, now), isNull);
    });
  }
  for (final input in moneyExamples) {
    test('B · $input', () {
      expect(healthQuestion(input, [], now), isNull);
      expect(healthQuestion(input, history, now), isNull);
      expect(MoneyCommand.parse(input), isNotNull);
    });
  }
  final groupC = {
    'sức khỏe thế nào': HealthPart.values.toSet(),
    'xem số liệu sức khỏe': HealthPart.values.toSet(),
    'tình hình sức khỏe': HealthPart.values.toSet(),
    'báo cáo sức khỏe tuần': HealthPart.values.toSet(),
    'thống kê giấc ngủ': {sleep},
    'phân tích bước chân': {steps},
    'bữa nay đi được mấy bước rồi': {steps},
    'tổng quãng đường đạp của mình': {rides},
  };
  for (final entry in groupC.entries) {
    for (final input in [entry.key, foldVietnamese(entry.key)]) {
      test('C · $input', () {
        expect(mayAskHealth(input), isTrue);
        expect(healthQuestion(input, [], now)?.parts, entry.value);
      });
    }
  }
  for (final input in [
    'tuần trước thì sao',
    'thế tuần trước thì sao',
    'vậy có ổn không',
    'như vậy có ít không',
  ]) {
    test('D · $input', () {
      expect(mayAskHealth(input), isTrue);
      final result = healthQuestion(input, history, now)!;
      expect(result.parts, {sleep});
      expect(result.history, history);
      expect(healthQuestion(input, [], now), isNull);
    });
  }
  for (final input in [
    'vậy à',
    'vậy nhé',
    'còn con mình thì sao',
    'con mình ngủ thế nào',
  ]) {
    test('D · $input', () {
      expect(healthQuestion(input, history, now), isNull);
    });
  }
  test('Chỉ nhận từ đúng dấu hoặc không dấu, đúng ý hỏi', () {
    for (final text in [
      'ảnh ngủ thế nào',
      'mình đi bộ hôm nay',
      'mình đi ngủ',
      'đi ngủ hôm qua',
      'hôm nay mình đạp xe',
      'kể chuyện đạp xe cho mình',
      'còn chuyện gì',
      'hom nay mua goi ngu 300k',
      'con minh ngu the nao',
      'còn phim tối qua thì sao',
      'vậy mình tiêu bao nhiêu',
      'đêm qua mình ngủ không được',
      'xe đạp của mình có tốt không',
      'hôm nay mình đi ngủ chưa',
      'mình đi bộ không',
      'ảnh đi bộ hôm nay mấy bước',
      'sao mình ngu quá',
      'vậy còn con tôi thì sao',
    ]) {
      expect(healthQuestion(text, history, now), isNull, reason: text);
    }
    for (final text in [
      'giấc ngủ đêm qua của mình',
      'thời lượng ngủ tuần này',
      'vậy còn tuần trước',
    ]) {
      expect(healthQuestion(text, history, now)?.parts, {sleep}, reason: text);
    }
    expect(
      healthQuestion(
        'Sức khỏe: hỏi theo cách riêng về giấc ngủ',
        [],
        now,
      )?.parts,
      {sleep},
    );
  });

  for (final n in [3, 4]) {
    test('Bước $n/7, thiếu ngày và hôm nay', () {
      final data = HealthData(
        states: {steps: 'ok'},
        goal: 2000,
        steps: {
          DateTime(2026, 12, 26): 9123,
          for (var i = 1; i <= n; i++) DateTime(2026, 12, 26 - i): 1000 * i,
          DateTime(2026, 12, 18): 8000,
        },
      );
      final text = summarizeHealth(data, now).text;
      expect(text, contains('9123 bước, chưa hết ngày'));
      final week = text.split('\n')[3];
      expect(
        week,
        contains('trung bình ${n == 3 ? 2000 : 2500} bước, có số $n/7'),
      );
      expect(week.contains('chưa đủ để so'), n == 3);
      expect(week, contains('đạt mục tiêu 2000 bước ${n - 1} ngày'));
      expect(text, contains('7 ngày trước đó: 8000'));
    });
  }
  test('Giờ thức dậy theo offset, bỏ giấc phụ và đếm sửa, thiếu đoạn', () {
    Sleep span(int hours, int end, int offset) => Sleep.fromMap({
      'id': hours,
      'startedAt': DateTime.utc(
        2026,
        12,
        25,
        end - hours,
      ).millisecondsSinceEpoch,
      'endedAt': DateTime.utc(2026, 12, 25, end).millisecondsSinceEpoch,
      'offset': offset * 3600000,
      'manual': true,
      'partial': true,
    });
    final result = summarizeHealth(
      HealthData(
        states: {sleep: 'on'},
        sleeps: [span(7, 23, 7), span(1, 30, 7), span(5, 3, -4)],
      ),
      now,
    );
    expect(result.text, contains('Đêm qua: 7 giờ'));
    expect(
      result.text,
      contains(
        'trung bình 6 giờ, có số 2/7 đêm, chưa đủ để so, thiếu 5 đêm, 2 đêm tự sửa, 2 đêm máy thiếu đoạn',
      ),
    );
    expect(result.text, isNot(contains('2026')));
  });
  test('Giấc máy đoán quá 14 giờ coi như không có số liệu', () {
    Sleep span(int hours, bool manual) => Sleep(
      id: 1,
      start: DateTime.utc(2026, 12, 25, 8 - hours),
      end: DateTime.utc(2026, 12, 25, 8),
      offset: const Duration(hours: 7),
      manual: manual,
      partial: false,
    );
    HealthSummary ask(Sleep value) => summarizeHealth(
      HealthData(states: {sleep: 'on'}, sleeps: [value]),
      now,
    );
    expect(ask(span(20, false)).text, isEmpty);
    expect(ask(span(20, false)).notice, 'Giờ ngủ chưa có số liệu.');
    expect(ask(span(16, true)).text, contains('trung bình 16 giờ'));
  });
  test('Mép 7 ngày chuyến đã lưu, không suy đoán khi thiếu', () {
    SavedRide ride(int day, double km) => (
      start: DateTime.utc(2026, 12, day),
      km: km,
      duration: const Duration(minutes: 25),
    );
    final result = summarizeHealth(
      HealthData(
        states: {rides: 'ok'},
        rides: [ride(20, 12), ride(19, 23), ride(26, 1)],
      ),
      now,
    );
    expect(result.text, contains('7 ngày qua: 2 chuyến, 13.00 km, 50 phút'));
    expect(result.text, contains('trung bình 6.50 km/chuyến'));
    expect(result.text, contains('7 ngày trước đó: 1 chuyến, 23.00 km'));
    final empty = summarizeHealth(
      const HealthData(
        states: {rides: 'ok', steps: 'foreground', sleep: 'off'},
      ),
      now,
    );
    expect(empty.text, isEmpty);
    expect(empty.notice, contains('không ghi chuyến nào'));
    expect(
      empty.notice,
      contains('Mở app Z rồi hỏi lại để mình đọc bước chân'),
    );
    expect(empty.notice, contains('chưa bật'));
  });
}
