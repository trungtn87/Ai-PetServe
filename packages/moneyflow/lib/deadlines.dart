import 'command.dart';
import 'debt.dart';
import 'finance.dart';
import 'main.dart' show kind, rowId, rowName;
import 'planning.dart';
import 'store.dart';

typedef MoneyDue = ({String date, String name, MoneyPage page});
typedef MoneyAgenda = ({String today, bool enabled, List<MoneyDue> dues});

/// Actual due dates, independent of notification offsets and the 50 alarm cap.
Future<MoneyAgenda> moneyAgenda(MoneyStore store, {DateTime? now}) async {
  final today = businessDate(now ?? DateTime.now());
  final until = shiftDate(today, 7);
  final dues = <MoneyDue>[];
  await for (final loan in activeLoans(store, today)) {
    for (final period in loan.periods) {
      if (period.remaining > 0 &&
          period.due.compareTo(today) >= 0 &&
          period.due.compareTo(until) <= 0) {
        dues.add((date: period.due, name: loan.name, page: MoneyPage.debts));
      }
    }
  }
  final manual = await manualDue(store, today);
  if (manual != null && manual.compareTo(until) <= 0) {
    dues.add((date: manual, name: 'Trả nợ', page: MoneyPage.reminders));
  }
  for (final item in await store.items('recurring')) {
    if (item['enabled'] == false) continue;
    for (final date in occurrenceDates(item, today, until)) {
      dues.add((date: date, name: rowName(item), page: MoneyPage.recurring));
    }
  }
  dues.sort((a, b) => a.date.compareTo(b.date));
  return (
    today: today,
    enabled: await store.setting('notifications') == 'yes',
    dues: dues,
  );
}

Future<String?> manualDue(MoneyStore store, String today) async {
  final date = await store.setting('manual_due');
  return date != null && validDate(date) && date.compareTo(today) >= 0
      ? date
      : null;
}

Stream<({DataRowMap detail, String name, List<LoanPeriod> periods})>
activeLoans(MoneyStore store, String today) async* {
  final accounts = {
    for (final account in await store.accounts()) rowId(account): account,
  };
  for (final detail in await store.items('account_details')) {
    final id = rowId(detail);
    final account = accounts[id];
    if (account == null || !kind(account).isDebt || account['archived'] == 1) {
      continue;
    }
    yield (
      detail: detail,
      name: rowName(account),
      periods: await store.debtPeriods(id, today, details: detail),
    );
  }
}
