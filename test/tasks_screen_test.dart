import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/tasks/tasks_screen.dart';

Map<String, Object> task(String title, int due) => {
  'id': title,
  'title': title,
  'version': 3,
  'rule': 'once',
  'note': '',
  'due_at': due,
};

Future<void> openTasks(
  WidgetTester tester, {
  List<Map<String, Object>> active = const [],
  List<Map<String, Object>> done = const [],
  List<Map<String, Object>> missed = const [],
  bool showMissed = false,
  Future<Object?> Function(MethodCall)? onChange,
}) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  final channel = AlarmPlatform.instance.channel;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'loadTasksSnapshot') {
      return {
        'active': active,
        'done': done,
        'missed': missed,
        'mode': 'exact',
      };
    }
    if (onChange != null) return onChange(call);
    fail('Unexpected method: ${call.method}');
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  final ledger = MoneyStore.memory();
  addTearDown(ledger.close);
  await tester.runAsync(() => ledger.books());
  await tester.pumpWidget(
    MaterialApp(
      home: TasksScreen(missed: showMissed, ledger: ledger),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tabs split at local midnight using actual reminder time', (
    tester,
  ) async {
    final now = DateTime.now();
    final midnight = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    await openTasks(
      tester,
      active: [
        task('Cuối ngày', midnight - 1),
        task('Đầu ngày', midnight),
        {...task('Đã hoãn', midnight - 1000), 'fire_at': midnight + 60000},
      ],
      done: [task('Đã hoàn tất', midnight - 1)],
    );

    expect(find.text('Hôm nay'), findsOneWidget);
    expect(find.text('Cuối ngày'), findsOneWidget);
    expect(find.text('Đầu ngày'), findsNothing);
    expect(find.text('Đã hoãn'), findsNothing);
    expect(find.text('Đã hoàn tất'), findsNothing);
    expect(find.byTooltip('Thao tác với việc'), findsOneWidget);

    await tapText(tester, 'Sắp tới');
    expect(find.text('Cuối ngày'), findsNothing);
    expect(find.text('Đầu ngày'), findsOneWidget);
    expect(find.text('Đã hoãn'), findsOneWidget);
    expect(find.text('Đã hoàn tất'), findsNothing);

    await tapText(tester, 'Đã xong');
    expect(find.text('Đã hoàn tất'), findsOneWidget);
    expect(find.text('Đầu ngày'), findsNothing);
    expect(find.text('Đã hoãn'), findsNothing);
    expect(find.byTooltip('Thao tác với việc'), findsNothing);
  });

  for (final (label, action) in [('Xong', 'done'), ('Bỏ qua', 'skip')]) {
    testWidgets(
      'Nhắc đã lỡ: $label targets the original occurrence and refreshes',
      (tester) async {
        final at = DateTime(2025, 1, 5, 8).millisecondsSinceEpoch;
        final missed = [
          {
            ...task('Mẫu A', at),
            'scheduled_at': at,
            'fire_at': at + 900000,
            'occurrence_status': 'missed',
          },
        ];
        final changes = <MethodCall>[];
        await openTasks(
          tester,
          missed: missed,
          onChange: (call) async {
            changes.add(call);
            missed.clear();
            return true;
          },
        );

        expect(find.text('Mẫu A'), findsNothing);
        await tester.tap(find.byTooltip('Nhắc đã lỡ (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Nhắc đã lỡ'), findsOneWidget);
        expect(find.text('Mẫu A'), findsOneWidget);
        expect(find.text('Hôm nay'), findsNothing);
        await tapText(tester, label);
        expect(changes.single.method, 'changeTask');
        expect(changes.single.arguments, {
          'id': 'Mẫu A',
          'version': 3,
          'action': action,
          'occurrence': at,
        });
        expect(find.text('Không có nhắc đã lỡ.'), findsOneWidget);
        expect(find.text('Bỏ qua tất cả'), findsNothing);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Nhắc đã lỡ (1)'), findsNothing);
        expect(find.text('Hôm nay bạn không còn việc nào.'), findsOneWidget);
      },
    );
  }

  testWidgets('opening missed directly can skip all and return to empty tabs', (
    tester,
  ) async {
    final missed = [
      for (final name in ['Mẫu A', 'Mẫu B'])
        {...task(name, 1000), 'occurrence_status': 'missed'},
    ];
    final calls = <String>[];
    await openTasks(
      tester,
      showMissed: true,
      missed: missed,
      onChange: (call) async {
        calls.add(call.method);
        missed.clear();
        return 2;
      },
    );
    expect(find.text('Mẫu A'), findsOneWidget);
    expect(find.text('Mẫu B'), findsOneWidget);
    await tapText(tester, 'Bỏ qua tất cả');
    expect(calls, ['skipAllMissedTasks']);
    expect(find.text('Không có nhắc đã lỡ.'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay bạn không còn việc nào.'), findsOneWidget);
    await tapText(tester, 'Sắp tới');
    expect(find.text('Chưa có việc sắp tới.'), findsOneWidget);
    await tapText(tester, 'Đã xong');
    expect(find.text('Chưa có việc đã xong.'), findsOneWidget);
  });
}
