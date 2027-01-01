part of 'plan.dart';

final _lunarWords = RegExp(
  r'(?:^| )(?:(?<!ghi )(?<!thu )âm(?! thanh| lượng)|al|mùng|rằm|tháng giêng|tháng chạp)(?= |$)',
);
final _lunarPeriod = RegExp(r'(?:hằng|hàng|mỗi) (tháng|năm)(?= |$)');
final _dateWords = RegExp(
  r'(?<!\S)(?:ngày )?(?:mùng )?(rằm|\d{1,2})(?:(?:/| tháng )(giêng|chạp|\d{1,2}))?(?:(?:/| năm )(\d{4}))?(?= |$)',
);
const _conversionError = 'Không đổi được ngày âm.';
const _askLunar =
    'Ghi rõ ngày âm và chu kỳ, ví dụ “mùng 1 hằng tháng” hoặc “10/3 âm hằng năm”.';

bool _lunarIntent(String s) =>
    _lunarWords.hasMatch(s) &&
    RegExp(
      r'(?:^| )(?:nhắc|ngày|hôm nay|rằm|mùng|tháng|bao nhiêu|mấy|\d+/\d+)(?:/\d+)?(?= |$)',
    ).hasMatch(s);

String _spokenDates(String text) {
  final number = RegExp('(?:${Planner._twoDigits}|${Planner._digit})(?= |\$)');
  return text.replaceAllMapped(
    RegExp('(?<=mùng |ngày |tháng )${number.pattern}'),
    Planner._numberValue,
  );
}

int? _monthValue(String? value) => switch (value) {
  'giêng' => 1,
  'chạp' => 12,
  _ => int.tryParse(value ?? ''),
};
int _dayValue(String value) => value == 'rằm' ? 15 : int.parse(value);

String _lunarAnswer(String input, DateTime now) {
  final text = _spokenDates(input);
  final dates = _dateWords.allMatches(text).toList();
  if (dates.length > 1) return 'Hãy hỏi từng ngày một.';
  final date = dates.firstOrNull;
  final today = text.contains('hôm nay');
  final ahead = RegExp(r'(?:^| )mai(?= |$)').hasMatch(text)
      ? 1
      : RegExp(r'(?:^| )ngày (?:kia|mốt)(?= |$)').hasMatch(text)
      ? 2
      : today
      ? 0
      : null;
  if (ahead != null && date == null) {
    return _lunarOf(DateTime(now.year, now.month, now.day + ahead));
  }
  final fromLunar = RegExp(
    r'rằm|mùng|tháng (?:giêng|chạp)|(?:âm(?: lịch)?|al) (?:là|sang|ra)|dương',
  ).hasMatch(text);
  if (fromLunar) {
    if (date == null || date[2] == null || today) {
      return 'Bạn muốn đổi ngày, tháng âm nào?';
    }
    final month = _monthValue(date[2]);
    var year = int.tryParse(date[3] ?? '');
    if (year == null) {
      final current = toLunar(now);
      if (current == null) return _conversionError;
      year = current.year + (text.contains('năm sau') ? 1 : 0);
    }
    final day = _dayValue(date[1]!);
    final leap = text.contains('nhuận');
    var solar = month == null ? null : toSolar(day, month, year, leap: leap);
    // Hỏi "rằm tháng giêng là ngày nào" khi ngày đó đã qua là hỏi lần tới.
    if (solar != null &&
        month != null &&
        date[3] == null &&
        !leap &&
        !RegExp('năm (?:nay|sau|ngoái)|vừa (?:rồi|qua)').hasMatch(text) &&
        DateTime(solar.year, solar.month, solar.day)
            .isBefore(DateTime(now.year, now.month, now.day))) {
      final next = toSolar(day, month, year + 1);
      if (next != null) {
        solar = next;
        year++;
      }
    }
    if (solar == null) return _conversionError;
    return '${toLunar(solar)!.label} năm $year là ${solar.day}/${solar.month}/${solar.year}.';
  }
  if (today && date != null || !today && date?[2] == null) {
    return 'Bạn muốn đổi ngày dương nào?';
  }
  var solar = now;
  if (date != null) {
    final year = int.tryParse(date[3] ?? '') ?? now.year;
    final month = _monthValue(date[2])!;
    final day = _dayValue(date[1]!);
    solar = DateTime.utc(year, month, day);
    if (solar.year != year || solar.month != month || solar.day != day) {
      return _conversionError;
    }
  }
  return _lunarOf(solar);
}

String _lunarOf(DateTime solar) {
  final lunar = toLunar(solar);
  if (lunar == null) return _conversionError;
  return '${solar.day}/${solar.month}/${solar.year} là ${lunar.label}, năm ${lunar.canChi}.';
}

List<StepDraft> _lunarReminders(String input, String original, DateTime now) {
  List<StepDraft> ask() => [Planner._manual(_askLunar)];
  final text = _spokenDates(input);
  final periods = _lunarPeriod.allMatches(text).toList();
  if (periods.length > 1 ||
      Planner._relative.hasMatch(text) ||
      Planner.clock.allMatches(text).length > 1 ||
      RegExp(r'\b(?:mai|hôm nay)\b').hasMatch(text)) {
    return ask();
  }
  final period = periods.firstOrNull?[1];
  if (RegExp(r'(?:^| )(?:hoặc|năm sau|năm nay)(?= |$)').hasMatch(text)) {
    return ask();
  }
  final when = Planner.time(text, now, civil: true);
  if (when == null && Planner.clock.hasMatch(text)) return ask();
  final clock = when?.$1 ?? DateTime.utc(2000, 1, 1, 8);
  // "Mùng 1 hàng tháng nhắc thắp hương" nói ngày trước chữ nhắc.
  final said = RegExp(
    r'^(.*?)nhắc\s*(?:cho |giúp )?(?:(?:anh|tôi|mình|em) )?(.*)$',
  ).firstMatch(text);
  final lead = said?[1] ?? '';
  final body = (_dateWords.hasMatch(lead)
          ? '${said![2]} $lead'
          : said?[2] ?? text)
      .replaceAll(Planner.clock, ' ')
      .replaceAll(_lunarPeriod, ' ')
      .replaceAll(RegExp(r'(?<!\S)(?:âm lịch|âm|al|nhuận|lúc|vào)(?= |$)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final pair = RegExp(r'(?<!\S)(?:mùng 1 và rằm|rằm và mùng 1)(?= |$)')
      .firstMatch(body);
  final dates = _dateWords.allMatches(body).toList();
  if (pair != null && dates.any((match) => match[2] != null)) return ask();
  if (pair != null && (period == 'năm' || dates.length != 2) ||
      pair == null && dates.length != 1) {
    return ask();
  }
  final date = dates.first;
  final month = _monthValue(date[2]);
  final day = _dayValue(date[1]!);
  if (date[3] != null ||
      day < 1 ||
      day > 30 ||
      (month != null && (month < 1 || month > 12)) ||
      (period == 'năm') != (month != null) ||
      period == null && pair == null && !RegExp(r'rằm|mùng').hasMatch(body)) {
    return ask();
  }
  // "Rằm này" chỉ nhắc một lần. "Rằm" không kèm gì vẫn lặp hằng tháng.
  final single = period == null && pair == null
      ? RegExp('${RegExp.escape(date[0]!)} (?:tháng )?(?:này|tới)(?= |\$)')
            .firstMatch(body)
      : null;
  final title = Planner._originalCase(
    body
        .replaceFirst(single?[0] ?? (pair ?? date)[0]!, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim(),
    original,
  );
  if (title.isEmpty) return ask();
  final steps = <StepDraft>[];
  for (final d in pair == null ? [day] : [1, 15]) {
    final rule = <String, dynamic>{
      'day': now.millisecondsSinceEpoch,
      'calendar': 'lunar',
      'rule': month == null ? 'monthly' : 'yearly',
      'ruleDay': d,
      'ruleMonth': ?month,
    };
    final next = nextTaskPreview(now, clock, rule);
    if (next == null) return [Planner._manual(_conversionError)];
    final label = pair == null
        ? title
        : '$title (${d == 1 ? "mùng 1" : "rằm"})';
    final step = StepDraft(
      Kind.remind,
      label,
      data: single == null
          ? rule
          : {'day': DateTime(next.year, next.month, next.day).millisecondsSinceEpoch},
    )..setTime(next);
    step.data['ambiguous'] = when?.$2 ?? false;
    steps.add(step);
  }
  return steps;
}
