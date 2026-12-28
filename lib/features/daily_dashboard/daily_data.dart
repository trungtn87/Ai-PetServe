import 'package:flutter/services.dart';
import 'package:moneyflow/deadlines.dart';
import 'package:moneyflow/planning.dart';
import 'package:moneyflow/store.dart';

import '../actions/plan.dart' show Json;
import '../alarm/data/alarm_platform.dart';

const dailyChannel = MethodChannel('petserve/daily');

int fireAt(Json row) => (row['fire_at'] ?? row['due_at']) as int;
String calendarDay(DateTime date) => date.toIso8601String().substring(0, 10);
String wallStamp(DateTime date) =>
    '${calendarDay(date)} ${date.toIso8601String().substring(11, 16)}';
String shortStamp(String stamp) =>
    '${stamp.substring(8, 10)}/${stamp.substring(5, 7)} · ${stamp.substring(11)}';

/// Raw Android snapshot. Keep all occurrences for the calendar and missed tab.
class TaskSnapshot {
  TaskSnapshot(this.active, this.done, this.missed, this.mode);

  final List<Json> active, done, missed;
  final String mode;

  static Future<TaskSnapshot> read(AlarmPlatform platform) async {
    final snapshot = (await platform.invoke<Map>('loadTasksSnapshot'))!;
    List<Json> rows(String key) => (snapshot[key] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    return TaskSnapshot(
      rows('active'),
      rows('done'),
      rows('missed'),
      snapshot['mode'] as String,
    );
  }
}

typedef TaskKey = (String, int?);
typedef NextTime = ({int at, String wall});

class DailyTask {
  DailyTask(
    this.row,
    this.wall,
    this.sourceDay,
    this.next,
    this.missed,
    this.zoneKnown,
  );

  final Json row;
  final String wall, sourceDay;
  final NextTime? next;
  final bool missed, zoneKnown;
  String get title => row['title'] as String;
  String get zone => row['zone'] as String? ?? '';
  int get at => fireAt(row);
  int? get original =>
      (row['scheduled_at'] ?? row['one_shot_missed_at']) as int?;
  TaskKey get key => (row['id'] as String? ?? '', original);
  bool get isToday => wall.startsWith(sourceDay);
  bool get differentWallTime =>
      zoneKnown && wall != wallStamp(DateTime.fromMillisecondsSinceEpoch(at));
  bool get once => row['rule'] == 'once';
  bool get hasTarget =>
      original != null &&
      row['version'] is int &&
      key.$1.isNotEmpty &&
      zoneKnown &&
      row['status'] != 'cancelled';
  bool get canMove => hasTarget && once && next != null;
  bool get canSnooze => hasTarget && (!missed || once);
  bool sameVersion(DailyTask other) =>
      key == other.key &&
      row['version'] == other.row['version'] &&
      row['rule'] == other.row['rule'] &&
      at == other.at &&
      zone == other.zone &&
      missed == other.missed;

  String get label {
    final time = isToday ? wall.substring(11) : shortStamp(wall);
    return [
      time,
      if (missed) 'Đã lỡ',
      if (row['occurrence_status'] == 'snoozed') 'Đã hoãn',
      if (row['calendar'] == 'lunar') 'Âm lịch',
      if (!once) 'Lặp',
      if (!zoneKnown) 'Kiểm tra múi giờ',
    ].join(' · ');
  }
}

/// The primary key is the original occurrence, never the snoozed timestamp or title.
/// History is kept separate: Android permits reusing a completed time after an edit.
class DailyTasks {
  DailyTasks(this.mode);
  final String mode;
  final overdue = <DailyTask>[],
      today = <DailyTask>[],
      upcoming = <DailyTask>[],
      done = <DailyTask>[];
  Iterable<DailyTask> get remaining => overdue.followedBy(today);
  int get count => overdue.length + today.length;
  int? nextSourceMidnight;
  int get doneToday => done.where((task) => task.isToday).length;
  Iterable<DailyTask> get firstThree => remaining.take(3);
  bool get blocked => mode != 'exact' && mode != 'approx';

  static DailyTasks group(
    TaskSnapshot snapshot,
    DateTime now, {
    List<Json>? times,
  }) {
    final result = DailyTasks(snapshot.mode);
    final seen = <TaskKey>{};
    var index = 0;
    void add(Json row, {bool missed = false, bool done = false}) {
      final resolved = times?[index++];
      final fire = DateTime.fromMillisecondsSinceEpoch(
        fireAt(row),
        isUtc: now.isUtc,
      );
      final next = resolved?['at'] as int?;
      final task = DailyTask(
        row,
        resolved?['fire'] as String? ?? wallStamp(fire),
        resolved?['today'] as String? ?? calendarDay(now),
        next == null ? null : (at: next, wall: resolved!['next'] as String),
        missed,
        resolved?['today'] != null && (row['zone'] as String? ?? '').isNotEmpty,
      );
      final midnight = resolved?['midnight'] as int?;
      if (midnight != null &&
          midnight > now.millisecondsSinceEpoch &&
          (result.nextSourceMidnight == null ||
              midnight < result.nextSourceMidnight!)) {
        result.nextSourceMidnight = midnight;
      }
      final status = row['occurrence_status'];
      if (done || status == 'done') {
        result.done.add(task);
        return;
      }
      if (row['status'] != null && row['status'] != 'active' ||
          status == 'cancelled' ||
          status == 'skipped' ||
          (task.original != null &&
              task.key.$1.isNotEmpty &&
              !seen.add(task.key))) {
        return;
      }
      if (missed || task.at < now.millisecondsSinceEpoch) {
        result.overdue.add(task);
      } else if (task.isToday) {
        result.today.add(task);
      } else {
        result.upcoming.add(task);
      }
    }

    // A missed one-shot also has a left-join placeholder in active.
    for (final row in snapshot.missed) {
      add(row, missed: true);
    }
    for (final row in snapshot.active) {
      add(
        row,
        missed:
            row['occurrence_status'] == 'missed' ||
            row['one_shot_missed_at'] != null && row['scheduled_at'] == null,
      );
    }
    for (final row in snapshot.done) {
      add(row, done: true);
    }
    int compare(DailyTask a, DailyTask b) {
      final byTime = a.at.compareTo(b.at);
      if (byTime != 0) return byTime;
      final byId = a.key.$1.compareTo(b.key.$1);
      return byId != 0 ? byId : (a.original ?? 0).compareTo(b.original ?? 0);
    }

    for (final group in [result.overdue, result.today, result.upcoming]) {
      group.sort(compare);
    }
    result.done.sort((a, b) => compare(b, a));
    return result;
  }
}

class DailyMoney {
  DailyMoney(MoneyAgenda agenda) : enabled = agenda.enabled {
    final end = shiftDate(agenda.today, 7);
    for (final due in agenda.dues) {
      if (due.date == agenda.today) {
        today.add(due);
      } else if (due.date.compareTo(agenda.today) > 0 &&
          due.date.compareTo(end) <= 0) {
        upcoming.add(due);
      }
    }
  }
  final bool enabled;
  final today = <MoneyDue>[], upcoming = <MoneyDue>[];
}

Future<DailyMoney> readDailyMoney(DateTime now, {MoneyStore? ledger}) async {
  final store = ledger ?? MoneyStore.onDevice();
  try {
    return DailyMoney(await moneyAgenda(store, now: now));
  } finally {
    if (ledger == null) await store.close();
  }
}

enum DailyAction { done, snooze, tomorrow }

enum DailyResult {
  saved,
  changed,
  openTasks,
  approximate,
  notificationsOff,
  unknown,
}

class DailySource {
  DailySource({AlarmPlatform? platform, DateTime Function()? clock})
    : platform = platform ?? AlarmPlatform.instance,
      clock = clock ?? DateTime.now;
  final AlarmPlatform platform;
  final DateTime Function() clock;

  Future<DailyTasks> tasks() async =>
      resolve(await TaskSnapshot.read(platform));

  /// Reuse the existing screen's snapshot without a second native task read.
  Future<DailyTasks> resolve(TaskSnapshot raw) async {
    final now = clock();
    final rows = [...raw.missed, ...raw.active, ...raw.done];
    List<Json>? times;
    if (rows.any((r) => r['zone'] != null)) {
      final List<Map>? values;
      try {
        values = await dailyChannel.invokeListMethod<Map>('times', {
          'now': now.millisecondsSinceEpoch,
          'rows': [
            for (final r in rows)
              {
                'zone': r['zone'] ?? '',
                'at': fireAt(r),
                'once': r['rule'] == 'once',
              },
          ],
        });
      } on MissingPluginException {
        // Legacy host. Keep tasks readable, but disable direct board writes.
        return DailyTasks.group(raw, now);
      }
      if (values == null || values.length != rows.length) {
        throw StateError('Không đọc được giờ của việc.');
      }
      times = values.map(Map<String, dynamic>.from).toList();
    }
    return DailyTasks.group(raw, now, times: times);
  }

  Future<DailyMoney> money() => readDailyMoney(clock());

  Future<bool> available({bool watch = false}) async {
    try {
      if (await dailyChannel.invokeMethod<bool>(watch ? 'watch' : 'unlocked') !=
          true) {
        return false;
      }
      return await platform.active() == null;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openTasks({
    bool missed = false,
    bool Function()? beforeLaunch,
  }) async {
    try {
      if (!await available() || beforeLaunch?.call() == false) return false;
      return await dailyChannel.invokeMethod<bool>('openTasks', missed) == true;
    } catch (_) {
      return false;
    }
  }

  Future<DailyResult> change(
    DailyTask shown,
    DailyAction action, {
    required bool Function() current,
  }) async {
    try {
      if (!shown.hasTarget) return DailyResult.openTasks;
      final latest = await tasks();
      if (latest.blocked) return DailyResult.openTasks;
      final task = latest.remaining
          .where((t) => t.key == shown.key)
          .firstOrNull;
      if (task == null || !shown.sameVersion(task)) return DailyResult.changed;
      if (!task.hasTarget ||
          (action == DailyAction.snooze && !task.canSnooze)) {
        return DailyResult.openTasks;
      }
      if (!current() || !await available() || !current()) {
        return DailyResult.changed;
      }
      final args = {'id': task.key.$1, 'version': task.row['version']};
      if (action == DailyAction.tomorrow) {
        if (!task.canMove ||
            shown.next != task.next ||
            task.next!.at <= clock().millisecondsSinceEpoch) {
          return DailyResult.changed;
        }
        final mode = await platform.invoke<String>('putReminder', {
          ...args,
          'at': task.next!.at,
          'title': task.title,
          'note': task.row['note'] ?? '',
          'rule': 'once',
          'calendar': task.row['calendar'] ?? 'solar',
          'zone': task.zone,
        });
        return switch (mode) {
          'exact' => DailyResult.saved,
          'approx' => DailyResult.approximate,
          'blocked' => DailyResult.notificationsOff,
          'past' || 'invalid' || 'changed' => DailyResult.changed,
          _ => DailyResult.unknown,
        };
      }
      final ok = await platform.invoke<bool>('changeTask', {
        ...args,
        'action': action.name,
        'occurrence': task.original,
        if (action == DailyAction.snooze) 'minutes': 15,
      });
      return ok == true ? DailyResult.saved : DailyResult.changed;
    } catch (_) {
      return DailyResult.unknown;
    }
  }
}
