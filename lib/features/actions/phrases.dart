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

  // "Xóa lịch nhắc gọi mẹ", "đánh dấu xong việc gọi mẹ", "dời nhắc gọi mẹ sang
  // 10 giờ" là cùng việc với câu mẫu hủy, xong và sửa.
  static const _begin = r'(?:^|(?<=(?:,|;| và| rồi) ))';
  static final _tasks = <(RegExp, String Function(Match))>[
    (
      RegExp(
        '$_begin(?:xóa|bỏ|tắt|ngừng|ngưng)(?: (?:cái|lịch|lời|việc))* nhắc(?: nhở)? (?=\\S)',
      ),
      (_) => 'hủy nhắc ',
    ),
    (RegExp('$_begin(?:xóa|bỏ) (?:cái )?việc (?=\\S)'), (_) => 'hủy việc '),
    (
      RegExp('^(?:đừng|không|thôi|khỏi) (?:cần )?nhắc (?:$_me )?(.+) nữa\$'),
      (m) => 'hủy nhắc ${m[1]}',
    ),
    (
      RegExp(
        '$_begin(?:(?:đánh dấu|tick)(?: là)?(?: đã)? (?:xong|hoàn thành|hoàn tất)(?: (?:cái )?việc)?|'
        r'(?:đã )?(?:hoàn thành|hoàn tất|làm xong|xong) (?:cái )?việc) (?=\S)',
      ),
      (_) => 'xong việc ',
    ),
    (
      RegExp(
        r'^(?:đánh dấu|tick) (?:việc )?(.+?)(?: là)?(?: đã)? (?:xong|hoàn thành)$',
      ),
      (m) => 'xong việc ${m[1]}',
    ),
    (
      RegExp(
        r'^(?:dời|đổi|chuyển|lùi|sửa giờ)(?: (?:giờ|lịch|lời|cái))* (nhắc|việc)(?: nhở)? '
        r'(?!(?:đó|ấy|này)(?: |$))(.+) (?:sang|thành|đến|tới|qua|lúc) (?=.*(?:\d|mai|hôm nay|thứ |chủ nhật|ngày ))',
      ),
      (m) => 'sửa ${m[1]} ${m[2]} sang ',
    ),
    // "Dời gọi mẹ sang 8 giờ tối mai", không cần chữ việc.
    (
      RegExp(
        r'^(?:dời|lùi) (?:lịch )?(?!(?:giờ|lịch|lời|cái|việc|nhắc|báo thức|đó|ấy|này)(?: |$))(.+?) '
        r'(?:sang|đến|tới|qua) (?=(?:lúc |sáng |trưa |chiều |tối )*(?:\d|mai|thứ |chủ nhật|ngày ))',
      ),
      (m) => 'sửa việc ${m[1]} sang ',
    ),
    (
      RegExp(r'^(?:thêm|tạo) (?:một )?việc (?!nhắc)(?=\S)'),
      (_) => 'nhắc ',
    ),
  ];

  // "Sáng mai 6 giờ gọi mình dậy" cần chuông, "10 phút nữa báo mình" thì không.
  static final _wake = RegExp(
    '(?<=^| )(?:(?:gọi|đánh thức|kêu|dựng|báo) $_me (?:thức )?dậy|đánh thức $_me)(?= |\$)',
  );
  static final _tell = RegExp(
    '(?<=^| )(?:báo|kêu) (?:cho )?$_me(?: biết)?(?: là)?(?= |\$)',
  );
  static final _news = RegExp(
    r'thời tiết|(?:^| )giá(?= |$)|tin tức|tỷ số|kết quả',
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
    var line = input;
    for (final (pattern, swap) in _tasks) {
      line = line.replaceFirstMapped(pattern, swap);
    }
    line = line
        .replaceFirstMapped(_edit, (m) => '${m[1]} nhắc')
        .replaceAll(_create, 'nhắc')
        .replaceFirst(_polite, '');
    line = line.replaceFirstMapped(
      _timer,
      (m) => 'sau ${m[1]} ${m[2] == 'tiếng' ? 'giờ' : m[2]} nhắc ',
    );
    if (!line.contains('nhắc') && _moment.hasMatch(line)) {
      if (_wake.hasMatch(line)) {
        line = line.replaceFirst(_wake, 'nhắc thức dậy');
        if (!line.contains('chuông')) line = '$line có chuông';
      }
      line = line.replaceFirst(_schedule, 'nhắc ');
      if (!line.contains('nhắc') && !_news.hasMatch(line)) {
        line = line
            .replaceFirst(_tell, 'nhắc')
            .replaceFirst(RegExp(r'nhắc$'), 'nhắc đến giờ');
      }
    }
    if (!RegExp(r'(?:^| )nhắc(?: |$)').hasMatch(line) || _lunarIntent(line)) {
      return line;
    }
    line = line
        .replaceAllMapped(_spokenHour, Planner._numberValue)
        .replaceAllMapped(_thisPart, (m) => '${m[1]} hôm nay');
    // "Thứ 2 đến thứ 6 hàng tuần" phải giữ nguyên để Z báo chưa nhắc nhiều thứ.
    if (!Planner._multipleWeekdays.hasMatch(line)) {
      for (final (pattern, swap) in _swaps) {
        line = line.replaceAllMapped(pattern, swap);
      }
    }
    return _hours(line);
  }

  // "Tối nay" là tối hôm nay.
  static final _thisPart = RegExp('(?<=^| )($_part) nay(?= |,|\$)');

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
    r'(?:(?:bo|dong ho) )?(?:dem nguoc|dem gio|hen gio|dem thoi gian|timer|bo dem|pomodoro|(?:bam|dat|canh) gio(?= \d)|canh(?= \d+ ?(?:phut|giay|gio|tieng|p|s|h)(?![a-z]))|dem(?= \d+ ?(?:phut|giay|p|s)(?![a-z])))(?= |$)',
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
  // "Đếm ngược 7 phút luộc trứng": tên việc đứng ngay cạnh thời lượng. Chữ chỉ
  // mốc giờ, điều kiện hoặc thay đổi thì để hỏi lại.
  static final _named = RegExp(
    r'^(?!.*(?:^| )(?:den|toi|luc|truoc|sau|moi|hang|ngay|gio|phut|giay|nghi|nua|it|hon|rut|them|bot|hay|hoac|xong|khong|neu|khi|dung|cho|tat|mo|bat|phat|gui|dem|nhac|xoa|huy|tai|giup|truong hop|lan|luot|hiep|set|vong|bao|may|gi|nao|mai|nay)(?= |$))[a-z]+(?: [a-z]+){0,4}$',
  );
  static final _joined = RegExp(r'(?:^| )(?:roi|va|thi|sau do)(?= |$)');
  // "1h30", "1 giờ 30". Với "hẹn giờ 7 giờ 30" thì có thể là lúc 7 giờ 30.
  static final _halves = RegExp(
    '(?<!hen gio )(?<= |^)(\\d{1,2}) ?(?:gio|tieng|h) ?(\\d{1,2})(?= |\$)(?! (?:$_unit|$_turn))',
  );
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
        .replaceAllMapped(_halves, (m) => '${m[1]} gio ${m[2]} phut')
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
    final alone = !_joined.hasMatch(line);
    line = line.replaceAll(_filler, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    // "Đếm ngược 15 phút để luộc trứng": phần mục đích không đổi thời lượng.
    if (line.isNotEmpty &&
        (work == null ||
            !_purpose.hasMatch(line) &&
                !(head != null && alone && _named.hasMatch(line)))) {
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
