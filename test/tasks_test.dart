import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/tasks/task_editor.dart';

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
  final fake = DateTime(2026, 8, 12, 23, 50);
  Plan parse(String text, {bool desk = false}) =>
      Planner.parse(text, 0, fake, desk: desk)!;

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
      final runner = ActionRunner(
        ActionSlot(InMemoryChatRepository()),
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
