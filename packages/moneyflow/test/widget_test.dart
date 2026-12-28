import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/device.dart';
import 'package:moneyflow/assistant.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/main.dart';
import 'package:moneyflow/planning.dart';
import 'package:moneyflow/store.dart';

void main() {
  testWidgets('02B · local advice and reports without a model button', (
    tester,
  ) async {
    final store = MoneyStore.memory();
    addTearDown(store.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const MaterialApp(home: MoneySummary()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xem báo cáo'), findsOneWidget);
    expect(find.text('Thu và chi đang cân bằng.'), findsOneWidget);
    expect(find.byType(AdviceButton), findsNothing);
    expect(find.textContaining('Gemini'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final operation in [Operation.adjustment, Operation.revalue]) {
    testWidgets(
      'editing only the note preserves a negative ${operation.name}',
      (tester) async {
        final store = await _openTransaction(tester, operation, -500000);
        expect(find.text('-500000'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Ghi chú'),
          'Đã sửa',
        );
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        await _expectTransaction(tester, store, 'Đã sửa', -500000);
      },
    );

    testWidgets(
      'editing only the date preserves a negative ${operation.name}',
      (tester) async {
        final store = await _openTransaction(tester, operation, -500000);
        await tester.tap(find.text('Ngày: 10/02/2026'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('11'));
        final picker = tester.element(find.byType(DatePickerDialog));
        await tester.tap(
          find.text(MaterialLocalizations.of(picker).okButtonLabel),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        await _expectTransaction(
          tester,
          store,
          'Ban đầu',
          -500000,
          date: '2026-02-11',
        );
      },
    );

    testWidgets(
      'editing ${operation.name} rejects zero and accepts a decrease',
      (tester) async {
        final store = await _openTransaction(tester, operation, -500000);
        final amount = find.widgetWithText(TextField, 'Số tiền (₫)');
        await tester.enterText(amount, '0');
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Không thể sửa'), findsOneWidget);
        await _expectTransaction(tester, store, 'Ban đầu', -500000);

        await tester.enterText(amount, '-750000');
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        await _expectTransaction(tester, store, 'Ban đầu', -750000);
      },
    );
  }

  testWidgets('editing income rejects a negative amount', (tester) async {
    final store = await _openTransaction(tester, Operation.income, 500000);
    await tester.enterText(
      find.widgetWithText(TextField, 'Số tiền (₫)'),
      '-200000',
    );
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể sửa'), findsOneWidget);
    await _expectTransaction(tester, store, 'Ban đầu', 500000);
  });

  testWidgets('Z owns backups outside MoneyFlow settings', (tester) async {
    final store = MoneyStore.memory();
    addTearDown(store.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    expect(find.text('Đồng bộ dữ liệu'), findsNothing);
    expect(find.text('Sao lưu và khôi phục'), findsNothing);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Nhắc hạn công nợ'),
      250,
      scrollable: scrollable,
    );
    for (final label in [
      'Sao lưu và nhập xuất',
      'Sao lưu mã hóa',
      'Khôi phục từ file',
      'Nhập CSV',
    ]) {
      expect(find.text(label), findsNothing);
    }
  });

  testWidgets('compact screens refresh the balance after repeated writes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MoneyStore.memory();
    addTearDown(store.close);
    Future<void> showsAmount(int value) async {
      final amount = find.text(money(value));
      for (var frame = 0; frame < 30 && amount.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(amount, findsWidgets);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const MoneyFlow(deviceServices: false),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    final create = find.text('Tạo sổ tài chính').hitTestable();
    expect(create, findsOneWidget);
    await tester.tap(create);
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nguồn tiền').last);
    await tester.pumpAndSettle();
    final cash = (await tester.runAsync(() async {
      final book = rowId((await store.books()).single);
      return store.addAccount(
        book,
        'Tiền mặt',
        AccountKind.cash,
        initial: 5000000,
      );
    }))!;
    await showsAmount(5000000);
    await tester.runAsync(() => store.record(Operation.expense, 500000, cash));
    await showsAmount(4500000);
  });

  testWidgets(
    'dashboard shows actual ledger amounts and hides them on demand',
    (tester) async {
      await tester.view.resetForMoneyFlow();
      final store = MoneyStore.memory();
      addTearDown(store.close);
      await tester.runAsync(() async {
        await store.addBook('Cá nhân');
        final book = (await store.books()).single['id'] as String;
        final cash = await store.addAccount(
          book,
          'Tiền mặt',
          AccountKind.cash,
          initial: 5000000,
        );
        await store.record(
          Operation.expense,
          500000,
          cash,
          category: 'Ăn uống',
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeProvider.overrideWithValue(store)],
          child: const MoneyFlow(deviceServices: false),
        ),
      );
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tổng tài sản ròng'), findsOneWidget);
      expect(find.text('4.500.000 ₫'), findsWidgets);
      final netCard = find.byKey(const ValueKey('dashboard-net'));
      expect(
        find.descendant(
          of: netCard,
          matching: find.text('Thu chi trong tháng'),
        ),
        findsOneWidget,
      );
      final accountsSection = find.descendant(
        of: netCard,
        matching: find.byKey(const PageStorageKey('dashboard-accounts')),
      );
      final accountName = find.descendant(
        of: accountsSection,
        matching: find.byType(AccountTile),
      );
      await tester.ensureVisible(accountsSection);
      expect(accountName, findsNothing);
      await tester.tap(
        find.descendant(of: accountsSection, matching: find.text('Nguồn tiền')),
      );
      await tester.pumpAndSettle();
      expect(accountName, findsOneWidget);
      await tester.tap(
        find.descendant(of: accountsSection, matching: find.text('Nguồn tiền')),
      );
      await tester.pumpAndSettle();
      expect(accountName, findsNothing);
      await tester.tap(find.byTooltip('Ẩn hoặc hiện số tiền'));
      await tester.pumpAndSettle();
      expect(find.text('4.500.000 ₫'), findsNothing);
      expect(find.text('••••••'), findsWidgets);
      await tester.tap(find.text('Nguồn tiền').last);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsOneWidget);
    },
  );
  testWidgets(
    'reports stays selected when switching between rail and bottom bar in dark mode',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MoneyStore.memory();
      addTearDown(store.close);
      final container = ProviderContainer(
        overrides: [storeProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.read(themeProvider.notifier).select(ThemeMode.dark);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MoneyFlow(deviceServices: false),
        ),
      );
      await tester.pumpAndSettle();
      final rail = find.byType(NavigationRail);
      expect(tester.widget<NavigationRail>(rail).extended, isTrue);
      await tester.tap(
        find.descendant(of: rail, matching: find.text('Báo cáo')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationRail>(rail).selectedIndex, 4);
      expect(Theme.of(tester.element(rail)).brightness, Brightness.dark);

      tester.view.physicalSize = const Size(375, 812);
      await tester.pumpAndSettle();
      expect(rail, findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      await tester.tap(find.byTooltip('Tài sản'));
      await tester.pumpAndSettle();
      expect(find.text('Tài sản'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
    },
  );

  testWidgets('budget uses one book and compares monthly ledger expenses', (
    tester,
  ) async {
    final store = MoneyStore.memory();
    addTearDown(store.close);
    final budgets = await tester.runAsync(() async {
      await store.addBook('Cá nhân');
      final book = (await store.books()).single['id'] as String;
      final account = await store.addAccount(
        book,
        'Tiền mặt',
        AccountKind.cash,
      );
      await store.record(
        Operation.expense,
        85,
        account,
        category: 'Ăn uống',
        date: '2026-02-10',
      );
      await store.record(
        Operation.expense,
        40,
        account,
        category: 'Ăn uống',
        date: '2026-01-10',
      );
      await store.record(
        Operation.expense,
        90,
        account,
        category: 'Di chuyển',
        date: '2026-02-11',
      );
      await store.saveItem('budget', book, {
        'name': 'Ăn uống',
        'target': 100,
        'monthly': true,
        'category': 'Ăn uống',
      });
      return store.items('budget', book);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: MaterialApp(
          home: Scaffold(
            body: BudgetList(items: budgets!, period: '2026-02'),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('15 ₫'), findsOneWidget);
    expect(find.text('40 ₫'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.85,
    );
  });
  testWidgets('composition lists a net refund with its negative value', (
    tester,
  ) async {
    final store = MoneyStore.memory();
    addTearDown(store.close);
    final book = await tester.runAsync(() async {
      await store.addBook('Cá nhân');
      final id = (await store.books()).single['id'] as String;
      final cash = await store.addAccount(id, 'Tiền mặt', AccountKind.cash);
      await store.record(
        Operation.expense,
        50,
        cash,
        category: 'Ăn uống',
        date: '2026-02-10',
      );
      await store.record(
        Operation.refund,
        120,
        cash,
        category: 'Ăn uống',
        date: '2026-02-11',
      );
      return id;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: MaterialApp(
          home: Scaffold(
            body: ExpenseChart(book: book, period: '2026-02'),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('-70 ₫'), findsOneWidget);
    expect(find.text('Ăn uống'), findsOneWidget);
    expect(find.text('Chưa có chi tiêu trong kỳ.'), findsNothing);
  });
}

Future<MoneyStore> _openTransaction(
  WidgetTester tester,
  Operation operation,
  int amount,
) async {
  await tester.view.resetForMoneyFlow();
  final store = MoneyStore.memory();
  addTearDown(store.close);
  final tx = await tester.runAsync(() async {
    await store.addBook('Sổ thử');
    final book = rowId((await store.books()).single);
    final kind = operation == Operation.revalue
        ? AccountKind.asset
        : AccountKind.cash;
    final source = await store.addAccount(book, kind.label, kind);
    await store.record(
      operation,
      amount,
      source,
      note: 'Ban đầu',
      date: '2026-02-10',
    );
    return (await store.transactions()).single;
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storeProvider.overrideWithValue(store)],
      child: MaterialApp(home: Scaffold(body: TransactionTile(tx!))),
    ),
  );
  await tester.tap(find.text('Ban đầu'));
  await tester.pumpAndSettle();
  return store;
}

Future<void> _expectTransaction(
  WidgetTester tester,
  MoneyStore store,
  String note,
  int balance, {
  String date = '2026-02-10',
}) async {
  await tester.runAsync(() async {
    final tx = (await store.transactions()).single;
    expect(tx['note'], note);
    expect(tx['business_date'], date);
    final account = (await store.accounts()).singleWhere(
      (a) => a['id'] == tx['source_id'],
    );
    expect(account['balance'], balance);
  });
}

extension on TestFlutterView {
  Future<void> resetForMoneyFlow() async {
    physicalSize = const Size(420, 920);
    devicePixelRatio = 1;
    addTearDown(resetPhysicalSize);
    addTearDown(resetDevicePixelRatio);
  }
}
