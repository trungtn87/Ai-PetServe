import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/guess.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/music/music_commands.dart';
import 'package:petserve/features/personal_memory/private_note_host.dart';
import 'package:petserve/features/pet_overlay/voice_conversation.dart';

// Các chỗ hỏng tìm thấy khi soát Z ngày 1/1/2027. Toàn bộ là dữ liệu giả.
// 1/1/2027 là thứ Sáu.
final _now = DateTime(2027, 1, 1, 10, 20);
Plan? _parse(String text, [DateTime? now]) =>
    Planner.parse(text, 1, now ?? _now);

String _when(StepDraft s) =>
    s.at == null ? '' : stamp(s.at!).replaceAll(' · ', ' ');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Nhắc đúng ngày', () {
    for (final (text, title, at) in [
      ('nhắc mình thứ 7 này đi siêu thị lúc 9h sáng', 'đi siêu thị', '09:00 02/01/2027'),
      ('nhắc mình đi siêu thị 9 giờ sáng thứ 7', 'đi siêu thị', '09:00 02/01/2027'),
      ('sáng thứ bảy nhắc mình đi siêu thị lúc 9 giờ', 'đi siêu thị', '09:00 02/01/2027'),
      ('thứ 7 này 9h sáng nhắc đi siêu thị', 'đi siêu thị', '09:00 02/01/2027'),
      ('nhắc mình họp nhóm thứ 2 tuần sau lúc 2h chiều', 'họp nhóm', '14:00 04/01/2027'),
      ('nhắc mình họp nhóm thứ 6 tuần sau lúc 2h chiều', 'họp nhóm', '14:00 08/01/2027'),
      ('nhắc họp nhóm thứ sáu tới lúc 9h sáng', 'họp nhóm', '09:00 08/01/2027'),
      // "Tuần sau 9 giờ" từng bị hiểu là 9 giờ nữa.
      ('nhắc mình gọi thợ thứ 6 tuần sau 9 giờ sáng', 'gọi thợ', '09:00 08/01/2027'),
      ('nhắc họp nhóm thứ 2 tuần sau 14 giờ', 'họp nhóm', '14:00 04/01/2027'),
      ('nhắc nộp hồ sơ ngày 15 tháng sau 9 giờ sáng', 'nộp hồ sơ', '09:00 15/02/2027'),
      ('nhắc gọi mẹ sau 3 giờ chiều', 'gọi mẹ', '15:00 01/01/2027'),
      ('nhắc gọi mẹ sau 3 giờ', 'gọi mẹ', '13:20 01/01/2027'),
      ('nhắc thứ hai tuần sau chín giờ rưỡi sáng họp', 'họp', '09:30 04/01/2027'),
      ('rằm này nhắc mình thắp hương', 'thắp hương', '08:00 22/01/2027'),
      // Hôm nay là thứ Sáu, 9 giờ sáng đã qua nên là tuần sau.
      ('nhắc họp nhóm thứ sáu lúc 9h sáng', 'họp nhóm', '09:00 08/01/2027'),
      ('nhắc họp nhóm thứ sáu lúc 3h chiều', 'họp nhóm', '15:00 01/01/2027'),
      ('nhắc tưới cây chủ nhật lúc 7h sáng', 'tưới cây', '07:00 03/01/2027'),
      ('nhắc mình ngày kia nộp báo cáo lúc 8h sáng', 'nộp báo cáo', '08:00 03/01/2027'),
      ('nhắc mình 3 ngày nữa nộp báo cáo lúc 8h sáng', 'nộp báo cáo', '08:00 04/01/2027'),
      ('nhắc tái khám sau 2 tuần lúc 8h sáng', 'tái khám', '08:00 15/01/2027'),
      ('nhắc nộp hồ sơ ngày 15 tháng 2 lúc 8h sáng', 'nộp hồ sơ', '08:00 15/02/2027'),
      ('nhắc nộp hồ sơ ngày mười lăm tháng hai lúc 8h sáng', 'nộp hồ sơ', '08:00 15/02/2027'),
      ('nhắc nộp hồ sơ ngày 15 tháng sau lúc 8h sáng', 'nộp hồ sơ', '08:00 15/02/2027'),
      ('nhắc đi khám thứ 2 ngày 11/1 lúc 8h sáng', 'đi khám', '08:00 11/01/2027'),
      ('nhắc gọi mẹ 8h tối nay', 'gọi mẹ', '20:00 01/01/2027'),
      ('tối nay 8h nhắc mình gọi mẹ', 'gọi mẹ', '20:00 01/01/2027'),
      ('nhắc mình tối nay 8h gọi mẹ', 'gọi mẹ', '20:00 01/01/2027'),
      ('nhắc gọi mẹ lúc 7 giờ kém 15 tối', 'gọi mẹ', '18:45 01/01/2027'),
      ('nhắc gọi mẹ lúc bảy giờ kém mười lăm tối', 'gọi mẹ', '18:45 01/01/2027'),
      ('nhắc uống thuốc lúc 7h tối', 'uống thuốc', '19:00 01/01/2027'),
      // Tên người và số thứ tự không phải là ngày.
      ('nhắc gọi chị Mai lúc 3h chiều', 'gọi chị Mai', '15:00 01/01/2027'),
      ('nhắc uống viên thứ 2 lúc 3h chiều', 'uống viên thứ 2', '15:00 01/01/2027'),
      ('30p nữa nhắc mình tắt bếp', 'tắt bếp', '10:50 01/01/2027'),
      ('1h30 nữa nhắc mình tắt bếp', 'tắt bếp', '11:50 01/01/2027'),
      ('10 phút nữa báo mình', 'đến giờ', '10:30 01/01/2027'),
      ('nhắc mình sau 10 phút', 'đến giờ', '10:30 01/01/2027'),
      ('10 phút nữa báo mình tắt bếp', 'tắt bếp', '10:30 01/01/2027'),
      ('thêm việc mua sữa lúc 5h chiều mai', 'mua sữa', '17:00 02/01/2027'),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(
          (step.kind, step.label, _when(step)),
          (Kind.remind, title, at),
        );
        expect(step.data['ambiguous'], isFalse);
      });
    }

    test('ngày 5 đã qua trong tháng là ngày 5 tháng sau', () {
      final step = _parse(
        'nhắc đóng tiền mạng ngày 5 lúc 9h sáng',
        DateTime(2027, 1, 20, 8),
      )!.steps.single;
      expect(_when(step), '09:00 05/02/2027');
    });

    for (final text in [
      'nhắc nộp báo cáo tuần sau lúc 9h sáng',
      'nhắc nộp báo cáo tuần sau 9 giờ sáng',
      'nhắc dọn nhà cuối tuần lúc 9h sáng',
      'nhắc đóng phí đầu tháng sau lúc 9h sáng',
    ]) {
      test('$text thì hỏi lại chứ không đặt hôm nay', () {
        final step = _parse(text)!.steps.single;
        expect((step.kind, step.label), (Kind.unknown, Days.unclear));
      });
    }

    for (final text in [
      'nhắc mình thứ 2 4 6 tập gym 6h chiều',
      'nhắc tập gym thứ 246 lúc 6h chiều',
    ]) {
      test('$text báo mỗi lần một thứ', () {
        expect(
          _parse(text)!.steps.single.label,
          contains('chỉ nhắc một thứ trong tuần'),
        );
      });
    }

    test('thiếu sáng chiều thì vẫn hỏi, chọn giờ đã qua là ngày mai', () {
      final plan = _parse('nhắc gọi mẹ lúc 9 giờ')!;
      expect(plan.steps.single.data['ambiguous'], isTrue);
      expect(plan.correct('9 giờ sáng'), isNull);
      expect(_when(plan.steps.single), '09:00 02/01/2027');
    });

    test('không nói ngày mà giờ đó hôm nay đã qua thì là ngày mai', () async {
      final now = DateTime.now();
      if (now.hour == 23 && now.minute > 57) return;
      const channel = MethodChannel('test/steady-days');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => 'UTC');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final runner = ActionRunner(
        ActionSlot(InMemoryChatRepository()),
        platform: AlarmPlatform(channel: channel),
      );
      for (final (text, days) in [
        ('nhắc uống thuốc lúc 0:01', 1),
        ('nhắc uống thuốc hôm nay lúc 0:01', 0),
        ('nhắc uống thuốc lúc 23:58', 0),
      ]) {
        final plan = _parse(text, now)!;
        await runner.prepareTasks(plan);
        final at = plan.steps.single.at!;
        expect(
          DateTime(at.year, at.month, at.day),
          DateTime(now.year, now.month, now.day + days),
          reason: text,
        );
      }
    });

    test('gọi dậy thì có chuông', () {
      for (final text in [
        'sáng mai 6h gọi mình dậy',
        'đánh thức mình lúc 6h sáng mai',
      ]) {
        final step = _parse(text)!.steps.single;
        expect(
          (step.label, _when(step), step.data['ring']),
          ('thức dậy', '06:00 02/01/2027', true),
          reason: text,
        );
      }
    });
  });

  group('Sửa, hoãn, xong và hủy việc', () {
    for (final (text, kind, name) in [
      ('huỷ nhắc gọi mẹ', Kind.taskStop, 'gọi mẹ'),
      ('xóa nhắc gọi mẹ', Kind.taskStop, 'gọi mẹ'),
      ('xoá lịch nhắc gọi mẹ', Kind.taskStop, 'gọi mẹ'),
      ('tắt nhắc gọi mẹ', Kind.taskStop, 'gọi mẹ'),
      ('xóa việc gọi mẹ', Kind.taskStop, 'gọi mẹ'),
      ('không nhắc gọi mẹ nữa', Kind.taskStop, 'gọi mẹ'),
      ('đánh dấu xong việc gọi mẹ', Kind.taskDone, 'gọi mẹ'),
      ('hoàn thành việc gọi mẹ', Kind.taskDone, 'gọi mẹ'),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect((step.kind, step.label), (kind, name));
      });
    }

    for (final (text, minutes) in [
      ('hoãn gọi mẹ', 15),
      ('hoãn gọi mẹ 15p', 15),
      ('hoãn việc gọi mẹ 1 tiếng', 60),
      ('hoãn gọi mẹ một tiếng rưỡi', 90),
      ('hoãn gọi mẹ nửa tiếng', 30),
      ('hoãn gọi mẹ thêm 2 giờ', 120),
      ('hoãn gọi mẹ 30 phút nữa', 30),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(
          (step.kind, step.label, step.data['minutes']),
          (Kind.taskSnooze, 'gọi mẹ', minutes),
        );
      });
    }

    for (final (text, at) in [
      ('hoãn gọi mẹ đến 8h tối', '20:00 01/01/2027'),
      ('dời nhắc gọi mẹ sang 10h sáng mai', '10:00 02/01/2027'),
      ('dời gọi mẹ sang 8 giờ tối mai', '20:00 02/01/2027'),
      ('đổi giờ nhắc gọi mẹ sang 10h tối', '22:00 01/01/2027'),
      ('sửa nhắc gọi mẹ sang 9 giờ sáng thứ 2', '09:00 04/01/2027'),
      ('sửa nhắc gọi mẹ sang 9 giờ sáng ngày 8/1', '09:00 08/01/2027'),
      ('sửa nhắc gọi mẹ lúc 9 giờ sáng sang 10 giờ tối', '22:00 01/01/2027'),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(
          (step.kind, step.label, _when(step)),
          (Kind.taskEdit, 'gọi mẹ', at),
        );
      });
    }

    for (final text in [
      'dời gọi mẹ sang mai',
      'dời việc gọi mẹ sang ngày mai',
      'sửa nhắc gọi mẹ sang hôm nay',
    ]) {
      test('$text không đổi tên việc thành ngày', () {
        final step = _parse(text)!.steps.single;
        expect(step.data['newTitle'], isNull);
        expect(step.label, contains('ngày và giờ mới'));
      });
    }

    test('hoãn đến tối mà thiếu giờ thì hỏi giờ', () {
      expect(
        _parse('hoãn gọi mẹ đến tối')!.steps.single.label,
        contains('mấy giờ'),
      );
    });

    test('câu dời việc vừa đọc vẫn dành cho hội thoại giọng nói', () {
      expect(Planner.normalize('dời việc đó sang 16 giờ'), startsWith('dời'));
    });
  });

  group('Hỏi các việc đã đặt', () {
    for (final (text, span) in [
      ('hôm nay còn việc gì', AgendaSpan.today),
      ('hôm nay mình có việc gì', AgendaSpan.today),
      ('Hôm nay còn việc gì không?', AgendaSpan.today),
      ('xem việc hôm nay', AgendaSpan.today),
      ('ngày mai có việc gì', AgendaSpan.tomorrow),
      ('mai có lịch gì không', AgendaSpan.tomorrow),
      ('mình có lịch gì ngày mai', AgendaSpan.tomorrow),
      ('tuần này có việc gì', AgendaSpan.week),
      ('tuần sau mình có lịch gì không', AgendaSpan.nextWeek),
      ('tuần sau có gì', AgendaSpan.nextWeek),
      ('mai mình có gì không', AgendaSpan.tomorrow),
      ('xem việc', AgendaSpan.all),
      ('xem danh sách việc', AgendaSpan.all),
      ('xem các lịch nhắc', AgendaSpan.all),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(step.kind, Kind.tasksToday);
        expect(step.data['span'], span == AgendaSpan.today ? null : span.name);
        expect(Planner.isLocalTask(text), isTrue);
      });
    }

    for (final text in [
      'hôm nay có gì mới',
      'ngày mai thời tiết thế nào',
      'tuần này nên ăn gì',
      'việc nhẹ lương cao là gì',
      'xem phim gì tối nay',
    ]) {
      test('$text không phải câu hỏi lịch', () {
        expect(AgendaSpan.read(Planner.normalize(text)), isNull);
      });
    }

    test('việc lặp hằng ngày chưa reo hôm nay vẫn có ở ngày mai', () {
      final at = DateTime(2027, 1, 1, 21);
      final row = {
        'at': at.millisecondsSinceEpoch,
        'next_at': at.millisecondsSinceEpoch,
        'rule': 'daily',
        'local_time': '21:00',
      };
      expect(
        occurrence(row, DateTime(2027, 1, 2), DateTime(2027, 1, 3), _now),
        DateTime(2027, 1, 2, 21),
      );
      expect(
        occurrence(
          {...row, 'rule': 'weekly', 'rule_day': 5},
          DateTime(2027, 1, 2),
          DateTime(2027, 1, 3),
          _now,
        ),
        isNull,
      );
    });
  });

  group('Đếm ngược và nhạc', () {
    for (final (text, seconds) in [
      ('đếm ngược 1h30', 5400),
      ('đếm ngược 1 giờ 30', 5400),
      ('tạo bộ đếm ngược 1h15', 4500),
      ('đếm ngược 7 phút luộc trứng', 420),
      ('hẹn giờ luộc trứng 7 phút', 420),
      ('bấm giờ 10 phút', 600),
      ('đặt giờ 10 phút', 600),
      ('canh giờ 10 phút', 600),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(
          (step.kind, step.data['seconds']),
          (Kind.countdown, seconds),
        );
      });
    }

    test('pomodoro nói đủ thời lượng thì chạy', () {
      final d = _parse('pomodoro 25 phút nghỉ 5 phút 4 lượt')!.steps.single.data;
      expect((d['seconds'], d['rounds'], d['restSeconds']), (1500, 4, 300));
    });

    for (final text in [
      'hẹn giờ 7 giờ 30',
      'đếm ngược 10 phút tắt nhạc',
      'đếm ngược đến 7 giờ tối',
    ]) {
      test('$text không tự đoán', () {
        expect(
          _parse(text)?.steps.any((s) => s.kind == Kind.countdown) ?? false,
          isFalse,
        );
      });
    }

    for (final (text, data) in [
      ('xóa bộ đếm', <String, dynamic>{}),
      ('huỷ bộ đếm', <String, dynamic>{}),
      ('tắt chuông bộ đếm', {'silence': true}),
      ('tạm dừng đếm ngược', {'control': 'pause'}),
      ('tiếp tục đếm ngược', {'control': 'resume'}),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(step.kind, Kind.cancelCountdown);
        expect(step.data, data);
      });
    }

    for (final (text, action, value) in [
      ('bật nhạc lên', 'play', ''),
      ('nghe nhạc', 'play', ''),
      ('ngưng nhạc', 'stop', ''),
      ('bài tiếp', 'next', ''),
      ('đổi bài', 'next', ''),
      ('quay lại bài trước', 'previous', ''),
      ('trộn bài', 'random', ''),
      ('đang phát bài gì', 'now', ''),
      ('bật bài Mưa xuân', 'title', 'Mưa xuân'),
      ('nghe bài Mưa xuân', 'title', 'Mưa xuân'),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect(
          (step.kind, step.data['action'], step.data['value']),
          (Kind.music, action, value),
        );
      });
    }
  });

  group('Ngày âm', () {
    test('ngày đứng trước chữ nhắc', () {
      final step = _parse(
        'mùng 1 hàng tháng nhắc thắp hương 7h sáng',
      )!.steps.single;
      expect(
        (step.kind, step.label, step.data['rule'], step.data['ruleDay']),
        (Kind.remind, 'thắp hương', 'monthly', 1),
      );
      expect(step.data['localTime'], '07:00');
    });

    for (final (text, answer) in [
      ('ngày mai âm lịch ngày mấy', '2/1/2027 là 25/11 âm'),
      ('hôm nay là mùng mấy', '1/1/2027 là 24/11 âm'),
      ('rằm tháng giêng là ngày nào', '20/2/2027'),
      ('rằm tháng giêng năm nay là ngày nào', '3/3/2026'),
    ]) {
      test(text, () {
        expect(_parse(text)!.steps.single.data['answer'], contains(answer));
      });
    }
  });

  group('Thu chi nói ngắn', () {
    for (final (text, action, amount) in [
      ('cà phê 30k', 'expense', 30000),
      ('tiền điện 500k', 'expense', 500000),
      ('cắt tóc 80 nghìn hôm nay', 'expense', 80000),
      ('lương 15 triệu', 'income', 15000000),
    ]) {
      test(text, () {
        final money = MoneyCommand.parse(text)!;
        expect((money.action, money.amount), (action, amount));
      });
    }
    for (final text in ['giá vàng 80 triệu', 'chuyển 500k', 'vay 2 triệu']) {
      test('$text không tự thành khoản chi', () {
        expect(MoneyCommand.parse(text)!.action, isNot('expense'));
      });
    }
  });

  group('Báo thức và giọng nói', () {
    const channel = MethodChannel('test/steady');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<Map<String, dynamic>> alarms, tasks;
    late List<String> calls;
    late MoneyStore ledger;
    late ActionRunner runner;
    Map? timer;

    Map<String, dynamic> alarm(String id, String time, bool on, String label) =>
        {
          'id': id,
          'revision': 3,
          'label': label,
          'time_hhmm': time,
          'enabled': on,
          'repeat_days': <int>[],
        };

    setUp(() async {
      calls = [];
      tasks = [];
      timer = null;
      alarms = [
        alarm('a', '06:00', true, 'Đi làm'),
        alarm('b', '18:00', true, 'Tập thể dục'),
        alarm('c', '22:30', false, 'Đi ngủ'),
      ];
      ledger = MoneyStore.memory();
      await ledger.addBook('Sổ mẫu');
      await ledger.addAccount(
        (await ledger.books()).single['id'],
        'Ví',
        AccountKind.cash,
        initial: 1000000,
      );
      runner = ActionRunner(
        ActionSlot(InMemoryChatRepository()),
        ledger: ledger,
        platform: AlarmPlatform(channel: channel),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (!call.method.startsWith(RegExp('list|get|task'))) {
          calls.add(call.method);
        }
        final args = call.arguments as Map?;
        switch (call.method) {
          case 'listAlarms':
            return alarms;
          case 'cancelAlarm':
            expect(args!['expectedRevision'], 3);
            if (args['delete'] == true) {
              alarms.removeWhere((a) => a['id'] == args['id']);
            } else {
              alarms.singleWhere((a) => a['id'] == args['id'])['enabled'] =
                  false;
            }
          case 'scheduleAlarm':
            expect(args!['expectedRevision'], 3);
            alarms.singleWhere((a) => a['id'] == args['id'])['enabled'] = true;
          case 'listReminders':
            return tasks;
          case 'taskZone':
            return 'UTC';
          case 'getCountdown':
            return timer;
        }
        return null;
      });
    });
    tearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await ledger.close();
    });

    Future<Plan> prepare(String text) async {
      final session = (await runner.slot.repo.revision()).$1;
      final plan = Planner.parse(text, session, DateTime.now())!;
      await runner.prepareTasks(plan);
      expect(await runner.slot.swap(null, plan), isTrue);
      return plan;
    }

    Future<StepDraft> confirm(Plan plan) async {
      var last = plan;
      await runner.run(plan, (p) => last = p);
      return last.steps.single;
    }

    test('tắt đúng báo thức đã nói, chỉ sau khi xác nhận', () async {
      final plan = await prepare('tắt báo thức 6h sáng');
      expect(plan.immediate, isFalse);
      expect(plan.steps.single.ready, isTrue);
      expect(calls, isEmpty);
      final done = await confirm(plan);
      expect(done.result, 'Đã tắt báo thức 06:00.');
      expect(alarms.map((a) => a['enabled']), [false, true, false]);
    });

    test('6 giờ không nói buổi thì để người dùng chọn', () async {
      final plan = await prepare('tắt báo thức 6 giờ');
      expect(plan.steps.single.ready, isFalse);
      expect(plan.steps.single.data['matches'], hasLength(2));
      expect(calls, isEmpty);
    });

    test('bật, xóa, và tắt tất cả', () async {
      expect(
        _parse('bật báo thức đi ngủ đi')!.steps.single.data['name'],
        'đi ngủ',
      );
      var done = await confirm(await prepare('bật báo thức đi ngủ'));
      expect(done.result, 'Đã bật báo thức 22:30.');
      expect(alarms.last['enabled'], isTrue);
      await runner.slot.swap((await runner.slot.read()).$2, null);
      done = await confirm(await prepare('xoá báo thức lúc 10 giờ 30 tối'));
      expect(done.result, 'Đã xóa báo thức 22:30.');
      expect(alarms, hasLength(2));
      await runner.slot.swap((await runner.slot.read()).$2, null);
      done = await confirm(await prepare('tắt hết báo thức'));
      expect(done.result, 'Đã tắt 2 báo thức 06:00, 18:00.');
      expect(alarms.where((a) => a['enabled'] == true), isEmpty);
    });

    test('xóa tất cả vẫn phải chọn từng cái', () async {
      final step = (await prepare('xóa tất cả báo thức')).steps.single;
      expect(step.ready, isFalse);
      expect(step.data['matches'], hasLength(3));
    });

    test('Android chưa đổi thì không báo xong', () async {
      final plan = await prepare('tắt báo thức 6h sáng');
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'listAlarms'
            ? alarms
            : throw PlatformException(code: 'x'),
      );
      final done = await confirm(plan);
      expect(done.stage, Stage.skipped);
      expect(done.result, startsWith('Chưa đổi được báo thức 06:00'));
    });

    test('không có hoặc đang tắt sẵn thì nói rõ', () async {
      expect(
        (await prepare('tắt báo thức 5h sáng')).steps.single.result,
        startsWith('Không có báo thức 05:00'),
      );
      await runner.slot.swap((await runner.slot.read()).$2, null);
      expect(
        (await prepare('tắt báo thức 10 giờ 30 tối')).steps.single.result,
        'Báo thức 22:30 đang tắt sẵn.',
      );
    });

    test('câu phủ định không đổi báo thức', () {
      expect(
        _parse('đừng tắt báo thức 6h sáng')!.steps.single.kind,
        Kind.unknown,
      );
    });

    test('AI viết lại thành câu báo thức thì dùng được', () {
      expect(Guess.usable('Tắt báo thức 6 giờ sáng'), isNotNull);
      expect(Guess.usable('Ngày mai có việc gì'), isNotNull);
    });

    for (final (text, enabled) in [
      ('có báo thức nào không', null),
      ('báo thức nào đang bật', true),
      ('xem các báo thức đang tắt', false),
      ('mở báo thức', null),
    ]) {
      test(text, () {
        final step = _parse(text)!.steps.single;
        expect((step.kind, step.data['enabled']), (Kind.alarms, enabled));
      });
    }

    test('đặt báo thức mang theo giờ đã nói', () {
      for (final text in [
        'đặt báo thức 6h30 sáng',
        'cài báo thức 6h30 sáng mai',
        'báo thức 6h30 sáng mai',
      ]) {
        expect(Planner.createAlarm(text), isTrue, reason: text);
        expect(Planner.alarmTime(text), '06:30', reason: text);
      }
      expect(Planner.alarmTime('đặt báo thức'), isNull);
      expect(Planner.createAlarm('báo thức là gì'), isFalse);
    });

    Future<VoiceConversation> talk() async => VoiceConversation(
      runner: runner,
      revision: await runner.slot.repo.revision(),
      ready: () async => true,
      show: (_, _) {},
      continuous: true,
    );

    test('giọng nói hỏi lại thời lượng rồi chạy với câu trả lời', () async {
      final voice = await talk();
      final ask = await voice.hear('đếm ngược');
      expect(ask.text, contains('bao lâu'));
      expect(ask.finish, isFalse);
      expect((await voice.hear('10 phút')).text, contains('10 phút'));
      expect(calls, ['startCountdown']);
    });

    test('giọng nói đọc thời lượng dễ hiểu, hỏi lại trước khi tắt báo thức', () async {
      final voice = await talk();
      expect(
        (await voice.hear('30 phút nữa nhắc mình tắt bếp')).text,
        contains('sau 30 phút'),
      );
      await voice.hear('Hủy');
      expect(
        (await voice.hear('tắt báo thức 6 giờ sáng')).text,
        contains('Tắt báo thức 06:00'),
      );
      expect(calls, isEmpty);
      expect((await voice.hear('Đồng ý')).text, 'Đã tắt báo thức 06:00.');
      expect((await voice.hear('tắt báo thức 5 giờ sáng')).text, contains('Không có'));
    });

    test('giọng nói nói rõ vì sao chưa làm', () async {
      final voice = await talk();
      expect(
        (await voice.hear('nhắc dọn nhà cuối tuần lúc 9 giờ sáng')).handsFree.text,
        Days.unclear,
      );
      expect(
        (await voice.hear('còn bao nhiêu tiền')).handsFree.text,
        contains('MoneyFlow'),
      );
      expect(
        (await voice.hear('đặt báo thức 6 giờ sáng')).handsFree.text,
        contains('Mở Chat'),
      );
      expect((await voice.hear('cà phê 30 nghìn')).text, contains('30.000'));
    });

    test('hỏi lịch ngày mai và cả tuần đọc từ máy', () async {
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 9);
      tasks = [
        {
          'id': 't', 'title': 'Gọi mẹ', 'version': 1, 'status': 'active',
          'rule': 'once', 'at': tomorrow.millisecondsSinceEpoch,
          'next_at': tomorrow.millisecondsSinceEpoch,
        },
      ];
      final done = await confirm(await prepare('ngày mai có việc gì'));
      expect(done.result, startsWith('Gọi mẹ · 09:00'));
    });

    test('tạm dừng rồi chạy tiếp bộ đếm', () async {
      timer = {'id': 'one', 'state': 'running', 'seconds': 300};
      final voice = await talk();
      expect(
        (await voice.hear('tạm dừng đếm ngược')).text,
        'Đã tạm dừng bộ đếm, còn 5 phút.',
      );
      timer = {'id': 'one', 'state': 'paused', 'seconds': 300};
      expect(
        (await voice.hear('tiếp tục đếm ngược')).text,
        'Bộ đếm chạy tiếp, còn 5 phút.',
      );
      expect(calls, ['pauseCountdown', 'resumeCountdown']);
    });
  });

  group('Cổng cũ sau khi app chính bị dọn', () {
    const name = 'petserve.local_music';
    test('lệnh nhạc báo ngay, không treo và gỡ cổng chết', () async {
      final dead = ReceivePort();
      IsolateNameServer.registerPortWithName(dead.sendPort, name);
      dead.close();
      final watch = Stopwatch()..start();
      final reply = await dispatchMusicCommand('play', '');
      expect(reply.errorCode, 'NO_PLAYER');
      expect(watch.elapsed, lessThan(const Duration(seconds: 6)));
      expect(IsolateNameServer.lookupPortByName(name), isNull);
    });

    test('báo thức và ghi chú gửi lại khi cổng mới xuất hiện', () async {
      const note = 'petserve.private.note';
      const daily = MethodChannel('petserve/daily');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(daily, (_) async => true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            AlarmPlatform.instance.channel,
            (_) async => null,
          );
      final dead = ReceivePort();
      IsolateNameServer.removePortNameMapping(note);
      IsolateNameServer.registerPortWithName(dead.sendPort, note);
      dead.close();
      final live = ReceivePort();
      addTearDown(() {
        live.close();
        IsolateNameServer.removePortNameMapping(note);
      });
      final got = <Object?>[];
      live.listen((message) {
        final (Object? _, String? time, SendPort reply, int _) =
            message as (Object?, String?, SendPort, int);
        got.add(time);
        reply.send(true);
      });
      final opened = PrivateNoteHost.handoffAlarm(() async {
        Future<void>.delayed(const Duration(milliseconds: 200), () {
          IsolateNameServer.removePortNameMapping(note);
          IsolateNameServer.registerPortWithName(live.sendPort, note);
        });
        return true;
      }, time: '06:30');
      expect(await opened, isTrue);
      expect(got, ['06:30']);
    });
  });
}
