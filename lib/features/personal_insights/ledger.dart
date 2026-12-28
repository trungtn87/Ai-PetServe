import 'package:moneyflow/finance.dart';
import 'package:moneyflow/insight_reader.dart';
import 'package:moneyflow/store.dart';

import 'insight.dart';
import 'spending.dart';

DateTime _day(String label) => DateTime.parse('${label}T00:00:00Z');

Future<LedgerSummary> readLedger(
  DateTime now,
  String? bookId, {
  String? databasePath,
}) async =>
    await readExistingMoneyFlow(
      (store) => summarizeLedger(store, now, bookId),
      databasePath: databasePath,
    ) ??
    const LedgerSummary([]);

Future<LedgerSummary> summarizeLedger(
  MoneyStore store,
  DateTime now,
  String? bookId,
) async {
  final books = [
    for (final item in await store.books())
      (id: item['id'] as String, name: item['name'] as String),
  ];
  final selected = bookId == null && books.length == 1
      ? books.first
      : books.where((e) => e.id == bookId).firstOrNull;
  if (selected == null) return LedgerSummary(books);

  final date = businessDate(now);
  final today = _day(date);
  final first =
      (await store.rows(
            '''
    SELECT MIN(business_date) AS first_day FROM transactions
    WHERE book_id=? AND revision=1 AND reversal_of IS NULL AND business_date<=?
  ''',
            [selected.id, date],
          )).single['first_day']
          as String?;
  if (first == null) return LedgerSummary(books, selected: selected);

  // The oldest of seven candidates needs its own 90 preceding days.
  var from = today.subtract(const Duration(days: 96));
  final budgets = <SpendingCap>[];
  for (final item in await store.items('budget', selected.id)) {
    Period? customPeriod;
    if (item['monthly'] != true) {
      customPeriod = Period(
        _day(item['start'] as String),
        _day(item['end'] as String),
      );
      if (!customPeriod.contains(today)) continue;
      if (customPeriod.start.isBefore(from)) from = customPeriod.start;
    }
    budgets.add((
      name: item['name'] as String,
      category: item['category'] as String? ?? '',
      target: item['target'] as int,
      customPeriod: customPeriod,
    ));
  }

  // Match MoneyStore.totals on the expense account side. Dropping both
  // reversed originals and their contra entries keeps per-charge samples
  // correct, including after revisions, split expenses and refunds.
  final rows = await store.rows(
    '''
    SELECT t.id,t.business_date,a.name,SUM(e.debit-e.credit) AS amount
    FROM entries e JOIN accounts a ON a.id=e.account_id
    JOIN transactions t ON t.id=e.transaction_id
    WHERE a.book_id=? AND a.kind='expense'
      AND t.revision=1 AND t.reversal_of IS NULL
      AND t.business_date>=? AND t.business_date<=?
    GROUP BY t.id,t.business_date,a.name
  ''',
    [selected.id, from.toIso8601String().substring(0, 10), date],
  );
  return summarizeBook(
    books: books,
    book: selected,
    today: today,
    firstDay: _day(first),
    budgets: budgets,
    charges: [
      for (final row in rows)
        (
          transaction: row['id'] as String,
          day: _day(row['business_date'] as String),
          category: row['name'] as String,
          amount: row['amount'] as int,
        ),
    ],
  );
}
