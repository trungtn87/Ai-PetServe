import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/debt.dart';
import 'package:moneyflow/debt_page.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/main.dart' show storeProvider;
import 'package:moneyflow/store.dart';

const _today = '2026-12-16';
const _terms = LoanTerms(
  mode: LoanMode.interestOnly,
  start: '2026-11-16',
  firstDue: _today,
  maturity: '2027-04-15',
  months: 1,
  anchor: 16,
  basis: LoanBasis.periodic,
  flat: false,
  bp: 600,
);

class _Store extends Fake implements MoneyStore {
  final history = <DataRowMap>[];
  final periods = <LoanPeriod>[];
  final writes = <DataRowMap>[];
  LoanTerms? extension;

  @override
  Future<List<DataRowMap>> debtHistory(String id, {bool audit = false}) async =>
      history;

  @override
  Future<List<LoanPeriod>> debtPeriods(
    String id,
    String today, {
    DataRowMap? details,
  }) async => periods;

  @override
  Future<void> editAccount(
    String id,
    String name, {
    required bool archived,
    required int position,
    required String color,
    required String icon,
    DataRowMap details = const {},
    int? initial,
    String? initialDate,
    bool debtEdit = false,
    int? expectedRevision,
  }) async {
    writes.add(details);
  }

  @override
  Future<void> extendDebt(String debt, LoanTerms next) async {
    extension = next;
  }
}

Future<_Store> _open(
  WidgetTester tester, {
  DataRowMap extra = const {},
  bool extend = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 1500);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = _Store();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storeProvider.overrideWithValue(store)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DebtForm(
                    books: const [],
                    account: const {
                      'id': 'loan',
                      'book_id': 'book',
                      'name': 'Vay thử',
                      'kind': 'payable',
                      'position': 0,
                      'color': 'green',
                      'icon': 'bank',
                      'revision': 1,
                    },
                    original: 1000000,
                    details: {'loan': _terms.toJson(), ...extra},
                    asOf: _today,
                    extend: extend,
                  ),
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, 'Mở');
  return store;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _date(WidgetTester tester, String label, String value) async {
  await _tap(tester, label);
  final dialog = find.byType(DatePickerDialog);
  final strings = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(strings.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    value,
  );
  await _tap(tester, strings.okButtonLabel);
}

Future<void> _moveFirst(WidgetTester tester) async {
  await _date(tester, 'Ngày thanh toán đầu tiên', '03/15/2027');
  await _tap(tester, 'Lưu');
}

void main() {
  test(
    'payment and extension invalidate a stale edit without losing history',
    () async {
      var store = MoneyStore.memory();
      addTearDown(() => store.close());
      await store.addBook('Sổ thử');
      final book = (await store.books()).single['id'] as String;
      final cash = await store.addAccount(
        book,
        'Tiền',
        AccountKind.cash,
        initial: 100000,
      );
      final id = await store.addAccount(
        book,
        'Vay thử',
        AccountKind.payable,
        initial: 1000000,
        initialDate: _terms.start,
        details: {'loan': _terms.toJson(), 'due': _terms.maturity},
      );
      Future<void> edit(int revision, DataRowMap details) => store.editAccount(
        id,
        'Vay thử',
        archived: false,
        position: 0,
        color: 'green',
        icon: 'bank',
        debtEdit: true,
        expectedRevision: revision,
        details: {...details, 'note': 'Sửa'},
      );
      final original = await store.debtDetails(id);
      await store.recordDebtPayment(
        debt: id,
        funding: cash,
        principal: 0,
        interest: 4000,
        actualInterest: 4000,
        date: _today,
        due: _today,
      );
      final history = await store.debtHistory(id, audit: true);
      await expectLater(edit(1, original), throwsStateError);
      final paid = await store.debtDetails(id);
      expect(paid['actual_interest'], {_today: 4000});
      final next = LoanTerms.fromJson({
        ..._terms.toJson(),
        'start': _terms.maturity,
        'first_due': '2027-05-16',
        'maturity': '2027-06-16',
      });
      await store.extendDebt(id, next);
      await expectLater(edit(2, paid), throwsStateError);
      final extended = await store.debtDetails(id);
      expect(extended['loan'], next.toJson());
      expect(extended['past_periods'], isNotEmpty);
      await edit(3, {
        ...extended,
        'actual_interest': {_today: 0},
        'past_periods': [],
      });
      expect(await store.debtDetails(id), {...extended, 'note': 'Sửa'});
      expect(await store.debtHistory(id, audit: true), history);
      final backup = await store.backupEvents();
      await store.close();
      store = MoneyStore.memory();
      await store.restoreEvents(backup);
      expect(await store.debtDetails(id), {...extended, 'note': 'Sửa'});
      await edit(4, {'due': next.maturity});
      expect(await store.debtDetails(id), {
        'due': next.maturity,
        'note': 'Sửa',
        'interest_bp': next.bp,
      });
      expect(await store.debtHistory(id, audit: true), history);
    },
  );

  for (final source in ['locked_periods', 'actual_interest']) {
    testWidgets('protect a future period with $source and no cash movement', (
      tester,
    ) async {
      final store = await _open(
        tester,
        extra: {
          source: {
            '2027-01-16': source == 'actual_interest'
                ? 0
                : {'principal': 0, 'interest': 5000},
          },
        },
      );
      await _moveFirst(tester);
      expect(find.textContaining('Kỳ 16/01/2027 đã'), findsOneWidget);
      expect(find.text('Bỏ kỳ'), findsNothing);
      expect(store.writes, isEmpty);
    });
  }

  testWidgets(
    'confirmed change prunes orphan dates but keeps past and active data',
    (tester) async {
      const past = '2026-11-16';
      const orphan = '2026-11-20';
      const lock = {'principal': 0, 'interest': 5000};
      final store = await _open(
        tester,
        extra: {
          'past_periods': [
            {'due': past, ...lock},
          ],
          'actual_interest': {past: 2000, orphan: 100, _terms.maturity: 0},
          'locked_periods': {past: lock, orphan: lock, _terms.maturity: lock},
        },
      );
      await _moveFirst(tester);
      await _tap(tester, 'Bỏ kỳ');
      expect(store.writes.single['actual_interest'], {
        past: 2000,
        _terms.maturity: 0,
      });
      expect(store.writes.single['locked_periods'], {
        past: lock,
        _terms.maturity: lock,
      });
    },
  );

  testWidgets('a generated due date cannot overlap a pre-extension period', (
    tester,
  ) async {
    final store = await _open(
      tester,
      extra: {
        'past_periods': [
          {'due': _terms.start, 'principal': 0, 'interest': 5000},
        ],
      },
    );
    await _date(tester, 'Bắt đầu tính lãi', '09/16/2026');
    await _date(tester, 'Ngày thanh toán đầu tiên', '10/16/2026');
    await _tap(tester, 'Lưu');
    expect(find.textContaining('16/11/2026'), findsOneWidget);
    expect(store.writes, isEmpty);
    expect(find.byType(DebtForm), findsOneWidget);
  });

  testWidgets(
    'flexible repayment clears fixed schedule metadata after confirmation',
    (tester) async {
      const past = '2026-11-16';
      const lock = {'principal': 0, 'interest': 5000};
      final store = await _open(
        tester,
        extra: {
          'past_periods': [
            {'due': past, ...lock},
          ],
          'locked_periods': {past: lock},
          'actual_interest': {past: 0},
          'closed_date': past,
        },
      );
      store.history.add({'input': '{"debtDue":"2026-11-16"}'});
      await _tap(tester, LoanMode.interestOnly.label);
      await tester.tap(find.text(LoanMode.flexible.label).last);
      await tester.pumpAndSettle();
      await _tap(tester, 'Lưu');
      expect(store.writes, isEmpty);
      await _tap(tester, 'Bỏ kỳ');
      for (final key in [
        'loan',
        'past_periods',
        'locked_periods',
        'actual_interest',
        'closed_date',
      ]) {
        expect(store.writes.single, isNot(contains(key)));
      }
    },
  );

  testWidgets('editing an existing rate updates both stored rates', (
    tester,
  ) async {
    final store = await _open(tester, extra: {'interest_bp': _terms.bp});
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Lãi suất theo hợp đồng'),
      '7,25',
    );
    await _tap(tester, 'Lưu');
    final data = store.writes.single;
    expect((data['loan'] as DataRowMap)['bp'], 725);
    expect(data['interest_bp'], 725);
  });

  testWidgets('confirm removing an unused first payment due today', (tester) async {
    final store = await _open(tester);
    await _moveFirst(tester);
    expect(store.writes, isEmpty);
    expect(
      find.text('Lịch cũ có kỳ 16/12/2026 đã đến hạn nhưng chưa có giao dịch. Bỏ kỳ này khỏi lịch?'),
      findsOneWidget,
    );
    await _tap(tester, 'Bỏ kỳ');
    final loan = LoanTerms.fromJson(store.writes.single['loan'] as DataRowMap);
    expect(loan.dueDates(), ['2027-03-15', '2027-04-15']);
    expect(find.byType(DebtForm), findsNothing);
  });

  testWidgets('keep leaves edits in the form without saving', (tester) async {
    final store = await _open(tester);
    await _moveFirst(tester);
    await _tap(tester, 'Giữ lại');
    expect(store.writes, isEmpty);
    expect(find.text('15/03/2027'), findsOneWidget);
    await _tap(tester, 'Lưu');
    expect(find.text('Bỏ kỳ'), findsOneWidget);
  });

  testWidgets('transaction blocks removal with the exact due date', (tester) async {
    final store = await _open(tester);
    store.history.add({'input': '{"debtDue":"2026-12-16"}'});
    await _moveFirst(tester);
    expect(find.textContaining('Kỳ 16/12/2026 đã có giao dịch.'), findsOneWidget);
    expect(find.text('Bỏ kỳ'), findsNothing);
    expect(store.writes, isEmpty);
  });

  testWidgets('future transactions still block before confirmation', (tester) async {
    final store = await _open(tester);
    store.history.add({'input': '{"debtDue":"2027-01-16"}'});
    await _moveFirst(tester);
    expect(find.text('Giữ ngày của những kỳ đã có giao dịch.'), findsOneWidget);
    expect(store.writes, isEmpty);
  });

  for (final source in ['locked_periods', 'actual_interest', 'paid']) {
    testWidgets('protect a due period with $source', (tester) async {
      final store = await _open(tester, extra: {
        if (source == 'locked_periods')
          source: {_today: {'principal': 0, 'interest': 5000}},
        if (source == 'actual_interest') source: {_today: 0},
      });
      if (source == 'paid') {
        store.periods.add(
          LoanPeriod(_today, 0, 5000, (principal: 0, interest: 100)),
        );
      }
      await _moveFirst(tester);
      expect(find.textContaining('Kỳ 16/12/2026 đã'), findsOneWidget);
      expect(find.text('Bỏ kỳ'), findsNothing);
      expect(store.writes, isEmpty);
    });
  }

  testWidgets('switching to flexible removes the old schedule only after consent', (tester) async {
    final store = await _open(tester);
    await _tap(tester, LoanMode.interestOnly.label);
    await tester.tap(find.text(LoanMode.flexible.label).last);
    await tester.pumpAndSettle();
    await _tap(tester, 'Lưu');
    expect(store.writes, isEmpty);
    await _tap(tester, 'Bỏ kỳ');
    expect(store.writes.single.containsKey('loan'), isFalse);
  });

  testWidgets('note and rate edits save immediately', (tester) async {
    final store = await _open(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Ghi chú'), 'Thử');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Lãi suất theo hợp đồng'),
      '7',
    );
    await _tap(tester, 'Lưu');
    final data = store.writes.single;
    expect(data['note'], 'Thử');
    final loan = LoanTerms.fromJson(data['loan'] as DataRowMap);
    expect(loan.bp, 700);
    expect(loan.dueDates(), _terms.dueDates());
  });

  testWidgets('extension still starts at the old maturity', (tester) async {
    final store = await _open(tester, extend: true);
    await _date(tester, 'Ngày đáo hạn', '06/15/2027');
    await _date(tester, 'Ngày thanh toán đầu tiên', '05/15/2027');
    await _tap(tester, 'Lưu');
    expect(find.text('Gia hạn khoản vay?'), findsOneWidget);
    await _tap(tester, 'Xác nhận');
    expect(store.extension!.start, _terms.maturity);
    expect(store.writes, isEmpty);
  });
}
