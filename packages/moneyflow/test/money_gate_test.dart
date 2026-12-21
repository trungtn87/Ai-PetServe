import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/debt_page.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/planning.dart';
import 'package:moneyflow/main.dart';
import 'package:moneyflow/store.dart';

void main() {
  for (final page in MoneyPage.values) {
    testWidgets('task link opens ${page.name} without enabling reminders', (
      tester,
    ) async {
      final store = MoneyStore.memory();
      addTearDown(store.close);
      await tester.runAsync(() => store.addBook('Sổ mẫu'));
      const channel = MethodChannel('petserve/money');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'take') return page.path;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeProvider.overrideWithValue(store)],
          child: const MoneyFlow(),
        ),
      );
      await tester.pumpAndSettle();
      switch (page) {
        case MoneyPage.debts:
          expect(find.byType(DebtsPage), findsOneWidget);
        case MoneyPage.recurring:
          expect(
            tester.widget<PlanningPage>(find.byType(PlanningPage)).area,
            'recurring',
          );
        case MoneyPage.reminders:
          expect(
            find.text('Nhắc trước hạn và cảnh báo ngân sách').hitTestable(),
            findsOneWidget,
          );
      }
      expect(
        await tester.runAsync(() => store.setting('notifications')),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'recurring form maps legacy eight days to three and saves the new choice',
    (tester) async {
      final store = MoneyStore.memory();
      addTearDown(store.close);
      await tester.runAsync(() async {
        await store.addBook('Sổ mẫu');
        await store.saveItem('recurring', rowId((await store.books()).single), {
          'name': 'Lịch mẫu',
          'frequency': 'month',
          'start': '2040-02-20',
          'operation': 'expense',
          'amount': 100,
          'notice_days': 8,
        });
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeProvider.overrideWithValue(store)],
          child: const MaterialApp(home: PlanningPage(area: 'recurring')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lịch mẫu').last);
      await tester.pumpAndSettle();
      final selector = find.byType(SelectField<RecurringNotice>);
      expect(
        tester.widget<SelectField<RecurringNotice>>(selector).value,
        RecurringNotice.threeDays,
      );
      await tester.ensureVisible(selector);
      await tester.pumpAndSettle();
      await tester.tap(selector);
      await tester.pumpAndSettle();
      for (final option in RecurringNotice.values) {
        expect(find.text(option.label), findsWidgets);
      }
      await tester.tap(find.text('Không nhắc').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      final rows = await tester.runAsync(() => store.items('recurring'));
      expect(rows!.single['reminder'], 'none');
    },
  );

  testWidgets('new rule defaults to one day and explains the daily exception', (
    tester,
  ) async {
    final store = MoneyStore.memory();
    addTearDown(store.close);
    await tester.runAsync(() => store.addBook('Sổ mẫu'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const MaterialApp(home: PlanningPage(area: 'recurring')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    final selector = find.byType(SelectField<RecurringNotice>);
    final hint = find.textContaining('Lịch hằng ngày chỉ nhắc đúng ngày');
    expect(
      tester.widget<SelectField<RecurringNotice>>(selector).value,
      RecurringNotice.oneDay,
    );
    expect(hint, findsNothing);
    Future<void> frequency(String label) async {
      final field = find.widgetWithText(SelectField<String>, 'Chu kỳ');
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await frequency('Ngày');
    await tester.ensureVisible(hint);
    await tester.pumpAndSettle();
    expect(hint, findsOneWidget);
    expect(
      tester.getTopLeft(hint).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(selector).dy),
    );
    await frequency('Tuần');
    expect(hint, findsNothing);
    expect(
      tester.widget<SelectField<RecurringNotice>>(selector).value,
      RecurringNotice.oneDay,
    );
  });

  for (final legacyPin in [true, false]) {
    testWidgets(
      'Native command opens directly and never posts without confirmation (legacyPin=$legacyPin)',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({
          if (legacyPin) 'app_pin_v1': 'configured',
        });
        final store = MoneyStore.memory();
        addTearDown(store.close);
        await tester.runAsync(() async {
          await store.addBook('Sổ thử');
          await store.addAccount(
            rowId((await store.books()).single),
            'Tiền mặt',
            AccountKind.cash,
            initial: 500000,
          );
        });
        final before = await tester.runAsync(() => store.transactions());
        const channel = MethodChannel('petserve/money');
        final messenger = tester.binding.defaultBinaryMessenger;
        var reads = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'schedule') return null;
          expect(call.method, 'take');
          reads++;
          return 'Sáng nay ăn phở 45k';
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storeProvider.overrideWithValue(store)],
            child: const MoneyFlow(),
          ),
        );
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(find.text('Mở khóa MoneyFlow'), findsNothing);
        expect(reads, 1);
        expect(find.byType(EntryPage), findsOneWidget);
        expect(find.text('45.000'), findsOneWidget);
        expect(await tester.runAsync(() => store.transactions()), before);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
