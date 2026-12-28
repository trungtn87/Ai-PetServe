import 'lunar.dart';

List<int> advanceDays(Map<String, dynamic> rule) {
  if (rule['rule'] != 'yearly' &&
      !(rule['rule'] == 'monthly' && rule['calendar'] == 'lunar')) {
    return [];
  }
  final explicit = rule['advanceDays'] as List?;
  if (explicit != null) return explicit.cast<int>().toList();
  return rule['rule'] == 'yearly' ? [7, 1] : [1];
}

String advanceLabel(DateTime due, Map<String, dynamic> rule, DateTime now) {
  final dates = <String>[];
  for (final n in advanceDays(rule)) {
    final date = DateTime(due.year, due.month, due.day - n, 8);
    if (date.isAfter(now) && date.isBefore(due)) {
      dates.add('${date.day}/${date.month}');
    }
  }
  return dates.isEmpty ? '' : 'Nhắc trước ${dates.join(" và ")} lúc 08:00';
}

String repeatLabel(Map<String, dynamic> rule) => switch (rule['rule']) {
  'daily' => 'Hằng ngày',
  'weekly' =>
    rule['ruleDay'] == 7
        ? 'Chủ nhật'
        : 'Thứ ${(rule['ruleDay'] as int) + 1} hằng tuần',
  'monthly' when rule['calendar'] == 'lunar' => switch (rule['ruleDay']) {
    1 => 'Mùng 1 hằng tháng âm',
    15 => 'Rằm hằng tháng âm',
    _ => "Ngày ${rule['ruleDay']} hằng tháng âm",
  },
  'yearly' when rule['calendar'] == 'lunar' =>
    "${rule['ruleDay']}/${rule['ruleMonth']} âm hằng năm",
  'monthly' => 'Ngày ${rule['ruleDay']} hằng tháng',
  'yearly' => '${rule['ruleDay']}/${rule['ruleMonth']} hằng năm',
  _ => '',
};

/// Preview in the current device zone. Android resolves the stored IANA zone,
/// including DST, before registering and when advancing the schedule.
DateTime? nextTaskPreview(
  DateTime now,
  DateTime time,
  Map<String, dynamic> rule,
) {
  DateTime at(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    if (day > last && rule['rule'] == 'yearly' && rule['leapMarch'] == true) {
      return DateTime(year, month + 1, 1, time.hour, time.minute);
    }
    return DateTime(year, month, day.clamp(1, last), time.hour, time.minute);
  }

  DateTime shift(int days) =>
      DateTime(now.year, now.month, now.day + days, time.hour, time.minute);
  final day = rule['ruleDay'] as int? ?? now.day;
  final month = rule['ruleMonth'] as int? ?? now.month;
  if (rule['calendar'] == 'lunar') {
    final lunar = toLunar(now);
    if (lunar == null || day < 1 || day > 30) return null;
    for (var i = 0; i < 2; i++) {
      final DateTime? date;
      if (rule['rule'] == 'yearly') {
        date = toSolar(day, month, lunar.year + i, clampDay: true);
      } else if (rule['rule'] == 'monthly') {
        final current = i == 0
            ? lunar
            : toLunar(
                DateTime.utc(
                  now.year,
                  now.month,
                  now.day + lunar.days - lunar.day + 1,
                ),
              );
        if (current == null) return null;
        date = toSolar(
          day,
          current.month,
          current.year,
          leap: current.leap,
          clampDay: true,
        );
      } else {
        return null;
      }
      if (date == null) return null;
      final candidate = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      if (candidate.isAfter(now)) return candidate;
    }
    return null;
  }
  switch (rule['rule']) {
    case 'daily':
      return shift(0).isAfter(now) ? shift(0) : shift(1);
    case 'weekly':
      final delta = (day - now.weekday) % 7;
      return shift(delta).isAfter(now) ? shift(delta) : shift(delta + 7);
    case 'monthly':
      final thisMonth = at(now.year, now.month, day);
      return thisMonth.isAfter(now)
          ? thisMonth
          : at(now.year, now.month + 1, day);
    case 'yearly':
      final thisYear = at(now.year, month, day);
      return thisYear.isAfter(now) ? thisYear : at(now.year + 1, month, day);
    default:
      return time;
  }
}

Map<String, dynamic> storedRule(Map<String, dynamic> row) => {
  'rule': row['rule'],
  if (row.containsKey('ring')) 'ring': row['ring'] == 1 || row['ring'] == true,
  'calendar': row['calendar'] ?? 'solar',
  if (row['advance_days'] case final String offsets)
    'advanceDays': offsets.isEmpty
        ? <int>[]
        : offsets.split(',').map(int.parse).toList(),
  'ruleDay': row['rule_day'],
  'ruleMonth': row['rule_month'],
  'leapMarch': row['leap_march'] == 1,
  'localTime': row['local_time'],
  'zoneId': row['zone'],
};
