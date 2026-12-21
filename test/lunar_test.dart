import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/tasks/lunar.dart';
import 'package:petserve/features/tasks/task_schedule.dart';

void main() {
  test(
    'LA-2 · Vietnamese month starts, lengths, leap flags and 300 Tết dates',
    () {
      final starts = File('test/fixtures/lunar.csv').readAsLinesSync();
      final tet = <int>{};
      DateTime? expected;
      for (final line in starts) {
        final parts = line.split(',');
        final date = DateTime.parse('${parts.first}T00:00Z');
        final [year, month, leap, days] = parts.skip(1).map(int.parse).toList();
        expect(date, expected ?? DateTime.utc(1900, 1, 31), reason: line);
        final l = toLunar(date)!;
        expect(
          (l.year, l.month, l.day, l.leap, l.days),
          (year, month, 1, leap == 1, days),
          reason: line,
        );
        expect(toSolar(1, month, year, leap: leap == 1), date, reason: line);
        expect(days, anyOf(29, 30));
        if (month == 1 && leap == 0) tet.add(year);
        expected = date.add(Duration(days: days));
      }
      expect(expected!.year, 2200);
      expect(tet.length, 300);
      expect(toLunar(DateTime.utc(1899)), isNull);
      expect(toSolar(30, 3, 2027), isNull);
      expect(toSolar(1, 6, 2028, leap: true), isNull);
      expect(toSolar(1, 1, 2200), isNull);
    },
  );

  test('LA-1/2 · UTC+7, Can Chi, holidays and leap months', () {
    expect(
      homeDate(DateTime(2026, 12, 21)),
      'Thứ Hai 21/12 · 13/11 âm · Bính Ngọ',
    );
    for (final (year, month) in [(2025, 6), (2028, 5), (2031, 3), (2033, 11)]) {
      expect(toSolar(1, month, year, leap: true), isNotNull);
    }
    for (final (date, d, m, holiday) in [
      (DateTime.utc(1985, 1, 21), 1, 1, 'Tết'),
      (DateTime.utc(2007, 2, 17), 1, 1, 'Tết'),
      (DateTime.utc(2027, 2, 6), 1, 1, 'Tết'),
      (DateTime.utc(2027, 4, 16), 10, 3, 'Giỗ Tổ'),
      (DateTime.utc(2027, 2, 20), 15, 1, 'Rằm tháng Giêng'),
      (DateTime.utc(2027, 8, 16), 15, 7, 'Vu Lan'),
      (DateTime.utc(2027, 9, 15), 15, 8, 'Trung thu'),
    ]) {
      expect(toSolar(d, m, date.year), date);
      expect(toLunar(date)!.holiday, holiday);
    }
  });
  test(
    'LA-3 · monthly includes leap, annual skips leap, short month clamps',
    () {
      DateTime? next(DateTime now, int day, [int? month]) =>
          nextTaskPreview(now, DateTime(2000, 1, 1, 8), {
            'calendar': 'lunar',
            'rule': month == null ? 'monthly' : 'yearly',
            'ruleDay': day,
            'ruleMonth': month,
          });
      final june = DateTime(2028, 6, 7, 8), july = DateTime(2028, 7, 7, 8);
      expect(next(DateTime(2028), 15, 5), june);
      expect(next(june, 15, 5)!.year, 2029);
      expect(next(DateTime(2028, 7, 1), 15, 5)!.year, 2029);
      expect(next(DateTime(2028, 6), 15), june);
      expect(next(june, 15), july);
      expect(next(DateTime(2027), 30, 3), DateTime(2027, 5, 5, 8));
      expect(next(DateTime(2199, 12, 31), 15), isNull);
      expect(advanceDays({'rule': 'yearly'}), [7, 1]);
      expect(advanceDays({'rule': 'yearly', 'advanceDays': []}), isEmpty);
    },
  );
  for (final now in [DateTime(2026, 12, 21), DateTime(2027, 1, 10)]) {
    test('LA-5 · relative lunar years before Tết on $now', () {
      String answer(String year) =>
          Planner.parse(
                'Rằm tháng Giêng $year là ngày nào?',
                0,
                now,
              )!.steps.single.data['answer']
              as String;

      expect(answer('năm sau'), contains('20/2/2027'));
      expect(answer('năm nay'), contains('3/3/2026'));
      expect(answer('năm 2027'), contains('20/2/2027'));
    });
  }
  test('LA-5 · aliases, ambiguity and invalid dates stay local', () {
    StepDraft parse(String s) =>
        Planner.parse(s, 0, DateTime(2026, 12, 21), desk: true)!.steps.single;
    expect(parse('Nhắc mình ghi âm sau 30 phút').label, 'ghi âm');
    expect(parse('Sửa việc Mẫu A sang hằng năm ngày 10/3 âm').ready, isFalse);
    expect(
      parse('Nhắc Mẫu A ngày mười tháng ba âm lịch hằng năm').at,
      DateTime(2027, 4, 16, 8),
    );
    for (final marker in ['AL', 'âm lịch', 'âm']) {
      final step = parse('Nhắc Giỗ Mẫu A 10/3 $marker hằng năm');
      expect(step.label, 'Giỗ Mẫu A');
      expect(step.at, DateTime(2027, 4, 16, 8));
    }
    expect(parse('Nhắc Mẫu A ngày 31/3 âm hằng năm').ready, isFalse);
    expect(parse('Nhắc Mẫu A 10/3 âm').ready, isFalse);
    expect(parse('Nhắc Mẫu A rằm tháng Chạp hằng năm').data['ruleMonth'], 12);
    expect(parse('Nhắc Mẫu A mùng một hằng tháng').data['ruleDay'], 1);
    expect(
      parse('30/2/2027 là ngày mấy âm?').data['answer'],
      contains('Không đổi được'),
    );
  });
}
