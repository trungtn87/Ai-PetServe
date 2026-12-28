import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/planning.dart' show shiftDate;
import 'package:moneyflow/store.dart';
import 'package:petserve/features/actions/action_card.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/tasks/tasks_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const app = MethodChannel('petserve/app');
  final tasks = AlarmPlatform.instance.channel;
  late MoneyStore store;
  late List<String> pages;
  late String book;

  setUp(() async {
    store = MoneyStore.memory();
    addTearDown(store.close);
    await store.addBook('Sổ thử');
    book = (await store.books()).single['id'] as String;
    pages = [];
    messenger.setMockMethodCallHandler(app, (call) async {
      expect(call.method, 'openMoney');
      pages.add(call.arguments as String);
      return null;
    });
    messenger.setMockMethodCallHandler(tasks, (call) async {
      if (call.method == 'listReminders') return [];
      expect(call.method, 'loadTasksSnapshot');
      return {'active': [], 'done': [], 'missed': [], 'mode': 'exact'};
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(app, null);
      messenger.setMockMethodCallHandler(tasks, null);
    });
  });

  Future<void> seed() async {
    final today = businessDate(DateTime.now());
    await store.addAccount(
      book,
      'Vay mẫu',
      AccountKind.payable,
      initial: 100,
      details: {'due': today},
    );
    await store.setSetting('manual_due', shiftDate(today, 2));
    for (final days in [1, 7, 8]) {
      await store.saveItem('recurring', book, {
        'name': 'Hạn mẫu $days',
        'frequency': 'month',
        'start': shiftDate(today, days),
        'reminder': 'none',
      });
    }
  }

  Future<void> screen(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: TasksScreen(ledger: store)));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Việc separates due dates, keeps reminders off and opens only MoneyFlow pages',
    (tester) async {
      await tester.runAsync(seed);
      await screen(tester);
      expect(find.text('Nhắc MoneyFlow đang tắt'), findsOneWidget);
      expect(find.text('MoneyFlow'), findsOneWidget);
      expect(find.text('Hôm nay bạn không còn việc nào.'), findsNothing);
      await tester.tap(find.text('Cài đặt'));
      await tester.tap(find.text('Vay mẫu'));
      expect(find.byTooltip('Thao tác với việc'), findsNothing);
      await tester.tap(find.text('Sắp tới'));
      await tester.pumpAndSettle();
      expect(find.text('MoneyFlow'), findsNWidgets(3));
      expect(find.text('Hạn mẫu 7'), findsOneWidget);
      expect(find.text('Hạn mẫu 8'), findsNothing);
      expect(find.text('Xong'), findsNothing);
      expect(find.byTooltip('Thao tác với việc'), findsNothing);
      await tester.tap(find.text('Trả nợ'));
      await tester.tap(find.text('Hạn mẫu 1'));
      expect(pages, [
        '/settings?reminders=1',
        '/debts',
        '/settings?reminders=1',
        '/planning/recurring',
      ]);
      await tester.tap(find.text('Đã xong'));
      await tester.pumpAndSettle();
      expect(find.text('MoneyFlow'), findsNothing);
      expect(
        await tester.runAsync(() => store.setting('notifications')),
        isNull,
      );
    },
  );

  Future<Plan> ask(ActionRunner runner) async {
    var plan = Planner.parse('Hôm nay còn việc gì?', 0, DateTime.now())!;
    expect(await runner.slot.swap(null, plan), isTrue);
    await runner.run(plan, (next) => plan = next);
    return plan;
  }

  testWidgets(
    'read failure is distinct from an empty list on screen and in chat',
    (tester) async {
      await tester.runAsync(() => store.write('DROP TABLE items', []));
      await screen(tester);
      expect(find.text('Chưa đọc được MoneyFlow'), findsOneWidget);
      expect(find.text('Hôm nay bạn không còn việc nào.'), findsNothing);
      expect(find.text('Nhắc MoneyFlow đang tắt'), findsNothing);
      await tester.tap(find.text('Sắp tới'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có việc sắp tới.'), findsNothing);
      final runner = ActionRunner(
        ActionSlot(InMemoryChatRepository()),
        ledger: store,
      );
      final plan = await tester.runAsync(() => ask(runner));
      expect(plan!.steps.single.result, 'Chưa đọc được MoneyFlow');
    },
  );

  test(
    'chat keeps all remaining occurrences together with the full week of dues',
    () async {
      await seed();
      final at = DateTime.now()
          .subtract(const Duration(minutes: 10))
          .millisecondsSinceEpoch;
      Map<String, dynamic> row(int i) => {
        'id': 'id$i',
        'title': 'Mẫu $i',
        'fire_at': at + i,
        'scheduled_at': at + i,
        'rule': 'once',
      };
      messenger.setMockMethodCallHandler(tasks, (call) async {
        expect(call.method, 'loadTasksSnapshot');
        return {
          'active': [
            row(1),
            row(2),
            row(3),
            {...row(4), 'occurrence_status': 'snoozed'},
          ],
          'missed': [row(1)],
          'done': [row(5)],
          'mode': 'exact',
        };
      });
      final result = (await ask(
        ActionRunner(ActionSlot(InMemoryChatRepository()), ledger: store),
      )).steps.single;
      expect(result.result.split('\n').map((s) => s.split(' · ').first), [
        'Mẫu 1',
        'Mẫu 2',
        'Mẫu 3',
        'Mẫu 4',
      ]);
      expect(result.result, contains('Đã hoãn'));
      expect(result.data['moneyDues'], hasLength(4));
    },
  );

  testWidgets('today card includes the week and taps open the right page', (
    tester,
  ) async {
    await tester.runAsync(seed);
    final runner = ActionRunner(
      ActionSlot(InMemoryChatRepository()),
      ledger: store,
    );
    final plan = await tester.runAsync(() => ask(runner));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActionCard(
            plan: plan!,
            runner: runner,
            locked: false,
            onEdit: (_) {},
            onRun: () {},
            onClose: () {},
            onDesk: (_) {},
            onMemory: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('MoneyFlow · '), findsNWidgets(4));
    expect(find.textContaining('Hạn mẫu 8'), findsNothing);
    expect(find.text('Hôm nay bạn không còn việc nào.'), findsNothing);
    await tester.tap(find.textContaining('MoneyFlow · Hạn mẫu 1'));
    expect(pages, ['/planning/recurring']);
  });
}
