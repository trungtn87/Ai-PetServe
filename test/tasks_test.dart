import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/tasks/task_editor.dart';
import 'package:petserve/features/tasks/task_schedule.dart';
import 'package:petserve/features/tasks/tasks_screen.dart';

class _Offline extends HttpOverrides {
  int attempts = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts++;
    throw const SocketException('Offline');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'LA-5 · local cards and answers make zero offline HTTP attempts',
    () async {
      final offline = _Offline();
      final now = DateTime(2026, 12, 21, 12);
      await HttpOverrides.runWithHttpOverrides(() async {
        Plan parse(String text) => Planner.parse(text, 0, now, desk: true)!;
        final annual = parse('Nhắc mình giỗ ông 10/3 âm hằng năm').steps.single;
        expect(annual.ready, isTrue);
        expect(annual.at, DateTime(2027, 4, 16, 8));
        expect(
          advanceLabel(annual.at!, annual.data, now),
          'Nhắc trước 9/4 và 15/4 lúc 08:00',
        );
        for (final input in [
          'Nhắc thắp hương mùng 1 và rằm',
          'Nhắc thắp hương mùng một và rằm',
        ]) {
          final pair = parse(input).steps;
          expect(pair.map((s) => s.label), [
            'thắp hương (mùng 1)',
            'thắp hương (rằm)',
          ]);
          expect(pair.map((s) => s.at), [
            DateTime(2027, 1, 8, 8),
            DateTime(2026, 12, 23, 8),
          ]);
          expect(repeatLabel(pair.last.data), 'Rằm hằng tháng âm');
          expect(advanceDays(pair.last.data), [1]);
        }
        for (final (question, answer) in [
          ('Hôm nay ngày bao nhiêu âm?', '13/11 âm'),
          ('Rằm tháng Giêng năm sau là ngày nào?', '20/2/2027'),
          ('20/2/2027 là ngày mấy âm?', '15/1 âm'),
        ]) {
          final runner = ActionRunner(ActionSlot(InMemoryChatRepository()));
          final plan = parse(question);
          expect(plan.steps.single.readOnly, isTrue);
          // Run under the live slot clock, keeping the parser clock fixed.
          final current = Plan(0, plan.steps, DateTime.now());
          expect(await runner.slot.swap(null, current), isTrue);
          var result = '';
          await runner.run(current, (p) => result = p.steps.single.result);
          expect(result, contains(answer));
        }
      }, offline);
      expect(offline.attempts, 0);
    },
  );
  final fake = DateTime(2026, 8, 12, 23, 50);
  Plan parse(String text, {bool desk = false}) =>
      Planner.parse(text, 0, fake, desk: desk)!;

  for (final (title, clock, hour, minute) in [
    ('uống thuốc 1 hộp', '8 giờ sáng', 8, 0),
    ('kiểm tra 3 hóa đơn', '10 giờ sáng', 10, 0),
    ('gửi 5 hình ảnh', '8h30 tối', 20, 30),
  ]) {
    test('keeps "$title" intact and schedules $clock', () {
      final step = parse('Nhắc mình $title lúc $clock').steps.single;
      expect(step.label, title);
      expect(step.at, DateTime(2026, 8, 12, hour, minute));
      expect(step.ready, isTrue);
    });
  }

  for (final (clock, day, hour) in [
    ('12 giờ sáng', 12, 0),
    ('10 giờ trưa', 12, 10),
    ('11 giờ trưa', 12, 11),
    ('1 giờ trưa', 12, 13),
    ('3 giờ trưa', 12, 15),
    ('12 giờ chiều', 12, 12),
    ('1 giờ chiều', 12, 13),
    ('12 giờ tối', 13, 0),
    ('12 giờ đêm', 13, 0),
    ('5 giờ đêm', 12, 5),
    ('6 giờ đêm', 12, 18),
    ('11 giờ đêm', 12, 23),
  ]) {
    test('resolves $clock without a date', () {
      final step = parse('Nhắc mình Mẫu A lúc $clock').steps.single;
      expect(step.at, DateTime(2026, 8, day, hour));
      expect(step.ready, isTrue);
    });
  }

  test('midnight keeps explicit dates and only advances once', () {
    for (final (date, day) in [
      ('hôm nay', 12),
      ('ngày 12/8', 12),
      ('mai', 13),
      ('ngày 16/8', 16),
    ]) {
      final step = parse('Nhắc mình Mẫu A $date lúc 12 giờ đêm').steps.single;
      expect(step.at, DateTime(2026, 8, day), reason: date);
    }
    final midnight = DateTime(2026, 8, 12);
    expect(Planner.time('12 giờ tối', midnight)?.$1, midnight);
  });

  test('only past calendar dates without a year move to next year', () {
    final december = DateTime(2026, 12, 10, 14);
    StepDraft reminder(String date) => Planner.parse(
      'Nhắc mình Mẫu A ngày $date lúc 8 giờ sáng',
      0,
      december,
    )!.steps.single;
    expect(reminder('15/1').at, DateTime(2027, 1, 15, 8));
    expect(reminder('15/1/2026').at, DateTime(2026, 1, 15, 8));
    expect(reminder('10/12').at, DateTime(2026, 12, 10, 8));
    expect(reminder('15/12').at, DateTime(2026, 12, 15, 8));
    expect(reminder('31/2').kind, Kind.unknown);
  });

  test('clock only starts at a boundary and accepts common time formats', () {
    for (final text in ['Mã8h', '108h', '1 hộp', '3 hóa đơn', '5 hình ảnh']) {
      expect(Planner.clock.hasMatch(text), isFalse, reason: text);
    }
    for (final text in [
      '8h',
      '8h sáng',
      '8h30',
      '8 giờ 30',
      '08:30',
      '8 rưỡi',
    ]) {
      final minute = text.contains('30') || text.contains('rưỡi') ? 30 : 0;
      expect(
        Planner.time(text, fake)?.$1,
        DateTime(2026, 8, 12, 8, minute),
        reason: text,
      );
    }
  });

  test(
    'spoken hours retain the full number and require a period when unclear',
    () {
      final meeting = parse('Nhắc anh họp lúc mười một giờ').steps.single;
      expect(meeting.label, 'họp');
      expect(meeting.at, DateTime(2026, 8, 12, 11));
      expect(meeting.ready, isFalse);
      final noon = parse('Nhắc anh họp lúc mười hai giờ trưa').steps.single;
      expect(noon.label, 'họp');
      expect(noon.at, DateTime(2026, 8, 12, 12));
      expect(noon.ready, isTrue);
    },
  );

  test('spoken minutes apply to relative reminders and snoozes', () {
    final step = parse('Nhắc anh họp sau mười lăm phút').steps.single;
    expect(step.label, 'họp');
    expect(step.at, fake.add(const Duration(minutes: 15)));
    expect(step.data['delayMs'], 15 * 60 * 1000);
    final snooze = parse('hoãn Mẫu A hai mươi phút').steps.single;
    expect(snooze.kind, Kind.taskSnooze);
    expect(snooze.label, 'Mẫu A');
    expect(snooze.data['minutes'], 20);
  });

  test('relative reminder crosses midnight and retains the original title', () {
    final step = parse('Nhắc mình kiểm tra Mẫu A sau 30 phút').steps.single;
    expect(step.label, 'kiểm tra Mẫu A');
    expect(step.at, DateTime(2026, 8, 13, 0, 20));
    expect(step.data['delayMs'], 30 * 60 * 1000);
  });

  test('recurring dictation works locally in desktop mode', () {
    final step = parse(
      'Nhắc mình kiểm tra Mẫu A mỗi sáng thứ Hai 8 giờ',
      desk: true,
    ).steps.single;
    expect(step.label, 'kiểm tra Mẫu A');
    expect(step.ready, isTrue);
    expect(step.at, DateTime(2026, 8, 17, 8));
    expect(step.data['rule'], 'weekly');
    expect(step.data['ruleDay'], 1);
  });

  test('monthly preview clamps February and leap day asks for a choice', () {
    final monthly = Planner.parse(
      'Nhắc việc Mẫu mỗi tháng ngày 31 lúc 8 giờ sáng',
      0,
      DateTime(2027, 2, 1),
    )!.steps.single;
    expect(monthly.at, DateTime(2027, 2, 28, 8));
    final leap = parse('Nhắc Mẫu mỗi năm ngày 29/2 lúc 8 giờ sáng')
        .steps
        .single;
    expect(leap.data['ruleMonth'], 2);
    expect(leap.data['ruleDay'], 29);
    expect(leap.ready, isFalse);
    leap.data['leapMarch'] = true;
    expect(leap.ready, isTrue);
  });

  testWidgets(
    'TasksScreen loads all sections in one call and refreshes on resume',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final channel = AlarmPlatform.instance.channel;
      final calls = <String>[];
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 12);
      Json row(String title, DateTime due) => {
        'title': title,
        'due_at': due.millisecondsSinceEpoch,
        'rule': 'once',
        'note': '',
      };
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return {
          'active': [row('Việc hôm nay', now), row('Việc ngày mai', tomorrow)],
          'done': [row('Việc hoàn tất', now)],
          'missed': [
            {...row('Việc lỡ', now), 'occurrence_status': 'missed'},
          ],
          'mode': calls.length == 1 ? 'blocked' : 'exact',
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ledger = MoneyStore.memory();
      addTearDown(ledger.close);
      await tester.runAsync(() => ledger.books());
      await tester.pumpWidget(MaterialApp(home: TasksScreen(ledger: ledger)));
      await tester.pumpAndSettle();
      expect(calls, ['loadTasksSnapshot']);
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text('Việc hôm nay'), findsOneWidget);
      expect(find.text('Thông báo việc đang tắt'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, ['loadTasksSnapshot', 'loadTasksSnapshot']);
      expect(find.text('Thông báo việc đang tắt'), findsNothing);
      await tester.tap(find.text('Sắp tới'));
      await tester.pumpAndSettle();
      expect(find.text('Việc ngày mai'), findsOneWidget);
      await tester.tap(find.text('Đã xong'));
      await tester.pumpAndSettle();
      expect(find.text('Việc hoàn tất'), findsOneWidget);
      await tester.tap(find.byTooltip('Nhắc đã lỡ (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Nhắc đã lỡ'), findsOneWidget);
      expect(find.text('Việc lỡ'), findsOneWidget);
      expect(find.text('Bỏ qua tất cả'), findsOneWidget);
      expect(calls, hasLength(2));
    },
  );

  Future<List<MethodCall>> openTasks(
    WidgetTester tester,
    List<Json> active,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final channel = AlarmPlatform.instance.channel;
    final changes = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadTasksSnapshot') {
        return {'active': active, 'done': [], 'missed': [], 'mode': 'exact'};
      }
      changes.add(call);
      return call.method == 'putReminder' ? 'exact' : true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final ledger = MoneyStore.memory();
    addTearDown(ledger.close);
    await tester.runAsync(() => ledger.books());
    await tester.pumpWidget(MaterialApp(home: TasksScreen(ledger: ledger)));
    await tester.pumpAndSettle();
    return changes;
  }

  testWidgets(
    'LA-1 · calendar selection fills the editor and creates a lunar rule',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now();
      final date = DateTime(now.year, now.month + 1, 1, 8);
      final changes = await openTasks(tester, [
        {
          'title': 'Mẫu A',
          'note': '',
          'rule': 'once',
          'due_at': date.millisecondsSinceEpoch,
        },
      ]);
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tháng sau'));
      await tester.pumpAndSettle();
      expect(find.text('Mẫu A'), findsOneWidget);
      await tester.tap(find.text('Thêm việc ngày này'));
      await tester.pumpAndSettle();
      expect(find.text('${date.year}-${two(date.month)}-01'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Giỗ Mẫu A');
      await tester.tap(find.text('Một lần'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hằng năm').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Âm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Lần tới ·'), findsOneWidget);
      expect(find.text('7 ngày'), findsOneWidget);
      expect(find.text('1 ngày'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm việc'));
      await tester.pumpAndSettle();
      final args = changes.single.arguments;
      expect(args['title'], 'Giỗ Mẫu A');
      expect(args['calendar'], 'lunar');
      expect(args['rule'], 'yearly');
      expect(args['advanceDays'], [7, 1]);
    },
  );

  Future<void> chooseAction(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('Thao tác với việc').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  testWidgets('TasksScreen targets posted and snoozed repeats separately', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 8);
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 8);
    final snoozed = tomorrow.add(const Duration(minutes: 15));
    final next = DateTime(now.year, now.month, now.day + 2, 8);
    Json occurrence(DateTime scheduled, DateTime fire, String? status) => {
      'id': 'daily',
      'version': 2,
      'title': 'Mẫu A',
      'note': '',
      'rule': 'daily',
      'due_at': today.millisecondsSinceEpoch,
      'next_at': next.millisecondsSinceEpoch,
      'scheduled_at': scheduled.millisecondsSinceEpoch,
      'fire_at': fire.millisecondsSinceEpoch,
      'occurrence_status': status,
    };
    final changes = await openTasks(tester, [
      occurrence(today, today, 'posted'),
      occurrence(tomorrow, snoozed, 'snoozed'),
      occurrence(next, next, null),
    ]);
    expect(find.text('Mẫu A'), findsOneWidget);
    expect(find.textContaining(stamp(today)), findsOneWidget);
    await chooseAction(tester, 'Xong');
    expect(
      changes.single.arguments['occurrence'],
      today.millisecondsSinceEpoch,
    );
    await tester.tap(find.text('Sắp tới'));
    await tester.pumpAndSettle();
    expect(find.text('Mẫu A'), findsNWidgets(2));
    expect(find.textContaining(stamp(snoozed)), findsOneWidget);
    expect(find.textContaining(stamp(next)), findsOneWidget);
    await chooseAction(tester, 'Hoãn 15 phút');
    expect(changes.last.arguments, {
      'id': 'daily',
      'version': 2,
      'action': 'snooze',
      'occurrence': tomorrow.millisecondsSinceEpoch,
    });
  });

  testWidgets('TasksScreen edits a snoozed one-shot at its actual deadline', (
    tester,
  ) async {
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day, 8, 15, 24, 517);
    final changes = await openTasks(tester, [
      {
        'id': 'once',
        'version': 2,
        'title': 'Mẫu B',
        'note': '',
        'rule': 'once',
        'local_time': '08:00:24',
        'due_at': due.millisecondsSinceEpoch,
        'next_at': null,
        'occurrence_status': 'snoozed',
      },
    ]);
    await chooseAction(tester, 'Sửa');
    expect(find.text('08:15'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Mẫu mới');
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    final args = changes.single.arguments;
    expect(args['title'], 'Mẫu mới');
    expect(args['keepSchedule'], isTrue);
    expect(args['at'], due.millisecondsSinceEpoch);
  });

  testWidgets('TasksScreen leaves wall time validation to the saved zone', (
    tester,
  ) async {
    // Use a date already past on the test host so local validation would block the call.
    final due = DateTime.utc(2026, 8, 13, 1, 10);
    final changes = await openTasks(tester, [
      {
        'id': 'zoned',
        'version': 3,
        'title': 'Mẫu C',
        'note': '',
        'rule': 'once',
        'zone': 'America/Los_Angeles',
        'local_time': '17:55',
        'due_at': due.millisecondsSinceEpoch,
        'wallDate': '2026-08-12',
        'wallTime': '18:10',
      },
    ]);
    await chooseAction(tester, 'Sửa');
    expect(find.text('2026-08-12'), findsOneWidget);
    expect(find.text('18:10'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Mẫu đổi tên');
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    expect(changes.single.arguments['keepSchedule'], isTrue);
    expect(changes.single.arguments['at'], due.millisecondsSinceEpoch);

    await chooseAction(tester, 'Sửa');
    await tester.enterText(find.byType(TextFormField).last, '18:25');
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    expect(changes, hasLength(2));
    expect(changes.last.method, 'putReminder');
    final args = changes.last.arguments;
    expect(args['wallDate'], '2026-08-12');
    expect(args['localTime'], '18:25');
    expect(args['zone'], 'America/Los_Angeles');
    expect(args['keepSchedule'], isNull);
  });

  test('chat converts a reminder with fractional seconds to daily', () async {
    const channel = MethodChannel('tasks-edit-test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'listReminders');
      return [
        {
          'id': 'legacy:sample',
          'title': 'Mẫu A',
          'at': DateTime.utc(
            2026,
            8,
            12,
            11,
            30,
            24,
            517,
          ).millisecondsSinceEpoch,
          'zone': 'Asia/Ho_Chi_Minh',
          'rule': 'once',
          'local_time': '18:30:24.517',
        },
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final runner = ActionRunner(
      ActionSlot(InMemoryChatRepository()),
      platform: AlarmPlatform(channel: channel),
    );
    final plan = parse('Sửa việc Mẫu A sang mỗi ngày');
    await runner.prepareTasks(plan);
    final step = plan.steps.single;
    expect(step.ready, isTrue);
    expect(step.data['rule'], 'daily');
    expect(step.data['localTime'], '18:30');
    expect((step.at!.hour, step.at!.minute), (18, 30));
  });

  test('daily edits fall back to the scheduled time for invalid clocks', () {
    final runner = ActionRunner(ActionSlot(InMemoryChatRepository()));
    for (final clock in [null, '', '18', 'xx:30', '24:60']) {
      final step = parse('Sửa việc Mẫu A sang mỗi ngày').steps.single;
      runner.selectTask(step, {
        'at': DateTime(2026, 8, 12, 9, 15).millisecondsSinceEpoch,
        'local_time': clock,
      });
      expect(step.data['localTime'], '09:15', reason: 'local_time=$clock');
    }
  });

  testWidgets('editing a migrated title retains its scheduled seconds', (
    tester,
  ) async {
    final at = DateTime(2026, 8, 12, 18, 30, 24).millisecondsSinceEpoch;
    final step = StepDraft(
      Kind.taskEdit,
      'Mẫu trước khi chuyển',
      data: {
        'at': at,
        'rule': 'once',
        'localTime': '18:30:24',
        'target': {'id': 'legacy:sample'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editTaskDraft(context, step),
              child: const Text('Sửa mẫu'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Sửa mẫu'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Mẫu mới');
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    expect(step.data['newTitle'], 'Mẫu mới');
    expect(step.data['keepSchedule'], isTrue);
    expect(step.data['at'], at);
  });

  test('weekday ranges and workdays stay local and never create a reminder', () {
    const notice =
        'Bản này chỉ nhắc một thứ trong tuần. Hãy tạo nhắc riêng cho từng thứ.';
    for (final input in [
      'mỗi thứ 2 đến thứ 6 8 giờ',
      'Nhắc Mẫu A mỗi thứ 2 đến thứ 6 8 giờ',
      'Nhắc Mẫu A mỗi thứ Hai, thứ Sáu lúc 8 giờ sáng',
      'Nhắc Mẫu A vào ngày thường lúc 8 giờ sáng',
      'ngày thường 8 giờ',
      'Sửa việc Mẫu A sang thứ Hai tới thứ Sáu 8 giờ',
    ]) {
      final plan = parse(input, desk: true);
      expect(plan.steps.single.kind, Kind.unknown, reason: input);
      expect(plan.steps.single.label, notice, reason: input);
      expect(plan.chosen, isEmpty, reason: input);
    }
    final draft = parse('Nhắc Mẫu A mỗi thứ Hai lúc 8 giờ sáng');
    final before = draft.encode();
    expect(draft.correct('Đổi sang mỗi thứ 2 đến thứ 6 8 giờ'), notice);
    expect(draft.encode(), before);
  });

  test('ambiguous hours, negation and the three-step limit', () {
    expect(parse('Nhắc Mẫu mỗi thứ Hai 8 giờ').steps.single.ready, isFalse);
    expect(parse('Đừng nhắc Mẫu lúc 8 giờ sáng').chosen, isEmpty);
    expect(
      parse('Không cần nhắc Mẫu mỗi ngày 8 giờ tối', desk: true).chosen,
      isEmpty,
    );
    expect(
      parse(
        'Nhắc mẫu lúc 8 giờ sáng và hoãn B 30 phút và xong việc C và hủy việc D',
      ).chosen,
      isEmpty,
    );
  });

  test(
    'typed and transcribed commands make zero HTTP requests while offline',
    () async {
      final offline = _Offline();
      const channel = MethodChannel('tasks-test');
      final calls = <MethodCall>[];
      final ledger = MoneyStore.memory();
      addTearDown(ledger.close);
      final runner = ActionRunner(
        ActionSlot(InMemoryChatRepository()),
        ledger: ledger,
        platform: AlarmPlatform(channel: channel),
      );
      final now = DateTime.now();
      final rows = [
        {
          'id': 'alpha',
          'title': 'Mẫu A',
          'at': now.millisecondsSinceEpoch,
          'version': 1,
        },
        {
          'id': 'beta',
          'title': 'Mẫu A',
          'at': now.add(const Duration(minutes: 60)).millisecondsSinceEpoch,
          'version': 2,
        },
      ];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'listReminders') return rows;
            if (call.method == 'loadTasksSnapshot') {
              return {
                'active': [
                  for (final row in rows) {...row, 'fire_at': row['at']},
                ],
                'missed': [],
                'done': [],
                'mode': 'exact',
              };
            }
            if (call.method == 'changeTask') return true;
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      await HttpOverrides.runWithHttpOverrides(() async {
        final today = Planner.parse('Hôm nay còn việc gì?', 0, now)!;
        expect(await runner.slot.swap(null, today), isTrue);
        Plan current = today;
        await runner.run(today, (value) => current = value);
        expect(current.steps.single.result, contains('Mẫu A'));
        final snooze = Planner.parse('Hoãn Mẫu A ba phút', 0, now)!;
        await runner.prepareTasks(snooze);
        final step = snooze.steps.single;
        expect(step.data['minutes'], 3);
        expect(step.ready, isFalse);
        final matches = step.data['matches'] as List;
        expect(matches.map((entry) => entry['id']), ['alpha', 'beta']);
        runner.selectTask(step, Map<String, dynamic>.from(matches.last as Map));
        expect(step.ready, isTrue);
        expect(await runner.slot.swap(current, snooze), isTrue);
        await runner.run(snooze, (_) {});
        expect(
          calls.singleWhere((call) => call.method == 'changeTask').arguments,
          {'id': 'beta', 'version': 2, 'action': 'snooze', 'minutes': 3},
        );
        expect(parse('Xong việc Mẫu A').steps.single.kind, Kind.taskDone);
        expect(
          parse('Sửa việc Mẫu A sang 18 giờ').steps.single.kind,
          Kind.taskEdit,
        );
        expect(parse('Hủy nhắc Mẫu A').steps.single.kind, Kind.taskStop);
      }, offline);
      expect(offline.attempts, 0);
    },
  );
}
