import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/insight_reader.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/personal_insights/insight.dart';
import 'package:petserve/features/personal_insights/ledger.dart';
import 'package:petserve/features/personal_insights/spending.dart';

const _book = (id: 'a', name: 'Cá nhân');
final _today = DateTime.utc(2026, 4, 11);

Charge _charge(int day, int amount, [String category = 'Ăn']) => (
  transaction: '$day/$amount/$category',
  day: DateTime.utc(2026, 4, day),
  category: category,
  amount: amount,
);

LedgerSummary _summary(
  List<Charge> charges, {
  DateTime? firstDay,
  List<SpendingCap> budgets = const [],
}) => summarizeBook(
  books: [_book],
  book: _book,
  today: _today,
  firstDay: firstDay ?? DateTime.utc(2025),
  charges: charges,
  budgets: budgets,
);

Insight _card(LedgerSummary ledger, InsightRule rule) =>
    ledger.cards.singleWhere((e) => e.rule == rule);

// Bypass the normal write transaction wrapper so SQLite itself must
// enforce read-only mode, even within the already-open read snapshot.
Future<void> _attemptWrite(MoneyStore store) => store.write(
  'INSERT INTO books(id,name,created_at) VALUES (?,?,?)',
  ['test', 'Ghi bị chặn', '2026-04-11'],
);

void main() {
  test('Bảy ngày đã kết thúc, ba mức tăng cao nhất và kỳ trước bằng 0', () {
    final summary = _summary([
      _charge(-3, 1000000),
      _charge(4, 1100000),
      _charge(7, 80000, 'Xe'),
      _charge(8, 50000, 'Nhà'),
      _charge(10, 20000, 'Sách'),
      _charge(11, 999000),
      _charge(12, 10000000),
    ]);
    expect(summary.spentToday, 999000);
    final week = _card(summary, InsightRule.week);
    expect(week.period.label, '4/4 – 10/4/2026');
    expect(week.value, '1.250.000 ₫');
    expect(week.summary, contains('Tăng 250.000 ₫ (25%)'));
    expect(week.details.skip(1), [
      'Ăn tăng 100.000 ₫',
      'Xe tăng 80.000 ₫',
      'Nhà tăng 50.000 ₫',
    ]);
    expect(summary.cards.map((e) => e.rule), [
      InsightRule.week,
      InsightRule.month,
    ]);
    final zero = _card(_summary([_charge(8, 150)]), InsightRule.week);
    expect(zero.summary, 'Tăng 150 ₫ so với kỳ trước.');
    expect(
      _card(
        _summary([_charge(11, 5)], firstDay: _today),
        InsightRule.week,
      ).value,
      contains('Chưa có lịch sử'),
    );
  });

  test('Dự báo chỉ dùng ngày trọn vẹn và tách phạm vi từng ngân sách', () {
    const overall = (
      name: 'Cả sổ',
      category: '',
      target: 2500000,
      customPeriod: null,
    );
    const home = (
      name: 'Nhà',
      category: 'Nhà',
      target: 2000000,
      customPeriod: null,
    );
    final rows = [_charge(1, 1000000), _charge(11, 500000, 'Nhà')];
    final budget = _card(
      _summary(rows, budgets: [home, overall]),
      InsightRule.budget,
    );
    expect(budget.value, '60% đã dùng');
    expect(
      budget.summary,
      contains('Ước tính cuối tháng 3.000.000 ₫, vượt 500.000 ₫'),
    );
    expect(budget.details.first, contains('1.000.000 ₫ ÷ 10 ngày × 30 ngày'));
    expect(budget.details.last, contains('500.000 ₫ / 2.000.000 ₫'));
    expect(budget.attention, isTrue);
    expect(
      forecast(fullDays: 6, daysInMonth: 30, spent: 60000, hasHistory: true),
      isNull,
    );
    expect(
      forecast(fullDays: 7, daysInMonth: 30, spent: 70000, hasHistory: true),
      300000,
    );
    expect(
      forecast(fullDays: 10, daysInMonth: 30, spent: -1, hasHistory: true),
      isNull,
    );
    final partial = _summary(
      [_charge(3, 10000)],
      firstDay: DateTime.utc(2026, 4, 3),
      budgets: [overall],
    );
    expect(
      _card(partial, InsightRule.budget).summary,
      contains('Chưa có lịch sử từ đầu tháng'),
    );
  });

  test('Ngưỡng nghiêm ngặt, đúng 90 ngày và đủ 5 khoản dương cùng loại', () {
    final period = Period.weekEnding(_today);
    final rows = [
      _charge(11 - 91, 1),
      _charge(11 - 90, 10),
      _charge(4, 10),
      _charge(5, 20),
      _charge(6, 25),
      _charge(7, 50, 'Khác'),
      _charge(8, -100),
      _charge(11, 60),
      _charge(11, 61),
    ];
    expect(unusualCharges(rows, period), isEmpty);
    rows.add(_charge(9, 30));
    final result = unusualCharges(rows, period).single;
    expect(result.sample, 5);
    expect(result.median, 20);
    expect(result.row.amount, 61);
    rows.add(_charge(10, 21));
    expect(unusualCharges(rows, period), isEmpty);
    rows.add(_charge(11, 62));
    expect(unusualCharges(rows, period).single.median, 20.5);
    expect(
      _card(_summary(rows), InsightRule.unusual).summary,
      contains('20,5 ₫'),
    );
  });

  test(
    'Khớp báo cáo MoneyFlow sau sửa, hủy, hoàn, vay trả và chuyển sổ',
    () async {
      final store = MoneyStore.memory();
      addTearDown(store.close);
      await store.addBook('Riêng');
      final id = (await store.books()).single['id'] as String;
      await store.addBook('Chung');
      final other =
          (await store.books()).singleWhere((b) => b['id'] != id)['id']
              as String;
      final cash = await store.addAccount(id, 'Ví', AccountKind.cash);
      final bank = await store.addAccount(other, 'Khác', AccountKind.bank);
      final debt = await store.addAccount(id, 'Vay', AccountKind.payable);
      await store.record(Operation.income, 10000, cash, date: '2024-01-01');
      await store.record(Operation.expense, 900, bank, date: '2024-03-31');
      await store.record(Operation.expense, 100, cash, date: '2024-02-29');
      await store.record(Operation.expense, 80, cash, date: '2024-03-30');
      const date = '2024-03-31';
      final tx = await store.record(
        Operation.expense,
        700,
        cash,
        category: 'Ăn',
        date: '2024-03-29',
      );
      await store.revise(tx, amount: 100, date: date);
      await store.revise(
        await store.record(Operation.expense, 200, cash, date: date),
      );
      await store.record(
        Operation.expense,
        100,
        cash,
        splits: [(name: 'Ăn', amount: 60), (name: 'Xe', amount: 40)],
        date: date,
      );
      await store.record(
        Operation.refund,
        20,
        cash,
        category: 'Ăn',
        date: date,
      );
      await store.record(
        Operation.transfer,
        300,
        cash,
        counterpart: bank,
        fee: 5,
        date: date,
      );
      await store.record(
        Operation.borrow,
        1200,
        cash,
        counterpart: debt,
        date: date,
      );
      await store.record(
        Operation.repay,
        400,
        cash,
        counterpart: debt,
        date: date,
      );
      await store.record(
        Operation.borrowingInterest,
        10,
        cash,
        counterpart: debt,
        date: date,
      );
      await store.record(Operation.expense, 700, cash, date: '2024-04-01');
      await store.saveItem('budget', id, {
        'name': 'Ăn',
        'category': 'Ăn',
        'target': 200,
        'monthly': true,
      });
      await store.saveItem('budget', id, {
        'name': 'Theo kỳ',
        'category': 'Xe',
        'target': 1000,
        'monthly': false,
        'start': '2023-09-01',
        'end': '2024-04-01',
      });
      final now = DateTime.utc(2024, 3, 30, 17);
      final choose = await summarizeLedger(store, now, null);
      expect(choose.books, hasLength(2));
      expect(choose.selected, isNull);
      expect((await summarizeLedger(store, now, 'đã xóa')).cards, isEmpty);
      expect((await summarizeLedger(store, now, other)).spentToday, 900);
      expect(
        (await summarizeLedger(
          store,
          now.subtract(const Duration(seconds: 1)),
          id,
        )).spentToday,
        80,
      );
      final actual = await summarizeLedger(store, now, id);
      Future<int> native(String from, String until) async => FinancialSummary(
        await store.totals(book: id, from: from, until: until),
      ).expense;
      expect(actual.spentToday, 195);
      expect(actual.spentToday, await native(date, '2024-04-01'));
      final month = _card(actual, InsightRule.month);
      expect(month.value, '275 ₫');
      expect(month.value, dong(await native('2024-03-01', '2024-04-01')));
      expect(month.details.first, contains('1/2 – 29/2/2024 · 100 ₫'));
      expect(
        _card(actual, InsightRule.week).value,
        dong(await native('2024-03-24', date)),
      );
      final budget = _card(actual, InsightRule.budget);
      expect(budget.value, '70% đã dùng');
      expect(budget.details.last, contains('40 ₫ / 1.000 ₫'));
    },
  );

  test('Chỉ thấy thay đổi đã chốt khi MoneyFlow đang ghi cùng sổ', () async {
    final folder = await Directory.systemTemp.createTemp('z_insights_wal_');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/moneyflow.sqlite';
    final writer = MoneyStore.onDevice(databasePath: path);
    addTearDown(writer.close);
    await writer.addBook('Sổ đã có');
    await writer.transaction(() async {
      await writer.addBook('Sổ chưa chốt');
      final snapshot = await readLedger(_today, null, databasePath: path);
      expect(snapshot.books.single.name, 'Sổ đã có');
      expect(snapshot.spentToday, isNull);
    });
    final latest = await readLedger(_today, null, databasePath: path);
    expect(latest.books, hasLength(2));
    expect(latest.selected, isNull);
  });

  test(
    'Tệp vắng, phiên bản khác và kết nối chỉ đọc đều không tạo hoặc sửa sổ',
    () async {
      final folder = await Directory.systemTemp.createTemp('z_insights_');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/moneyflow.sqlite');
      Future<LedgerSummary> read() =>
          readLedger(_today, null, databasePath: file.path);
      expect((await read()).books, isEmpty);
      expect(folder.listSync(), isEmpty);
      final db = MoneyStore.onDevice(databasePath: file.path);
      await db.addBook('Sổ thử');
      final id = (await db.books()).single['id'] as String;
      final cash = await db.addAccount(id, 'Ví', AccountKind.cash);
      await db.record(Operation.expense, 1200, cash, date: '2026-04-11');
      await db.close();
      final before = await file.readAsBytes();
      expect((await read()).spentToday, 1200);
      await expectLater(
        readExistingMoneyFlow(_attemptWrite, databasePath: file.path),
        throwsA(predicate((error) => error.toString().contains('readonly'))),
      );
      expect((await read()).books, hasLength(1));
      expect(await file.readAsBytes(), before);
      final legacy = MoneyStore.onDevice(databasePath: file.path);
      await legacy.write('PRAGMA user_version=1', []);
      await legacy.close();
      final old = await file.readAsBytes();
      await expectLater(read(), throwsStateError);
      expect(await file.readAsBytes(), old);
      expect(
        folder.listSync().where((e) => e.path.contains('.pre-v')),
        isEmpty,
      );
    },
  );
}
