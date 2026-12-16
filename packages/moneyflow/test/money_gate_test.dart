import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/main.dart';
import 'package:moneyflow/store.dart';

void main() {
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
