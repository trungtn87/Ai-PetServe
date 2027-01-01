part of 'plan.dart';

/// Đưa cách nói thường ngày về câu mẫu mà phần nhận lệnh đã hiểu. Chỉ đổi cách
/// viết lệnh, không tự thêm giờ, ngày hay số lượt người dùng chưa nói.
abstract final class Phrases {
  static const _me = r'(?:mình|tôi|anh|em)';
  static const _each = r'(?:mỗi|hàng|hằng)';
  static const _part = r'(?:sáng|trưa|chiều|tối|đêm)';

  // "Lên lịch nhắc", "đặt giúp mình một lời nhắc", "cài giờ nhắc nhở".
  static final _create = RegExp(
    r'(?<=^| )(?:lên|đặt|tạo|thêm|cài|hẹn|lập)(?: (?:cho|giúp) '
    '$_me'
    r')?(?: (?:một|1|cái|lịch|lời|việc|giờ|hẹn))* nhắc(?: nhở)?(?= |$)|(?<=^| )nhắc nhở(?= |$)',
  );
  static final _edit = RegExp(
    r'^(hủy|sửa|hoãn|dừng) (?:(?:cái|lịch|lời) )+nhắc(?= )',
  );
  static final _polite = RegExp(
    r'^(?:(?:hãy|nhớ|nhờ|giúp|làm ơn|vui lòng|cho|muốn|cần|bạn|z|'
    '$_me'
    r'),? )+(?=nhắc )',
  );
  // "Hẹn 9 giờ nhắc mình" là lúc 9 giờ, không phải 9 giờ nữa.
  static final _timer = RegExp(
    r'^(?:hẹn|hẹn giờ|đặt|đếm ngược) (?!\d+ giờ)(?:sau )?(\d+) (phút|giờ|tiếng|giây)(?: nữa)?,? (?:thì |rồi |để )?nhắc ',
  );
  // "Lên lịch họp 9 giờ sáng mai" là lời nhắc. "Lên lịch học 1 giờ mỗi ngày"
  // là nhờ soạn lịch, nên cần thấy rõ một thời điểm.
  static final _schedule = RegExp(
    r'^(?:lên|đặt|tạo|thêm|hẹn) lịch (?!âm|trình)|^báo (?!.*(?:thời tiết|giá|tin tức|tỷ số|kết quả))(?:cho )?'
    '$_me'
    r' (?:biết )?',
  );
  static final _moment = RegExp(
    r'(?:^| )(?:lúc|vào) \d{1,2}(?! (?:(?:hàng|hằng|mỗi) )?tháng)(?= |:|h|$)|'
    r'\d(?: giờ| ?h\d{0,2}|:\d\d)(?: \d{1,2})? '
    '$_part'
    r'(?= |$)|(?:^| )(?:mai|hôm nay)(?= |$).*\d ?(?:giờ|h|:)|'
    r'\d ?(?:giờ|h|:).* (?:mai|hôm nay)(?= |$)|sau \d+ (?:phút|giờ|giây)',
  );

  static final _swaps = <(RegExp, String Function(Match))>[
    (RegExp(r'(?<=^| )(?:mọi|từng) (?=ngày|' '$_part)'), (_) => 'mỗi '),
    (RegExp(r'(?<=^| )ngày nào(?: cũng)?(?= |$)'), (_) => 'mỗi ngày'),
    (
      RegExp('(?<=^| )($_part) nào(?: cũng)?(?= |\$)'),
      (m) => 'mỗi ${m[1]}',
    ),
    (RegExp('(?<=^| )$_each buổi (?=$_part)'), (_) => 'mỗi '),
    (
      RegExp(
        r'(?<=^| )(thứ (?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật) '
        '$_each'
        r' tuần(?= |$)',
      ),
      (m) => 'mỗi ${m[1]}',
    ),
    (
      RegExp(
        r'(?<=^| )(?:vào ngày|ngày|vào) (\d{1,2}) '
        '$_each'
        r' tháng(?= |$)',
      ),
      (m) => 'mỗi tháng ngày ${m[1]}',
    ),
    (
      RegExp(
        r'(?<=^| )(?:vào )?(?:ngày )?(\d{1,2}/\d{1,2}) '
        '$_each'
        r' năm(?= |$)',
      ),
      (m) => 'mỗi năm ngày ${m[1]}',
    ),
  ];

  // "Vào 23 hàng ngày", "lúc 7 sáng". Số sau "vào" cũng có thể là ngày trong
  // tháng, nên chỉ coi là giờ khi có buổi hoặc câu lặp theo ngày, theo thứ.
  static final _hour = RegExp(
    r'(?<=^| )(vào lúc|lúc|vào) (\d{1,2})(?= (.*)$|$)',
  );
  static final _hourPart = RegExp(
    r'(?<=^| )(\d{1,2})(?= '
    '$_part'
    r'(?: |$))',
  );
  static final _daily = RegExp(
    '(?:^| )$_each (?:ngày|$_part|thứ|chủ nhật)(?= |\$)',
  );

  // "Vào hai mươi ba hàng ngày", "lúc bảy sáng": số chưa đi kèm chữ giờ.
  static final _spokenHour = RegExp(
    '(?<=(?:^| )(?:lúc|vào) )${Planner._twoDigits}(?= |\$)|'
    '(?<=(?:^| )lúc )${Planner._digit}(?= $_part|\$)',
  );

  static String _hours(String line) {
    if (Planner.clock.hasMatch(line) || Planner._relative.hasMatch(line)) {
      return line;
    }
    String hour(Match m, int group, String lead) =>
        int.parse(m[group]!) > 23 ? m[0]! : '$lead${m[group]} giờ';
    final spoken = line.replaceFirstMapped(_hourPart, (m) => hour(m, 1, ''));
    if (spoken != line) return spoken;
    return line.replaceFirstMapped(_hour, (m) {
      final next = m[3] ?? '';
      final clear =
          next.isEmpty ||
          RegExp('^(?:$_each|$_part|mai|ngày mai|hôm nay|nhắc|thì|nhé|nha)(?: |\$)')
              .hasMatch(next);
      return clear && (m[1] != 'vào' || _daily.hasMatch(line))
          ? hour(m, 2, '${m[1]} ')
          : m[0]!;
    });
  }

  static String reminder(String input) {
    var line = input
        .replaceFirstMapped(_edit, (m) => '${m[1]} nhắc')
        .replaceAll(_create, 'nhắc')
        .replaceFirst(_polite, '');
    line = line.replaceFirstMapped(
      _timer,
      (m) => 'sau ${m[1]} ${m[2] == 'tiếng' ? 'giờ' : m[2]} nhắc ',
    );
    if (!line.contains('nhắc') && _moment.hasMatch(line)) {
      line = line.replaceFirst(_schedule, 'nhắc ');
    }
    if (!RegExp(r'(?:^| )nhắc(?: |$)').hasMatch(line) || _lunarIntent(line)) {
      return line;
    }
    line = line.replaceAllMapped(_spokenHour, Planner._numberValue);
    // "Thứ 2 đến thứ 6 hàng tuần" phải giữ nguyên để Z báo chưa nhắc nhiều thứ.
    if (!Planner._multipleWeekdays.hasMatch(line)) {
      for (final (pattern, swap) in _swaps) {
        line = line.replaceAllMapped(pattern, swap);
      }
    }
    return _hours(line);
  }

  /// Lặp theo khoảng giờ. Nhắc việc chỉ lặp theo ngày, thứ, tháng và năm.
  static final interval = RegExp(
    r'(?:^| )(?:(?:cứ )?(?:mỗi|cách)|cứ(?= \d+ (?:tiếng|phút))) \d+ (?:tiếng|phút|giờ)(?! (?:sáng|trưa|chiều|tối|đêm|mỗi|hàng|hằng))(?= |$)|\d+ (?:tiếng|phút|giờ) (?:một|1) lần(?= |$)',
  );

  // ---- Đếm ngược, trên chữ đã bỏ dấu ----

  static const _unit = r'(?:gio|tieng|phut|giay|h|p|s)(?![a-z])(?: ruoi)?';
  static const _span =
      '(?:\\d+ ?$_unit(?:(?: va)? \\d+ ?$_unit)*|nua (?:gio|tieng|phut)(?![a-z]))';
  static const _turn = r'(?:luot|lan|vong|hiep|set|round)(?![a-z])';
  static const _count =
      r'(?:\d+|(?!lam )(?:(?:mot|hai|ba|bon|tu|nam|lam|sau|bay|tam|chin|muoi) )*(?:mot|hai|ba|bon|tu|nam|lam|sau|bay|tam|chin|muoi))';
  static final _head = RegExp(
    r'^(?:(?:hay|giup|nho|lam on|vui long|cho|muon|can|z|minh|toi|anh|em) )*'
    r'((?:tao|dat|bat|mo|chay|khoi dong|bat dau|lam|cai|hen|thiet lap|len|them)'
    r'(?: (?:cho|giup) (?:minh|toi|anh|em))? (?:(?:mot|1|cai|lich|bo|dong ho) )*)?'
    r'(?:(?:bo|dong ho) )?(?:dem nguoc|dem gio|hen gio|dem thoi gian|timer|bo dem|dem(?= \d+ ?(?:phut|giay|p|s)(?![a-z])))(?= |$)',
  );
  // "8 lượt đếm ngược 15 phút", "15 phút đếm ngược".
  static final _late = RegExp(
    '^((?:(?:$_count $_turn|x ?\\d+|$_span),? ?)+)dem nguoc(?= |\$)',
  );
  static final _noRest = RegExp(
    '(?<= |^)khong (?:can |co )?nghi(?: giua(?: cac)?(?: $_turn)?)?(?= |\$)',
  );
  static final _rest = RegExp(
    '(?<= |^)(?:giai lao|nghi)(?: (?:giua|cac|moi|la|$_turn))* ($_span)'
    '(?: giua(?: cac| moi)?(?: $_turn)?)?(?= |\$)',
  );
  static final _rounds = RegExp(
    '(?<= |^)(?:(?:x ?|nhan )(\\d+)(?: $_turn)?|($_count) $_turn)(?= |\$)',
  );
  static final _again = RegExp(r'(?:^| )(?:lien tuc|lien tiep|lap)(?= |$)');
  static final _filler = RegExp(
    r'(?<= |^)(?:ngay bay gio|ngay lap tuc|bay gio|luon|(?:cho|giup) (?:minh|toi|anh|em)|'
    r'lien tuc|lien tiep|lap di lap lai|lap(?: lai)?|moi '
    '$_turn'
    r'|trong(?: vong)?|tong(?: cong)?|sau(?: do)?|roi|va|la|voi|thoi (?:gian|luong)|'
    r'khoang|co|dai|lam|chay|tu dong|nua|gom|tat ca|cac '
    '$_turn'
    r')(?= |$)',
  );

  static final _purpose = RegExp(r'^(?:de|cho) [a-z]+(?: [a-z]+)*$');
  static final _question = RegExp(
    r'(?:^| )(?:la gi|the nao|nhu nao|tai sao|vi sao|lam sao|cach|bang|trong (?:excel|python|web|app)|khong|nao|gi)(?= |$)',
  );

  /// Câu nhờ tạo bộ đếm nhưng có chữ Z chưa hiểu, ví dụ "đến 23 giờ".
  static bool asksCountdown(String folded) =>
      _head.firstMatch(folded)?[1] != null && !_question.hasMatch(folded);

  /// Null khi không phải câu đếm ngược hoặc còn chữ Z chưa hiểu, để câu đó đi
  /// tiếp chứ không chạy sai. [seconds] rỗng khi chưa nói thời lượng.
  static ({
    bool create,
    int? seconds,
    String? count,
    int? rest,
    bool again,
  })?
  countdown(String folded, int? Function(String) seconds) {
    var line = folded
        .replaceAll(RegExp(r'[,.](?!\d)\s*'), ' ')
        .replaceAllMapped(RegExp(r'(\d) ?ph(?![a-z])'), (m) => '${m[1]} phut')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final head = _head.firstMatch(line);
    final trailing = head == null ? _late.firstMatch(line) : null;
    if (head == null && trailing == null) return null;
    line = head != null
        ? line.substring(head.end).trim()
        : '${trailing![1]} ${line.substring(trailing.end)}'.replaceAll(
            RegExp(r'\s+'),
            ' ',
          );
    String? take(RegExp pattern, String? Function(RegExpMatch) read) {
      final found = pattern.firstMatch(line);
      if (found == null) return null;
      line = line.replaceRange(found.start, found.end, ' ');
      return read(found);
    }

    final again = _again.hasMatch(line);
    take(_noRest, (_) => null);
    final rest = take(_rest, (m) => m[1]);
    final count = take(_rounds, (m) => m[1] ?? m[2]);
    final work = take(RegExp('(?<= |^)$_span(?= |\$)'), (m) => m[0]);
    line = line.replaceAll(_filler, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    // "Đếm ngược 15 phút để luộc trứng": phần mục đích không đổi thời lượng.
    if (line.isNotEmpty && (work == null || !_purpose.hasMatch(line))) {
      return null;
    }
    final length = work == null ? null : seconds(work);
    final pause = rest == null ? 0 : seconds(rest);
    if (work != null && length == null || pause == null) return null;
    return (
      create: head?[1] != null,
      seconds: length,
      count: count,
      rest: rest == null ? null : pause,
      again: again,
    );
  }
}
