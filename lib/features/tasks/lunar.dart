import 'dart:math';

/// Lịch Việt theo Hồ Ngọc Đức (thuật toán âm lịch, informatik.uni-leipzig.de/~duc/amlich/).
/// Dates are civil dates. UTC is used only for integer day arithmetic.
class LunarDate {
  const LunarDate(this.day, this.month, this.year, this.leap, this.days);
  final int day, month, year, days;
  final bool leap;

  String get canChi {
    const stems = [
      'Giáp',
      'Ất',
      'Bính',
      'Đinh',
      'Mậu',
      'Kỷ',
      'Canh',
      'Tân',
      'Nhâm',
      'Quý',
    ];
    const branches = [
      'Tý',
      'Sửu',
      'Dần',
      'Mão',
      'Thìn',
      'Tỵ',
      'Ngọ',
      'Mùi',
      'Thân',
      'Dậu',
      'Tuất',
      'Hợi',
    ];
    return '${stems[(year + 6) % 10]} ${branches[(year + 8) % 12]}';
  }

  String get label => '$day/$month${leap ? " nhuận" : ""} âm';
  String? get holiday => leap
      ? null
      : const {
          '1/1': 'Tết',
          '15/1': 'Rằm tháng Giêng',
          '10/3': 'Giỗ Tổ',
          '15/4': 'Phật đản',
          '5/5': 'Đoan ngọ',
          '15/7': 'Vu Lan',
          '15/8': 'Trung thu',
          '23/12': 'ông Công ông Táo',
        }['$day/$month'];
}

const _epoch = 2440588;
const _rad = pi / 180;
const _zone = 7 / 24;
int _jd(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay +
    _epoch;

// New moon k since January 1900, rounded to the civil day in Vietnam.
int _moon(int k) {
  final t = k / 1236.85, t2 = t * t, t3 = t2 * t;
  final mean =
      2415020.75933 +
      29.53058868 * k +
      .0001178 * t2 -
      .000000155 * t3 +
      .00033 * sin((166.56 + 132.87 * t - .009173 * t2) * _rad);
  final m =
      (359.2242 + 29.10535608 * k - .0000333 * t2 - .00000347 * t3) * _rad;
  final p =
      (306.0253 + 385.81691806 * k + .0107306 * t2 + .00001236 * t3) * _rad;
  final f =
      (21.2964 + 390.67050646 * k - .0016528 * t2 - .00000239 * t3) * _rad;
  final correction =
      (.1734 - .000393 * t) * sin(m) +
      .0021 * sin(2 * m) -
      .4068 * sin(p) +
      .0161 * sin(2 * p) -
      .0004 * sin(3 * p) +
      .0104 * sin(2 * f) -
      .0051 * sin(m + p) -
      .0074 * sin(m - p) +
      .0004 * sin(2 * f + m) -
      .0004 * sin(2 * f - m) -
      .0006 * sin(2 * f + p) +
      .001 * sin(2 * f - p) +
      .0005 * sin(2 * p + m);
  final delta = -.000278 + .000265 * t + .000262 * t2;
  return (mean + correction - delta + .5 + _zone).floor();
}

// Solar longitude in 30-degree sectors at local midnight.
int _sector(int jd) {
  final t = (jd - 2451545.5 - _zone) / 36525, t2 = t * t;
  final m =
      (357.52910 + 35999.05030 * t - .0001559 * t2 - .00000048 * t2 * t) * _rad;
  final longitude =
      280.46645 +
      36000.76983 * t +
      .0003032 * t2 +
      (1.914600 - .004817 * t - .000014 * t2) * sin(m) +
      (.019993 - .000101 * t) * sin(2 * m) +
      .000290 * sin(3 * m);
  return (longitude / 30).floor() % 12;
}

int _month11(int year) {
  final k = ((_jd(DateTime.utc(year, 12, 31)) - 2415021) / 29.530588853)
      .floor();
  return _sector(_moon(k)) >= 9 ? k - 1 : k;
}

typedef _Month = ({int start, int end, int number, int year, bool leap});
final _cache = <int, List<_Month>>{};

// Between two winter solstices a 13th lunation makes the first month
// without a principal solar term a leap month.
List<_Month> _cycle(int year) => _cache.putIfAbsent(year, () {
  final first = _month11(year), last = _month11(year + 1);
  var extra = last - first == 13;
  var number = 11;
  final months = <_Month>[];
  for (var k = first; k < last; k++) {
    final start = _moon(k), end = _moon(k + 1);
    final leap = extra && k > first && _sector(start) == _sector(end);
    if (leap) {
      extra = false;
    } else if (k > first) {
      number = number % 12 + 1;
    }
    months.add((
      start: start,
      end: end,
      number: number,
      year: number >= 11 ? year : year + 1,
      leap: leap,
    ));
  }
  return months;
});

LunarDate? toLunar(DateTime date) {
  if (date.year < 1900 || date.year > 2199) return null;
  final jd = _jd(date);
  for (final y in [date.year - 1, date.year]) {
    for (final m in _cycle(y)) {
      if (jd >= m.start && jd < m.end && m.year >= 1900) {
        return LunarDate(
          jd - m.start + 1,
          m.number,
          m.year,
          m.leap,
          m.end - m.start,
        );
      }
    }
  }
  return null;
}

DateTime? toSolar(
  int day,
  int month,
  int year, {
  bool leap = false,
  bool clampDay = false,
}) {
  if (year < 1900 ||
      year > 2199 ||
      day < 1 ||
      day > 30 ||
      month < 1 ||
      month > 12) {
    return null;
  }
  for (final m in _cycle(month >= 11 ? year : year - 1)) {
    if (m.number != month || m.leap != leap || m.year != year) continue;
    final jd = m.start + day - 1;
    if (jd >= m.end && !clampDay) return null;
    final date = DateTime.utc(1970, 1, 1 + min<int>(jd, m.end - 1) - _epoch);
    return date.year <= 2199 ? date : null;
  }
  return null;
}

/// Theo thứ tự DateTime.weekday, bắt đầu từ thứ Hai.
const weekdayNames = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ nhật',
];

String homeDate(DateTime date) {
  final l = toLunar(date);
  final solar = '${weekdayNames[date.weekday - 1]} ${date.day}/${date.month}';
  return l == null
      ? '$solar · Không đổi được'
      : '$solar · ${l.label} · ${l.canChi}';
}
