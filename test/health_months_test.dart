import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/health/months.dart';

void main() {
  test('12 tháng qua năm mới, năm nhuận, ngày thiếu và tháng trống', () {
    final now = DateTime(2025, 1, 2);
    final days = {
      DateTime(2024, 1, 31): 11,
      DateTime(2024, 2, 1): 4,
      DateTime(2024, 2, 29): 8,
      DateTime(2025, 1): 10,
    };
    final series = months(now, days);
    expect(series, hasLength(12));
    expect(series.first, (month: DateTime(2024, 2), days: 2, value: 6.0));
    expect(series[1].value, isNull);
    expect(series.last.days, 1);
    expect(months(now, days, total: true).first.value, 12);
  });
}
