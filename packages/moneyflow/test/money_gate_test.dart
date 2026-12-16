import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/device.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/main.dart';
import 'package:moneyflow/store.dart';

void main() {
  for (final locked in [true, false]) {
    testWidgets(
      'Native command waits for PIN and never posts without confirmation (locked=$locked)',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({
          if (locked) PinStore.key: 'configured',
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
        if (locked) {
          expect(reads, 0);
          expect(find.text('Mở khóa MoneyFlow'), findsOneWidget);
          expect(find.byType(EntryPage), findsNothing);
        } else {
          expect(reads, 1);
          expect(find.byType(EntryPage), findsOneWidget);
          expect(find.text('45.000'), findsOneWidget);
        }
        expect(await tester.runAsync(() => store.transactions()), before);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
