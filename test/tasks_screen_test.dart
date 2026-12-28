import 'package:flutter/services.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/tasks/task_editor.dart';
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
  ThemeData? theme,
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
      theme: theme,
      debugShowCheckedModeBanner: false,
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
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('BeVietnamPro')
          ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf')))
        .load();
  });
  test('only the trailing bell phrase opts in', () {
    for (final suffix in [
      'có chuông',
      'kèm chuông',
      'reo chuông',
      'đổ chuông',
    ]) {
      final step = Planner.parse(
        'nhắc mình 8 giờ tối uống thuốc, $suffix',
        1,
        DateTime(2030, 1, 1, 12),
      )!.steps.single;
      expect(step.label, 'uống thuốc');
      expect(step.data['ring'], true);
    }
    final door = Planner.parse(
      'Nhắc mình mai sửa chuông cửa',
      1,
      DateTime.now(),
    )!.steps.single;
    expect(door.label, 'sửa chuông cửa');
    expect(door.data['ring'], isNull);
  });
  testWidgets('ring toggle when adding from the calendar', (tester) async {
    final draft = StepDraft(Kind.remind, 'Mẫu', data: {'fromCalendar': true})
      ..setTime(DateTime(2035, 2, 3, 20));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => editTaskDraft(context, draft),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tapText(tester, 'Mở');
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.ensureVisible(find.text('Reo chuông'));
    await tapText(tester, 'Reo chuông');
    await tester.tap(find.widgetWithText(FilledButton, 'Thêm việc'));
    await tester.pumpAndSettle();
    expect(draft.data['ring'], true);
  });
  testWidgets('task bell list and editor preserve schedule', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final at = DateTime(2031, 2, 3, 20).millisecondsSinceEpoch;
    final row = {...task('Uống thuốc', at), 'ring': 1, 'note': 'Sau bữa tối'};
    final writes = <Map>[];
    await openTasks(
      tester,
      theme: AppTheme.dark(),
      active: [row, task('Mua sữa', at + 3600000)],
      onChange: (call) async {
        if (call.method == 'checkRequiredPermissions') return <String, bool>{};
        writes.add(call.arguments as Map);
        return 'exact';
      },
    );
    await tapText(tester, 'Sắp tới');
    expect(find.bySemanticsLabel(RegExp('Có chuông')), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/linux/tasks_ring.png'),
    );
    Future<void> menu(String action) async {
      await tester.tap(find.byTooltip('Thao tác với việc').first);
      await tester.pumpAndSettle();
      await tapText(tester, action);
    }

    await menu('Sửa');
    await tester.ensureVisible(find.text('Reo chuông'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/linux/task_ring_edit.png'),
    );
    await tapText(tester, 'Reo chuông');
    await tapText(tester, 'Cập nhật');
    await menu('Tắt chuông việc này');
    expect(writes, hasLength(2));
    for (final write in writes) {
      expect(write['ring'], false);
      expect(write['keepSchedule'], true);
      expect(write['at'], at);
    }
  });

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
