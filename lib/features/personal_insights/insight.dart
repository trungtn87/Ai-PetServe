/// Values are stable preferences keys. No measurements are written to settings.
enum InsightRule {
  week('Chi tiêu 7 ngày'),
  month('Chi tiêu tháng này'),
  budget('Ngân sách'),
  unusual('Khoản chi cao'),
  steps('Bước chân', health: true),
  sleep('Giấc ngủ', health: true),
  rides('Đạp xe', health: true);

  const InsightRule(this.title, {this.health = false});
  final String title;
  final bool health;
}

/// Calendar arithmetic on day labels, independent of daylight saving changes.
DateTime dayOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
String shortDate(DateTime d) => '${d.day}/${d.month}';
String fullDate(DateTime d) => '${shortDate(d)}/${d.year}';

class Period {
  const Period(this.start, this.end);
  factory Period.weekEnding(DateTime day) {
    final end = dayOnly(day);
    return Period(end.subtract(const Duration(days: 6)), end);
  }

  final DateTime start;
  final DateTime end;
  String get label =>
      '${start.year == end.year ? shortDate(start) : fullDate(start)} – ${fullDate(end)}';
  bool contains(DateTime day) => !day.isBefore(start) && !day.isAfter(end);

  Period get previousWeek =>
      Period.weekEnding(start.subtract(const Duration(days: 1)));
}

class Insight {
  const Insight({
    required this.rule,
    required this.period,
    required this.value,
    required this.summary,
    required this.sample,
    required this.explanation,
    this.details = const [],
    this.attention = false,
  });

  final InsightRule rule;
  final Period period;
  final String value;
  final String summary;
  final String sample;
  final String explanation;
  final List<String> details;
  final bool attention;

  String get id =>
      '${rule.name}-${period.start.toIso8601String()}-${period.end.toIso8601String()}';
}

String percent(num value) =>
    '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',')}%';
