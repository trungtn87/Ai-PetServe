part of 'plan.dart';

/// Ngày của lời nhắc một lần: "thứ 7 này", "thứ 2 tuần sau", "ngày kia",
/// "3 ngày nữa". Ngày nào chưa chắc thì hỏi lại chứ không lấy hôm nay.
abstract final class Days {
  static const unclear =
      'Z chưa rõ ngày nhắc. Nói rõ ngày, ví dụ “Nhắc họp nhóm 9 giờ sáng thứ 2 tuần sau”.';
  static const _names = ['hai', 'ba', 'tư', 'năm', 'sáu', 'bảy'];
  static const _part = Phrases._part;

  static final _weekday = RegExp(
    '(?<=^|[ ,])(?:(?<!ăn )$_part )?(?:vào )?(?:ngày )?'
    // "Viên thứ hai" là số thứ tự, không phải ngày.
    r'(?<!(?:lần|viên|liều|mũi|bài|tập|đợt|tầng|người|con|cái|câu|chương|phần|số) )'
    r'(?:thứ (hai|ba|tư|năm|sáu|bảy|[2-7])|(chủ nhật))'
    r'(?: (?:của )?(này|tới|sau|tuần này|tuần sau|tuần tới|tuần kế))?(?=[ ,]|$)',
  );
  static final _after = RegExp(
    '(?<=^|[ ,])(?:(?<!ăn )$_part )?ngày (?:kia|mốt)(?=[ ,]|\$)|'
    '(?<=^|[ ,])(?<!ăn )$_part mốt(?=[ ,]|\$)',
  );
  static final _count =
      '(?:\\d{1,3}|${Planner._twoDigits}|${Planner._digit})';
  static final _later = RegExp(
    '(?<=^|[ ,])(?:sau ($_count) (ngày|tuần|tháng)|($_count) (ngày|tuần|tháng) nữa)(?=[ ,]|\$)',
  );
  static final _monthDay = RegExp(
    r'(?<=^|[ ,])(?:vào )?ngày (\d{1,2}) tháng (này|sau|tới)(?=[ ,]|$)',
  );
  static final _vague = RegExp(
    r'(?<=^|[ ,])(?:(?:đầu |giữa |cuối )?(?:tuần|tháng|năm) (?:sau|tới)|'
    r'(?:đầu|giữa|cuối) (?:tuần|tháng|năm)(?: này)?|'
    r'(?:vài|mấy|ít) (?:ngày|hôm|bữa)(?: nữa)?)(?=[ ,]|$)',
  );

  // "Ngày 15 tháng 2" là một ngày trọn vẹn, không phải ngày 15 tháng này.
  static final _written = RegExp(
    r'(?<=^|[ ,])ngày (\d{1,2}) tháng (\d{1,2})(?: năm (\d{4}))?(?=[ ,]|$)',
  );
  static final _spoken = RegExp(
    '(?<=ngày |tháng )(?:${Planner._twoDigits}|${Planner._digit})(?=[ ,]|\$)',
  );
  static String written(String text) =>
      (RegExp(r'ngày \S+(?: \S+){0,2} tháng ').hasMatch(text)
              ? text.replaceAllMapped(_spoken, Planner._numberValue)
              : text)
          .replaceAllMapped(
            _written,
            (m) => 'ngày ${m[1]}/${m[2]}${m[3] == null ? '' : '/${m[3]}'}',
          )
          // "Thứ 7 ngày 9": ngày là đủ, thứ không thuộc tên việc.
          .replaceAll(_besideDay, '');
  static final _besideDay = RegExp(
    r'(?<=^|[ ,])(?<!(?:mỗi|hàng|hằng) )(?:thứ (?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật),? (?=ngày \d)',
  );

  // "Chị Mai" là tên người, không phải ngày mai.
  static final _nameMai = RegExp(
    r'(?<=(?:^| )(?:chị|cô|bé|bác|dì|thím) )mai(?=[ ,]|$)',
  );
  static const _joiner = '\u2060';
  static String hideNames(String text) =>
      text.replaceAll(_nameMai, 'mai$_joiner');
  static String showNames(String text) => text.replaceAll(_joiner, '');

  static int _number(String words) =>
      int.tryParse(words) ??
      int.parse(
        words.replaceAllMapped(
          RegExp('^${Planner._twoDigits}\$|^${Planner._digit}\$'),
          Planner._numberValue,
        ),
      );

  /// [said] là phần chữ chỉ ngày, để bỏ khỏi tên việc. [rolls] cho biết được
  /// dời thêm một tuần nếu giờ đó hôm nay đã qua.
  static ({DateTime? day, String? issue, RegExp? said, bool rolls}) read(
    String text,
    DateTime now,
  ) {
    DateTime shift(int days) => DateTime(now.year, now.month, now.day + days);
    ({DateTime? day, String? issue, RegExp? said, bool rolls}) at(
      DateTime day,
      RegExp said, {
      bool rolls = false,
    }) => (day: day, issue: null, said: said, rolls: rolls);
    ({DateTime? day, String? issue, RegExp? said, bool rolls}) ask(
      String issue,
    ) => (day: null, issue: issue, said: null, rolls: false);

    if (_monthDay.firstMatch(text) case final m?) {
      final day = int.parse(m[1]!);
      final date = DateTime(now.year, now.month + (m[2] == 'này' ? 0 : 1), day);
      if (day < 1 || date.day != day) return ask('Ngày nhắc không hợp lệ.');
      return at(date, _monthDay);
    }
    if (_weekday.firstMatch(text) case final m?) {
      final number = int.tryParse(m[1] ?? '');
      final weekday = m[2] != null
          ? DateTime.sunday
          : number != null
          ? number - 1
          : _names.indexOf(m[1]!) + 1;
      final week = m[3] ?? '';
      if (week == 'sau' || week.startsWith('tuần') && week != 'tuần này') {
        return at(shift(7 + weekday - now.weekday), _weekday);
      }
      if (week == 'tuần này') {
        return weekday < now.weekday
            ? ask('Ngày đó trong tuần này đã qua. Bạn muốn nhắc ngày nào?')
            : at(shift(weekday - now.weekday), _weekday);
      }
      final ahead = (weekday - now.weekday) % 7;
      return at(
        shift(ahead == 0 && week == 'tới' ? 7 : ahead),
        _weekday,
        rolls: ahead == 0,
      );
    }
    if (_after.hasMatch(text)) return at(shift(2), _after);
    if (_later.firstMatch(text) case final m?) {
      final count = _number(m[1] ?? m[3]!);
      switch (m[2] ?? m[4]) {
        case 'ngày':
          return at(shift(count), _later);
        case 'tuần':
          return at(shift(count * 7), _later);
        default:
          final last = DateTime(now.year, now.month + count + 1, 0).day;
          return at(
            DateTime(
              now.year,
              now.month + count,
              now.day > last ? last : now.day,
            ),
            _later,
          );
      }
    }
    if (_vague.hasMatch(text)) return ask(unclear);
    return (day: null, issue: null, said: null, rolls: false);
  }
}
