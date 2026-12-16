import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/debt.dart';
import 'package:moneyflow/debt_page.dart';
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
