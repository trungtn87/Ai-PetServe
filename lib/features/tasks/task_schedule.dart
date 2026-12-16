String repeatLabel(Map<String, dynamic> rule) => switch (rule['rule']) {
  'daily' => 'Hằng ngày',
  'weekly' =>
    rule['ruleDay'] == 7
        ? 'Chủ nhật'
        : 'Thứ ${(rule['ruleDay'] as int) + 1} hằng tuần',
  'monthly' => 'Ngày ${rule['ruleDay']} hằng tháng',
  'yearly' => '${rule['ruleDay']}/${rule['ruleMonth']} hằng năm',
  _ => '',
};

/// Preview in the current device zone. Android resolves the stored IANA zone,
/// including DST, before registering and when advancing the schedule.
DateTime nextTaskPreview(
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
  'ruleDay': row['rule_day'],
  'ruleMonth': row['rule_month'],
  'leapMarch': row['leap_march'] == 1,
  'localTime': row['local_time'],
  'zoneId': row['zone'],
};
