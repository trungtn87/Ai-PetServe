part of 'plan.dart';

/// Recognize phone commands without effects. Routing, card edits and session
/// checks live with the planner and runner, outside this reusable reader.
abstract final class OfflineCommands {
  static final _prefix = RegExp(r'^z\s+oi[,:!\s]+', caseSensitive: false);
  static String stripGreeting(String text) =>
      InterpreterMode.command(text.trim().replaceFirst(_prefix, ''));

  // Closing words are part of the tone, not of a duration or an action. Song
  // titles are read before these words are removed.
  static final _closing = RegExp(
    r'(?:\s+(?:nhé|nha|nhá|nhe|đi|di|với|voi|ạ|gi[uú]p (?:mình|minh|tôi|toi|anh|em)))+[.!?\s]*$',
    caseSensitive: false,
  );
  static String _plain(String text) => text.replaceFirst(_closing, '');

  static String _fold(String text) => foldVietnamese(Planner.normalize(text));
  static final _intent = RegExp(
    r'(?:^|[^a-z0-9])(?:dem nguoc|hen gio|bo dem|bat dau dem|bao thuc|'
    r'(?:mo|phat|bat|dung|tat|tiep tuc) (?:nhac|bai)|tam dung|'
    r'bai (?:truoc|sau|tiep theo)|chuyen bai|phat ngau nhien|nghe tiep|phat tiep|'
    r'dung han nhac|tat (?:random|ngau nhien)|con bao lau)(?![a-z0-9])',
  );
  static final _guard = RegExp(
    r'''['“”"‘’\x60]|(?:^|[ ,:])(?:dung co|cho co|khoi|neu|gia su|vi du|giai thich|voi dieu kien|khi .* thi|hay dich|dich|translate)(?:[ ,:]|$)''',
  );
  static final _negative = RegExp(
    r'(?:^| )(?:đừng|chớ|thôi|khỏi|không|khong|dung|cho) (?:cần |can |có |co )?(?:(?:mở|mo|phát|phat|bật|bat|tắt|tat|tạm|tam|dừng|dung|đếm|dem|hẹn|hen|xem|hủy|huỷ|huy|chuyển|chuyen|bài|bai) )',
  );

  static bool protected(String text) {
    final line = Planner.normalize(text);
    final folded = foldVietnamese(line);
    return _intent.hasMatch(folded) &&
        (_guard.hasMatch(folded) ||
            RegExp(r'^(?:đừng|chớ|không|khỏi|thôi|khong)[ ,:]')
                .hasMatch(line) ||
            _negative.hasMatch(line));
  }

  /// [heard] là câu còn thiếu một phần, để ghép với câu trả lời tiếp theo.
  static StepDraft ask(
    String message, {
    String? heard,
    bool unclear = false,
  }) =>
      StepDraft(
          Kind.unknown,
          message,
          data: {'heard': ?heard, if (unclear) 'unclear': true},
        )
        ..checked = false
        ..stage = Stage.clarify;

  static final _start = RegExp(
    r'^(?:dem nguoc|(?:dat )?hen gio|bat dau dem(?: nguoc)?)'
    r'(?: (?:cho|giup) (?:minh|toi|anh|em))?(?: sau)?(?: (.*))?$',
  );
  // "Hai rưỡi" is usually a time of day. Do not guess two and a half hours.
  static final _halfPast = RegExp(
    r'(?:^| )(?:\d+|mot|hai|ba|bon|nam|sau|bay|tam|chin|muoi) ruoi(?: |$)',
  );
  // Restore accents only on duration words so we can reuse spoken numbers.
  static final _words = <String, String>{
    for (final word in [
      ...Planner._digits.keys,
      'trăm',
      'tư',
      'lăm',
      'giờ',
      'phút',
      'giây',
    ])
      foldVietnamese(word): word,
    'tieng': 'giờ',
  };
  static String _durationWords(String text) {
    if (!RegExp(r'[a-z]{2,} ').hasMatch(text)) return text;
    final parts = text.split(' ');
    for (var i = 0; i < parts.length; i++) {
      final word = parts[i];
      if (word == 'muoi') {
        parts[i] = i > 0 && Planner._digits.containsKey(parts[i - 1])
            ? 'mươi'
            : 'mười';
      } else {
        parts[i] = _words[word] ?? word;
      }
    }
    return _fold(parts.join(' '));
  }

  static final _duration = RegExp(
    r'(\d+)\s*(gio|tieng|phut|giay|h|p|s)(?![a-z])',
  );

  // Consume the entire duration. Don't accept a prefix of a choice or decimal.
  static int? _seconds(String input) {
    final text = input
        .replaceFirst(RegExp(r'^nua (?:gio|tieng)$'), '30 phut')
        .replaceFirst(RegExp(r'^nua phut$'), '30 giay')
        .replaceFirst(RegExp(r'(?<=\d ?(?:gio|tieng|h)) ruoi$'), ' 30 phut')
        .replaceFirstMapped(
          RegExp(r'(\d ?(?:gio|tieng|h)) ?(\d{1,2})$'),
          (m) => '${m[1]} ${m[2]} phut',
        )
        .replaceFirst(RegExp(r'(?<=\d ?(?:phut|p)) ruoi$'), ' 30 giay');
    var total = 0, end = 0, previous = 3601;
    for (final match in _duration.allMatches(text)) {
      final gap = text.substring(end, match.start).trim();
      if (gap.isNotEmpty && (end == 0 || !const {'va', ','}.contains(gap))) {
        return null;
      }
      final unit = switch (match[2]) {
        'gio' || 'tieng' || 'h' => 3600,
        'phut' || 'p' => 60,
        _ => 1,
      };
      final number = int.tryParse(match[1]!);
      if (unit >= previous ||
          number == null ||
          number > (0x7fffffff - total) ~/ unit) {
        return null;
      }
      total += number * unit;
      previous = unit;
      end = match.end;
    }
    return end == text.length && total > 0 ? total : null;
  }

  // Match the complete interval sentence before the planner splits at commas
  // or "rồi". A bare "hẹn" requires both a duration and a repetition cue.
  static StepDraft? series(String input) {
    final raw = stripGreeting(input);
    final line = _fold(_plain(raw));
    final spoken = _countdown(raw);
    if (spoken != null &&
        !protected(raw) &&
        (spoken.count != null || spoken.again || spoken.rest != null)) {
      return _rounds(raw, spoken);
    }
    final start = RegExp(
      r'^(dem nguoc|hen gio|hen|bat dau dem nguoc) (?:sau )?(.+)$',
    ).firstMatch(line);
    if (start == null || protected(raw)) return null;
    var body = start[2]!
        .replaceAll(RegExp(r'[,\.]\s*'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(' roi nghi ', ' nghi ')
        .trim();
    final suffix = RegExp(
      r' (?:x\s*(\d+)|(?:(?:lap(?: lai)?|lam) )?((?:[a-z]+ ){0,2}[a-z]+|\d+) (?:lan|luot|vong|hiep|set))(?: lien tuc)?$',
    ).firstMatch(body);
    int? rounds;
    if (suffix != null) {
      var count = suffix[1] ?? suffix[2]!;
      // Use the duration vocabulary to turn "ba", "hai mươi tư", etc. into digits.
      rounds = int.tryParse(_durationWords('$count giay').split(' ').first);
      body = body.substring(0, suffix.start);
    } else if (!body.contains(' nghi ') &&
        !body.endsWith(' lap lai') &&
        !body.endsWith(' lap')) {
      return null;
    }
    body = body.replaceFirst(RegExp(r' lap(?: lai)?$'), '');
    final phases = body.split(RegExp(r' (?:roi )?(?:lai )?dem nguoc '));
    final durations = phases.first.split(' nghi ');
    final work = _seconds(_durationWords(durations.first));
    if (work == null) return null;
    final rest = durations.length == 1
        ? 0
        : _seconds(_durationWords(durations.last));
    if (durations.length > 2 || rest == null || phases.length > 2) return null;
    if (phases.length == 2 && _seconds(_durationWords(phases.last)) != work) {
      return ask('Các lượt cần dài bằng nhau. Bạn muốn mỗi lượt bao lâu?');
    }
    return _series(raw, work, rounds, rest);
  }

  static ({
    bool create,
    int? seconds,
    String? count,
    int? rest,
    bool again,
  })?
  _countdown(String raw) {
    final plain = _plain(raw);
    if (_halfPast.hasMatch(foldVietnamese(plain))) return null;
    return Phrases.countdown(_durationWords(_fold(plain)), _seconds);
  }

  static StepDraft _rounds(
    String raw,
    ({bool create, int? seconds, String? count, int? rest, bool again}) spoken,
  ) {
    final work = spoken.seconds;
    if (work == null) return ask(_lengthIssue, heard: raw);
    final count = spoken.count;
    return _series(
      raw,
      work,
      count == null
          ? null
          : int.tryParse(_durationWords('$count giay').split(' ').first),
      spoken.rest ?? 0,
    );
  }

  static const _lengthIssue =
      'Bạn muốn đếm ngược bao lâu? Ví dụ “1 phút 30 giây”.';

  static StepDraft _series(String raw, int work, int? rounds, int rest) {
    if (rounds == null || rounds < 1 || rounds > 99) {
      return ask(
        'Bạn muốn đếm mấy lượt? Chọn từ 1 đến 99.',
        heard: rounds == null ? raw : null,
      );
    }
    if (rounds > 1 && work < 10) return ask('Mỗi lượt cần ít nhất 10 giây.');
    if (rounds > 1 && rest != 0 && (rest < 5 || rest > 3600)) {
      return ask('Chọn nghỉ từ 5 giây đến 1 giờ hoặc không nghỉ.');
    }
    if (work * rounds + rest * (rounds - 1) > 0x7fffffff) {
      return ask('Tổng thời gian quá dài. Bạn muốn đếm bao lâu?');
    }
    return StepDraft(
      Kind.countdown,
      raw,
      data: {
        'seconds': work,
        'rounds': rounds,
        'restSeconds': rounds == 1 ? 0 : rest,
      },
    );
  }

  static final _alarmQuestion = RegExp(
    r'^danh sach bao thuc$|'
    r'^(?:(?:minh|toi|anh|em) )?(?:dang )?(?:co|con) (?:(?:nhung|cac) )?bao thuc(?: nao)?(?: (?:dang )?(?:bat|tat))?(?: khong)?$|'
    r'^(?:(?:minh|toi|anh|em) )?(?:dang )?co (?:may|bao nhieu)(?: cai)? bao thuc$|'
    r'^(?:nhung |cac )?bao thuc nao (?:dang )?(?:bat|tat)$',
  );

  static StepDraft? read(String input) {
    final raw = stripGreeting(input);
    final plain = _plain(raw);
    final line = _fold(plain);
    if (protected(raw)) return ask('Z chưa thực hiện. Hãy gửi lệnh trực tiếp.');
    if (RegExp(r'(?:^| )(?:tren may tinh|tren pc|z desk)(?: |$)')
        .hasMatch(line)) {
      return null;
    }
    // "Hẹn giờ 7 giờ 30" có thể là lúc 7 giờ 30, không đoán là 7 tiếng rưỡi.
    if (RegExp(r'^(?:dat )?hen gio (?:luc )?\d+ ?(?:gio|h) ?\d{1,2}$')
        .hasMatch(line)) {
      return ask(_lengthIssue, unclear: true);
    }
    // "Tắt chuông" không thôi có thể là chuông báo thức, nên cần nói rõ.
    if (RegExp(r'^(?:tat|dung|ngung) chuong (?:dem nguoc|hen gio|bo dem)$')
        .hasMatch(line)) {
      return StepDraft(Kind.cancelCountdown, raw, data: {'silence': true});
    }
    if (RegExp(
      r'^(?:huy|tat|dung|xoa|bo|ngung) (?:bo dem(?: nguoc| gio)?|dem nguoc|(?:bo )?hen gio)$',
    ).hasMatch(line)) {
      return StepDraft(Kind.cancelCountdown, raw);
    }
    final control = RegExp(
      r'^(?:(tam dung|tam ngung)|tiep tuc|chay tiep|dem tiep) (?:bo dem(?: nguoc)?|dem nguoc|hen gio)$|^dem tiep$',
    ).firstMatch(line);
    if (control != null) {
      return StepDraft(
        Kind.cancelCountdown,
        raw,
        data: {'control': control[1] == null ? 'resume' : 'pause'},
      );
    }
    final followUp = RegExp(
      r'^con (?:bao lau|may phut|bao nhieu phut)(?: nua)?$',
    ).hasMatch(line);
    if (followUp ||
        RegExp(
          r'^(?:(?:bo )?dem(?: nguoc)?|hen gio) con (?:lai )?(?:bao lau(?: nua)?|may phut|bao nhieu(?: thoi gian| phut| giay)?)$',
        ).hasMatch(line) ||
        RegExp(r'^con bao lau (?:nua )?(?:thi )?het gio(?: dem nguoc)?$')
            .hasMatch(line)) {
      return StepDraft(
        Kind.remaining,
        raw,
        data: {if (followUp) 'followUp': true},
      );
    }
    final repeat = series(raw);
    if (repeat != null) return repeat;
    final start = _start.firstMatch(line);
    if (start != null) {
      final seconds = _halfPast.hasMatch(foldVietnamese(plain))
          ? null
          : _seconds(_durationWords(start[1] ?? '')) ??
                _countdown(raw)?.seconds;
      return seconds == null
          ? ask(_lengthIssue, heard: raw)
          : StepDraft(Kind.countdown, raw, data: {'seconds': seconds});
    }
    final spoken = _countdown(raw);
    if (spoken != null && (spoken.create || spoken.seconds != null)) {
      return spoken.seconds == null
          ? ask(_lengthIssue, heard: raw)
          : StepDraft(Kind.countdown, raw, data: {'seconds': spoken.seconds});
    }
    if (spoken == null && Phrases.asksCountdown(line)) {
      return ask(
        'Z chưa hiểu câu đếm ngược này. Ví dụ “Đếm ngược 15 phút 8 lượt”.',
        unclear: true,
      );
    }
    if (RegExp(
          r'^(?:xem|liet ke|mo|kiem tra|cho (?:anh|toi|minh) xem) (?:(?:tat ca|cac|danh sach|nhung) )*bao thuc(?: (?:dang )?(?:bat va tat|bat|tat))?$',
        ).hasMatch(line) ||
        _alarmQuestion.hasMatch(line)) {
      return StepDraft(
        Kind.alarms,
        raw,
        data: {
          if (!line.endsWith('bat va tat') &&
              RegExp(r' (?:bat|tat)(?: khong)?$').hasMatch(line))
            'enabled': line.contains(RegExp(r' bat(?: khong)?$')),
        },
      );
    }
    final action = parseMusicCommand(plain, preserveTitle: true);
    final music =
        parseMusicCommand(raw, preserveTitle: true) ??
        (action?.$2 == '' ? action : null);
    if (music == null || music.$1 == 'download') return null;
    if (music.$1 == 'title' &&
        RegExp(
          r'^(?:hat )?(?:nay|gi|nao|do|tap|viet|hoc|giang|bao|van|tren may tinh)(?: |$)|(?:^| )(?:tren may tinh|z desk|https?://)',
        ).hasMatch(foldVietnamese(music.$2))) {
      return null;
    }
    return StepDraft(
      Kind.music,
      raw,
      data: {'action': music.$1, 'value': music.$2},
    );
  }
}
