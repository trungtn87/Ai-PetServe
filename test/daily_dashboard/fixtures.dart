import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/command.dart';
import 'package:petserve/features/actions/plan.dart' show Json;
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

final noon = DateTime(2026, 12, 27, 12);
int time(int hour, [int minute = 0]) =>
    DateTime(2026, 12, 27, hour, minute).millisecondsSinceEpoch;

Json row(
  String id,
  int hour, {
  String? title,
  int? fire,
  String rule = 'once',
  String? status,
  int version = 4,
}) => {
  'title': title ?? id,
  'id': id,
  'status': 'active',
  'rule': rule,
  'scheduled_at': time(hour),
  'fire_at': fire ?? time(hour),
  'due_at': time(hour),
  'version': version,
  'zone': 'Asia/Ho_Chi_Minh',
  'note': 'Ghi chú không được hiện',
  'occurrence_status': status,
};

DailyMoney exampleMoney() => DailyMoney((
  today: '2026-12-27',
  enabled: false,
  dues: [
    for (final day in ['2026-12-27', '2026-12-28', '2027-01-03', '2027-01-04'])
      (date: day, name: 'Dữ liệu sổ riêng', page: MoneyPage.recurring),
  ],
));

class SampleSource extends DailySource {
  SampleSource({DateTime? now}) : super(clock: () => now ?? noon);
  Future<DailyMoney>? ledger;
  int moneyCalls = 0;
  @override
  Future<DailyMoney> money() async {
    moneyCalls++;
    return ledger ?? Future.value(exampleMoney());
  }
}

class FakePhone {
  String mode = 'exact';
  bool? unlocked = true;
  bool alarm = false, error = false;
  int reads = 0, opens = 0, changes = 0, recorded = 0;
  Json? lastWrite;
  List<Json> active = [
    row('4', 19, title: 'Ghé thư viện'),
    row('1', 9, title: 'Gửi báo cáo'),
    row('2', 13, title: 'Gọi cho nhóm'),
    row('3', 15, title: 'Họp dự án', rule: 'daily'),
  ];
  List<Json> done = [row('5', 8, title: 'Đặt lịch', status: 'done')];
  List<Json> missed = [];
  Future<Object?> native(MethodCall call) async {
    final args = call.arguments as Map?;
    switch (call.method) {
      case 'getActiveAlarm':
        return alarm ? {'sessionId': 'second'} : null;
      case 'loadTasksSnapshot':
        reads++;
        if (error) throw PlatformException(code: 'TASK_ERROR');
        return {'active': active, 'done': done, 'missed': missed, 'mode': mode};
      case 'changeTask':
      case 'putReminder':
        changes++;
        lastWrite = Map<String, dynamic>.from(args!);
        final task = active
            .where(
              (r) =>
                  r['id'] == args['id'] &&
                  r['version'] == args['version'] &&
                  (call.method == 'putReminder' ||
                      r['scheduled_at'] == args['occurrence']),
            )
            .firstOrNull;
        if (task == null) {
          return call.method == 'putReminder' ? 'changed' : false;
        }
        recorded++;
        if (call.method == 'putReminder') {
          task['fire_at'] = task['scheduled_at'] = args['at'];
          task['version']++;
          return mode;
        }
        if (args['action'] == 'snooze') {
          task['fire_at'] += 900000;
          task['version']++;
          task['occurrence_status'] = 'snoozed';
        } else {
          active.remove(task);
          done.add({...task, 'occurrence_status': 'done'});
        }
        return true;
      default:
        fail('Unexpected native call ${call.method}');
    }
  }

  Future<Object?> daily(MethodCall call) async {
    switch (call.method) {
      case 'watch':
      case 'unlocked':
        return unlocked;
      case 'unwatch':
        return null;
      case 'openTasks':
        opens++;
        return true;
      case 'times':
        final now = DateTime.fromMillisecondsSinceEpoch(call.arguments['now']);
        return [for (final item in call.arguments['rows']) _resolve(item, now)];
      default:
        fail('Unexpected daily call ${call.method}');
    }
  }

  Json _resolve(Map item, DateTime now) {
    final at = DateTime.fromMillisecondsSinceEpoch(item['at']);
    final tomorrow = DateTime(
      now.year,
      now.month,
      now.day + 1,
      at.hour,
      at.minute,
    );
    return {
      'fire': wallStamp(at),
      'today': calendarDay(now),
      if (item['once']) ...{
        'at': tomorrow.millisecondsSinceEpoch,
        'next': wallStamp(tomorrow),
      },
    };
  }

  void install({bool count = false}) {
    SharedPreferences.setMockInitialValues({
      'daily_money_count': count,
      'daily_menu': true,
    });
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AlarmPlatform.instance.channel, native);
    messenger.setMockMethodCallHandler(dailyChannel, daily);
    addTearDown(() {
      messenger.setMockMethodCallHandler(AlarmPlatform.instance.channel, null);
      messenger.setMockMethodCallHandler(dailyChannel, null);
    });
  }
}
