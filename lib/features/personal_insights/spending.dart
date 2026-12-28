import 'package:moneyflow/finance.dart';

import 'insight.dart';

/// One expense-side posting per effective transaction and category. Refunds
/// are negative. A split purchase may appear in several categories.
typedef Charge = ({
  String transaction,
  DateTime day,
  String category,
  int amount,
});

typedef SpendingCap = ({
  String name,
  String category,
  int target,
  Period? customPeriod,
});

typedef Book = ({String id, String name});

class LedgerSummary {
  const LedgerSummary(
    this.books, {
    this.selected,
    this.spentToday,
    this.cards = const [],
  });
  final List<Book> books;
  final Book? selected;
  final int? spentToday;
  final List<Insight> cards;
}

String dong(int n) =>
    '${n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')} ₫';

int _spent(Iterable<Charge> charges) => FinancialSummary(
  charges.map((e) => {'kind': AccountKind.expense.name, 'amount': e.amount}),
).expense;

String _change(int current, int previous) {
  final diff = current - previous;
  if (diff == 0) return 'Không đổi';
  final ratio = previous > 0
      ? ' (${percent(diff.abs() / previous * 100)})'
      : '';
  return '${diff > 0 ? 'Tăng' : 'Giảm'} ${dong(diff.abs())}$ratio';
}

Map<String, int> increases(
  Iterable<Charge> charges,
  Period period,
  Period previous,
) {
  final deltas = <String, int>{};
  for (final item in charges) {
    final direction = period.contains(item.day)
        ? 1
        : previous.contains(item.day)
        ? -1
        : 0;
    if (direction == 0) continue;
    deltas[item.category] =
        (deltas[item.category] ?? 0) + direction * item.amount;
  }
  final top = deltas.entries.where((e) => e.value > 0).toList()
    ..sort(
      (a, b) => b.value == a.value
          ? a.key.compareTo(b.key)
          : b.value.compareTo(a.value),
    );
  return Map.fromEntries(top.take(3));
}

Insight _compare(
  List<Charge> charges,
  InsightRule rule,
  Period current,
  Period previous,
  DateTime firstDay,
) {
  final recent = charges.where((e) => current.contains(e.day));
  final prior = charges.where((e) => previous.contains(e.day));
  final total = _spent(recent);
  final before = _spent(prior);
  final currentCount = recent.map((e) => e.transaction).toSet().length;
  final previousCount = prior.map((e) => e.transaction).toSet().length;
  final partial = firstDay.isAfter(previous.start);
  final deltas = increases(charges, current, previous);
  final month = rule == InsightRule.month;
  final available = !firstDay.isAfter(previous.end);
  return Insight(
    rule: rule,
    period: current,
    value: firstDay.isAfter(current.end)
        ? 'Chưa có lịch sử trong kỳ'
        : dong(total),
    summary: !available
        ? 'Chưa có lịch sử kỳ trước.'
        : '${_change(total, before)} so với kỳ trước${partial ? ' (thiếu ngày)' : ''}.',
    sample:
        '$currentCount giao dịch chi và hoàn tiền · ${partial ? 'Có dữ liệu từ ${fullDate(firstDay)}' : 'Đủ khoảng so sánh'}',
    explanation:
        '${month ? 'Từ đầu tháng đến hôm nay, so với cùng số ngày của tháng trước, tối đa đến ngày cuối tháng đó.' : 'So hai khoảng bảy ngày đã kết thúc, không tính hôm nay.'} '
        'Dùng ngày Việt Nam và chi phí ròng theo MoneyFlow. Khi kỳ trước bằng 0 hoặc âm, chỉ hiện chênh lệch bằng tiền.',
    details: [
      if (available)
        '${previous.label} · ${dong(before)} ($previousCount giao dịch)',
      if (available)
        for (final entry in deltas.entries)
          '${entry.key} tăng ${dong(entry.value)}',
    ],
  );
}

/// Integer rounding avoids a fractional đồng even with large posting values.
int? forecast({
  required int fullDays,
  required int daysInMonth,
  required int spent,
  required bool hasHistory,
}) {
  if (!hasHistory || fullDays < 7 || spent < 0) return null;
  final projected =
      (BigInt.from(spent) * BigInt.from(daysInMonth) +
          BigInt.from(fullDays ~/ 2)) ~/
      BigInt.from(fullDays);
  return projected.isValidInt ? projected.toInt() : null;
}

typedef _BudgetResult = ({
  String name,
  int target,
  int spent,
  int? estimate,
  Period period,
  int count,
  int completedSpend,
  bool monthly,
});

Insight? _budgets(
  List<Charge> charges,
  List<SpendingCap> budgets,
  Period month,
  DateTime firstDay,
) {
  final now = month.end;
  final days = DateTime.utc(now.year, now.month + 1, 0).day;
  final results = <_BudgetResult>[];
  for (final cap in budgets) {
    if (cap.target <= 0) continue;
    final period = cap.customPeriod ?? month;
    if (!period.contains(now)) continue;
    final rows = charges.where(
      (e) =>
          !e.day.isBefore(period.start) &&
          !e.day.isAfter(now) &&
          (cap.category.isEmpty || cap.category == e.category),
    );
    final spent = _spent(rows);
    final completedSpend = _spent(rows.where((e) => e.day.isBefore(now)));
    final estimate = cap.customPeriod == null
        ? forecast(
            fullDays: now.day - 1,
            daysInMonth: days,
            spent: completedSpend,
            hasHistory: !firstDay.isAfter(month.start),
          )
        : null;
    results.add((
      name: cap.name,
      target: cap.target,
      spent: spent,
      estimate: estimate,
      period: Period(period.start, now),
      completedSpend: completedSpend,
      monthly: cap.customPeriod == null,
      count: rows.map((e) => e.transaction).toSet().length,
    ));
  }
  if (results.isEmpty) return null;
  double risk(_BudgetResult b) =>
      (b.estimate != null && b.estimate! > b.spent ? b.estimate! : b.spent) /
      b.target;
  results.sort((a, b) => risk(b).compareTo(risk(a)));
  final top = results.first;
  final estimate = top.estimate;
  final reason = switch (estimate) {
    null when !top.monthly => 'Không dự báo cho ngân sách theo ngày tùy chọn.',
    null when now.day <= 7 => 'Chưa qua 7 ngày trọn vẹn để ước tính.',
    null when firstDay.isAfter(month.start) =>
      'Chưa có lịch sử từ đầu tháng để ước tính.',
    null when top.completedSpend < 0 => 'Chưa ước tính vì chi ròng âm.',
    null => 'Không đủ cơ sở để ước tính.',
    _ =>
      'Ước tính cuối tháng ${dong(estimate)}${estimate > top.target ? ', vượt ${dong(estimate - top.target)}' : ''}.',
  };
  return Insight(
    rule: InsightRule.budget,
    period: top.period,
    value: '${percent(top.spent / top.target * 100)} đã dùng',
    summary:
        '${top.name} · ${dong(top.spent)} / ${dong(top.target)}. ${top.spent > top.target ? 'Đã vượt ${dong(top.spent - top.target)}. ' : ''}$reason',
    sample: '${top.count} giao dịch · ${results.length} ngân sách đang áp dụng',
    attention: risk(top) > 1,
    explanation:
        'Ưu tiên ngân sách có tỷ lệ chi thực tế hoặc dự báo cao nhất. Không cộng các ngân sách trùng phạm vi. '
        'Dự báo giả định nhịp chi không đổi, lấy chi ròng đến hết hôm qua chia cho số ngày đã qua rồi nhân $days ngày. '
        'Chỉ áp dụng cho ngân sách tháng, khi sổ có lịch sử từ đầu tháng, qua ít nhất 7 ngày trọn vẹn và chi ròng không âm.',
    details: [
      if (estimate != null)
        '${dong(top.completedSpend)} ÷ ${now.day - 1} ngày × $days ngày ≈ ${dong(estimate)}',
      for (final b in results.skip(1))
        '${b.name} · ${b.period.label} · ${dong(b.spent)} / ${dong(b.target)}${b.estimate == null ? '' : ' · Ước tính ${dong(b.estimate!)}'}',
    ],
  );
}

/// Compare a charge with its own preceding 90 *calendar* days. Excluding the
/// whole day means no self-reference, even for split purchases or ties.
typedef Unusual = ({Charge row, double median, int sample});
List<Unusual> unusualCharges(List<Charge> charges, Period period) {
  final positive = <String, List<Charge>>{};
  for (final item in charges) {
    if (item.amount > 0 && !item.day.isAfter(period.end)) {
      (positive[item.category] ??= []).add(item);
    }
  }
  final results = <Unusual>[];
  for (final entries in positive.values) {
    final days = entries.map((e) => e.day).where(period.contains).toSet();
    for (final day in days) {
      final first = day.subtract(const Duration(days: 90));
      final history = [
        for (final e in entries)
          if (!e.day.isBefore(first) && e.day.isBefore(day)) e.amount,
      ];
      if (history.length < 5) continue;
      history.sort();
      final median =
          (history[history.length ~/ 2] + history[(history.length - 1) ~/ 2]) /
          2;
      for (final item in entries.where(
        (e) => e.day == day && e.amount > median * 3,
      )) {
        results.add((row: item, median: median, sample: history.length));
      }
    }
  }
  results.sort(
    (a, b) => (b.row.amount / b.median).compareTo(a.row.amount / a.median),
  );
  return results;
}

Insight? _outliers(List<Charge> charges, Period period) {
  final results = unusualCharges(charges, period);
  if (results.isEmpty) return null;
  final high = results.first;
  // With even sample sizes a median may fall between two whole đồng.
  String median(double n) => n == n.floor()
      ? dong(n.floor())
      : dong(n.floor()).replaceFirst(' ₫', ',5 ₫');
  String detail(Unusual e) =>
      '${fullDate(e.row.day)} · ${e.row.category} · ${dong(e.row.amount)} so với trung vị ${median(e.median)}';
  return Insight(
    rule: InsightRule.unusual,
    period: period,
    value: dong(high.row.amount),
    summary:
        '${high.row.category} ngày ${shortDate(high.row.day)} cao hơn 3 lần trung vị ${median(high.median)}.',
    sample:
        '${high.sample} khoản đối chiếu · ${results.length} khoản vượt ngưỡng',
    attention: true,
    explanation: 'Xét các khoản trong 7 ngày đến hôm nay. Mỗi khoản được so với ít nhất 5 khoản dương cùng danh mục trong sổ này ở 90 ngày trước ngày chi. Loại ngày đang xét và các khoản hoàn tiền. Đây chỉ là dấu hiệu để đối chiếu.',
    details: [for (final r in results) detail(r)],
  );
}

LedgerSummary summarizeBook({
  required List<Book> books,
  required Book book,
  required DateTime today,
  required DateTime? firstDay,
  required List<Charge> charges,
  required List<SpendingCap> budgets,
}) {
  if (firstDay == null || firstDay.isAfter(today)) {
    return LedgerSummary(books, selected: book);
  }
  final week = Period.weekEnding(today.subtract(const Duration(days: 1)));
  final month = Period(DateTime.utc(today.year, today.month), today);
  final lastMonthEnd = month.start.subtract(const Duration(days: 1));
  final previous = Period(
    DateTime.utc(today.year, today.month - 1),
    DateTime.utc(
      today.year,
      today.month - 1,
      today.day.clamp(1, lastMonthEnd.day),
    ),
  );
  final cards = [
    ?_budgets(charges, budgets, month, firstDay),
    ?_outliers(charges, Period.weekEnding(today)),
    _compare(charges, InsightRule.week, week, week.previousWeek, firstDay),
    _compare(charges, InsightRule.month, month, previous, firstDay),
  ];
  return LedgerSummary(
    books,
    selected: book,
    spentToday: _spent(charges.where((e) => e.day == today)),
    cards: [
      ...cards.where((card) => card.attention),
      ...cards.where((card) => !card.attention),
    ],
  );
}
