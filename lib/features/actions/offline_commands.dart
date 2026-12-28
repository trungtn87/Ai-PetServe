part of 'plan.dart';

/// Recognize phone commands without effects. Routing, card edits and session
/// checks live with the planner and runner, outside this reusable reader.
abstract final class OfflineCommands {
  static final _prefix = RegExp(r'^z\s+oi[,:!\s]+', caseSensitive: false);
  static String stripGreeting(String text) =>
      InterpreterMode.command(text.trim().replaceFirst(_prefix, ''));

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

  static StepDraft ask(String message) => StepDraft(Kind.unknown, message)
    ..checked = false
    ..stage = Stage.clarify;

  static final _start = RegExp(
    r'^(?:dem nguoc|hen gio|bat dau dem(?: nguoc)?)(?: sau)?(?: (.*))?$',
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

  static final _duration = RegExp(r'(\d+)\s*(gio|phut|giay|h|p|s)(?![a-z])');

  // Consume the entire duration. Don't accept a prefix of a choice or decimal.
  static int? _seconds(String text) {
    var total = 0, end = 0, previous = 3601;
    for (final match in _duration.allMatches(text)) {
      final gap = text.substring(end, match.start).trim();
      if (gap.isNotEmpty && (end == 0 || !const {'va', ','}.contains(gap))) {
        return null;
      }
      final unit = switch (match[2]) {
        'gio' || 'h' => 3600,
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

  static StepDraft? read(String input) {
    final raw = stripGreeting(input);
    final line = _fold(raw);
    if (protected(raw)) return ask('Z chưa thực hiện. Hãy gửi lệnh trực tiếp.');
    if (RegExp(r'(?:^| )(?:tren may tinh|tren pc|z desk)(?: |$)')
        .hasMatch(line)) {
      return null;
    }
    if (line == 'tat chuong dem nguoc' || line == 'tat chuong hen gio') {
      return StepDraft(Kind.cancelCountdown, raw, data: {'silence': true});
    }
    if (RegExp(r'^(?:huy|tat|dung) (?:bo dem(?: nguoc)?|dem nguoc|hen gio)$')
        .hasMatch(line)) {
      return StepDraft(Kind.cancelCountdown, raw);
    }
    final followUp = line == 'con bao lau' || line == 'con bao lau nua';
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
    final start = _start.firstMatch(line);
    if (start != null) {
      final seconds = _seconds(_durationWords(start[1] ?? ''));
      return seconds == null
          ? ask('Bạn muốn đếm ngược bao lâu? Ví dụ “1 phút 30 giây”.')
          : StepDraft(Kind.countdown, raw, data: {'seconds': seconds});
    }
    if (RegExp(
          r'^(?:xem|liet ke|cho (?:anh|toi|minh) xem) (?:(?:tat ca|cac|danh sach) )?bao thuc(?: (?:dang )?(?:bat va tat|bat|tat))?$',
        ).hasMatch(line) ||
        line == 'danh sach bao thuc') {
      return StepDraft(
        Kind.alarms,
        raw,
        data: {
          if (!line.endsWith('bat va tat') &&
              (line.endsWith(' bat') || line.endsWith(' tat')))
            'enabled': line.endsWith(' bat'),
        },
      );
    }
    final music = parseMusicCommand(raw, preserveTitle: true);
    if (music == null || music.$1 == 'download') return null;
    if (music.$1 == 'title' &&
        RegExp(
          r'^(?:hat )?(?:nay|gi|nao|do|tap|viet|hoc|tren may tinh)(?: |$)|(?:^| )(?:tren may tinh|z desk|https?://)',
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
