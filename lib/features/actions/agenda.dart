part of 'plan.dart';

/// Câu hỏi về các việc đã đặt: hôm nay, ngày mai, tuần này hoặc tất cả. Lịch nằm
/// trên máy nên AI không trả lời được câu này.
enum AgendaSpan {
  today('Hôm nay còn việc gì?'),
  tomorrow('Việc ngày mai'),
  after('Việc ngày kia'),
  week('Việc tuần này'),
  nextWeek('Việc tuần sau'),
  all('Các việc đang chờ');

  const AgendaSpan(this.label);
  final String label;

  /// Khoảng ngày theo giờ trên máy. Null khi không giới hạn.
  (DateTime, DateTime)? range(DateTime now) {
    DateTime day(int n) => DateTime(now.year, now.month, now.day + n);
    final monday = 1 - now.weekday;
    return switch (this) {
      today => (day(0), day(1)),
      tomorrow => (day(1), day(2)),
      after => (day(2), day(3)),
      week => (day(0), day(monday + 7)),
      nextWeek => (day(monday + 7), day(monday + 14)),
      all => null,
    };
  }

  static const _day =
      r'(hôm nay|(?:ngày )?mai|ngày kia|ngày mốt|tuần này|tuần sau|tuần tới)';
  static const _who = r'(?:(?:của )?(?:mình|tôi|anh|em) )?';
  static const _thing =
      r'(?:việc cần làm|việc|lịch trình|lịch nhắc|lời nhắc|nhắc việc|nhắc nhở|lịch)';
  static final _polite = RegExp(
    r'^(?:z(?: ơi)?,? |cho (?:mình|tôi|anh|em) (?:biết|hỏi) )+',
  );
  static final _tail = RegExp(r'(?: (?:nhỉ|vậy|thế|nhé|nha|ạ|z|đấy|đó))+$');
  static final _asks = [
    // "Hôm nay mình còn việc gì không", "mai có lịch gì".
    RegExp(
      '^$_day,? $_who(?:(?:còn|có|phải làm|cần làm) )*(?:những |các )?$_thing'
      r' (?:gì|nào)(?: (?:phải|cần) làm)?(?: nữa)?(?: không)?$',
    ),
    RegExp('^$_day,? $_who(?:còn|có) $_thing(?: nữa)? không\$'),
    // "Còn việc gì hôm nay", "mình có lịch gì ngày mai không".
    RegExp(
      '^$_who(?:(?:còn|có) )(?:những |các )?$_thing (?:gì|nào)'
      '(?: (?:phải|cần) làm)?(?: trong)? $_day(?: không)?\$',
    ),
    RegExp('^$_thing $_day(?: (?:thế nào|ra sao|có gì|là gì))?\$'),
    // "Tuần sau có gì", "mai mình có gì không".
    RegExp('^$_day,? $_who(?:còn |có )gì(?: không)?\$'),
  ];
  static final _show = RegExp(
    '^(?:xem|liệt kê|đọc|cho $_me xem)(?: lại)? '
    '(?:(?:tất cả|toàn bộ|hết|các|những|danh sách) )*$_thing'
    r'(?: (?:đang chờ|sắp tới|đã đặt|của (?:mình|tôi|anh|em)))*'
    '(?: (?:trong )?$_day)?\$',
  );
  static const _me = r'(?:mình|tôi|anh|em)';
  static final _left = RegExp(
    '^$_who(?:còn việc (?:gì|nào)(?: nữa)?(?: không)?|danh sách việc)\$',
  );

  static AgendaSpan _of(String? day) => switch (day) {
    null => all,
    'hôm nay' => today,
    'ngày kia' || 'ngày mốt' => after,
    'tuần này' => week,
    'tuần sau' || 'tuần tới' => nextWeek,
    _ => tomorrow,
  };

  /// [line] đã qua [Planner.normalize].
  static AgendaSpan? read(String line) {
    final text = line.replaceFirst(_polite, '').replaceFirst(_tail, '');
    for (final ask in _asks) {
      if (ask.firstMatch(text) case final m?) return _of(m[1]);
    }
    if (_show.firstMatch(text) case final m?) return _of(m[1]);
    return switch (_left.firstMatch(text)?[0]) {
      null => null,
      final found => found.endsWith('danh sách việc') ? all : today,
    };
  }
}

/// Lần nhắc kế tiếp của [row] nằm trong khoảng [from] đến [until]. Việc lặp hằng
/// ngày chưa reo hôm nay vẫn có mặt ở ngày mai.
DateTime? occurrence(Json row, DateTime from, DateTime until, DateTime now) {
  final value = row['next_at'] ?? row['at'];
  if (value is! int ||
      row.containsKey('next_at') && row['next_at'] == null ||
      row['one_shot_missed_at'] != null) {
    return null;
  }
  final at = DateTime.fromMillisecondsSinceEpoch(value);
  if (at.isAfter(now) && !at.isBefore(from) && at.isBefore(until)) return at;
  if (!at.isBefore(from) || row['rule'] == null || row['rule'] == 'once') {
    return null;
  }
  final clock = RegExp(r'^(\d{2}):(\d{2})').firstMatch('${row['local_time']}');
  final next = nextTaskPreview(
    from.subtract(const Duration(milliseconds: 1)),
    DateTime(
      2000,
      1,
      1,
      clock == null ? at.hour : int.parse(clock[1]!),
      clock == null ? at.minute : int.parse(clock[2]!),
    ),
    storedRule(row),
  );
  return next != null && next.isAfter(now) && next.isBefore(until)
      ? next
      : null;
}
