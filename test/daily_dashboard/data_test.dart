import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/daily_dashboard/daily_data.dart';

import 'fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakePhone phone;
  late SampleSource source;
  setUp(() {
    phone = FakePhone()..install();
    source = SampleSource();
  });

  test(
    '1 late, 3 today, 1 done, canceled excluded, stable first three',
    () async {
      phone.active.add({...row('c', 6), 'status': 'cancelled'});
      final data = await source.tasks();
      expect(data.overdue.single.key.$1, '1');
      expect(data.today.map((e) => e.key.$1), ['2', '3', '4']);
      expect(data.firstThree.map((e) => e.key.$1), ['1', '2', '3']);
      expect(data.doneToday, 1);
      expect(data.count, 4);
      expect(phone.reads, 1);
      expect(phone.changes, 0);
    },
  );

  test('duplicate title, lunar occurrence, snooze across midnight and missed placeholder', () async {
    phone.active = [
      {...row('m', 8), 'scheduled_at': null, 'one_shot_missed_at': time(8)},
      {...row('a', 14, title: 'Trùng', rule: 'monthly'), 'calendar': 'lunar'},
      row('a', 24 + 14, title: 'Trùng', rule: 'monthly'),
      row('b', 14, title: 'Trùng'),
      row('s', 23, fire: time(24, 10), status: 'snoozed'),
    ];
    phone.missed = [
      row('m', 8, status: 'missed'),
      row('a', -10, rule: 'monthly', status: 'missed'),
    ];
    phone.done.add(row('a', 14, status: 'done'));
    final data = await source.tasks();
    expect(data.count, 4);
    expect(data.overdue.map((e) => e.key.$1), ['a', 'm']);
    expect(data.overdue.first.canSnooze, isFalse);
    expect(data.overdue.last.canSnooze, isTrue);
    expect(data.today.map((e) => e.key.$1), ['a', 'b']);
    expect(data.today.first.label, contains('Âm lịch'));
    expect(data.upcoming.first.key, ('s', time(23)));
    expect(data.upcoming.first.wall, '2026-12-28 00:10');
    expect(data.upcoming.last.key, ('a', time(38)));
  });

  test('wall time belongs to source after device zone change', () {
    final r = row('zone', 22);
    final data = DailyTasks.group(
      TaskSnapshot([r], [], [], 'exact'),
      noon,
      times: [
        {'today': '2026-12-27', 'fire': '2026-12-28 05:00'},
      ],
    );
    expect(data.upcoming.single.title, 'zone');
    expect(data.count, 0);
  });

  test(
    'D+7 included, D+8 excluded, notification switch never removes dues',
    () {
      final money = exampleMoney();
      expect(money.today.single.date, '2026-12-27');
      expect(money.upcoming.map((d) => d.date), ['2026-12-28', '2027-01-03']);
      expect(money.enabled, isFalse);
    },
  );

  test('real moneyAgenda on a fake ledger follows midnight UTC+7', () async {
    final db = MoneyStore.memory();
    addTearDown(db.close);
    await db.setSetting('manual_due', '2026-12-28');
    final before = await readDailyMoney(
      DateTime.utc(2026, 12, 27, 16, 59),
      ledger: db,
    );
    final after = await readDailyMoney(
      DateTime.utc(2026, 12, 27, 17),
      ledger: db,
    );
    expect(before.upcoming.single.page, MoneyPage.reminders);
    expect(after.today.single.page, MoneyPage.reminders);
    expect(after.enabled, isFalse);
    expect(await db.rows('SELECT * FROM transactions'), isEmpty);
  });

  test('concurrent windows can commit a given occurrence only once', () async {
    final other = SampleSource();
    final first = (await source.tasks()).overdue.single;
    final second = (await other.tasks()).overdue.single;
    final outcomes = await Future.wait([
      source.change(first, DailyAction.done, current: () => true),
      other.change(second, DailyAction.done, current: () => true),
    ]);
    expect(outcomes, unorderedEquals([DailyResult.saved, DailyResult.changed]));
    expect(phone.recorded, 1);
    expect(phone.done.length, 2);
    expect(phone.lastWrite!['occurrence'], time(9));
    expect(phone.lastWrite!.containsKey('note'), isFalse);
  });

  test('snooze keeps original occurrence, no writes after revoked permission or stale selection', () async {
    final task = (await source.tasks()).today.first;
    Future<DailyResult> save() =>
        source.change(task, DailyAction.snooze, current: () => true);
    phone.mode = 'blocked';
    expect(await save(), DailyResult.openTasks);
    phone.mode = 'exact';
    phone.unlocked = null;
    expect(await save(), DailyResult.changed);
    phone.unlocked = true;
    phone.alarm = true;
    expect(await save(), DailyResult.changed);
    phone.alarm = false;
    expect(await save(), DailyResult.saved);
    expect(phone.lastWrite, {
      'id': '2',
      'version': 4,
      'action': 'snooze',
      'minutes': 15,
      'occurrence': time(13),
    });
    expect(await save(), DailyResult.changed);
    final snoozed = (await source.tasks()).today.first;
    expect(snoozed.at, time(13, 15));
    expect(snoozed.original, time(13));
    expect(phone.recorded, 1);
  });

  test(
    'moving a task to tomorrow leaves the existing ring choice intact',
    () async {
      phone.active.first['ring'] = 1;
      final task = (await source.tasks()).today.firstWhere(
        (t) => t.key.$1 == '4',
      );
      expect(
        await source.change(task, DailyAction.tomorrow, current: () => true),
        DailyResult.saved,
      );
      expect(phone.lastWrite, isNot(contains('ring')));
      expect(phone.active.first['ring'], 1);
    },
  );
  test(
    'no reschedule of a series or stale one-shot across day change',
    () async {
      final items = await source.tasks();
      final series = items.today[1];
      expect(series.canMove, isFalse);
      expect(
        await source.change(series, DailyAction.tomorrow, current: () => true),
        DailyResult.changed,
      );
      final later = SampleSource(now: DateTime(2026, 12, 28));
      expect(
        await later.change(
          items.overdue.first,
          DailyAction.tomorrow,
          current: () => true,
        ),
        DailyResult.changed,
      );
      expect(phone.changes, 0);
    },
  );
}
