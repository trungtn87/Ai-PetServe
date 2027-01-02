import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:moneyflow/store.dart';
import 'package:moneyflow/finance.dart';

import '../alarm/data/alarm_platform.dart';
import '../alarm/domain/countdown_tool.dart';
import '../alarm/domain/manage_alarm_tool.dart';
import '../daily_dashboard/daily_data.dart';
import '../memory/memory_repository.dart';
import '../memory/sqlite_memory_repository.dart';
import '../music/music_commands.dart';
import '../tasks/task_schedule.dart';
import 'phrase_book.dart';
import 'plan.dart';

class _Local {
  bool enabled = true;
  String? body;
}

/// Edits and execution compete for the identical serialized snapshot. A stale
/// chat window cannot confirm a newer draft, even with the same request ID.
class ActionSlot {
  ActionSlot(this.repo);
  final ChatMemoryRepository repo;
  static final _ram = Expando<_Local>();
  _Local get _local => _ram[repo] ??= _Local();
  Future<(bool, Plan?)> read() async {
    final r = repo;
    final (enabled, body) = r is SqliteMemoryRepository
        ? await r.actionSlot()
        : (_local.enabled, _local.body);
    if (body == null) return (enabled, null);
    final plan = Plan.decode(body);
    if (plan.expires <= DateTime.now().millisecondsSinceEpoch ||
        plan.session != (await repo.revision()).$1) {
      if (r is! SqliteMemoryRepository && _local.body == body) {
        _local.body = null;
      }
      return (enabled, null);
    }
    return (enabled, plan);
  }

  Future<void> enable(bool value) async {
    final r = repo;
    if (r is SqliteMemoryRepository) return r.enableActions(value);
    _local.enabled = value;
    if (!value) _local.body = null;
  }

  Future<bool> swap(Plan? before, Plan? after) async {
    final session = (before ?? after!).session;
    if (after != null) {
      if (after.expires <= DateTime.now().millisecondsSinceEpoch) return false;
      after.revision++;
    }
    final r = repo;
    if (r is SqliteMemoryRepository) {
      return r.exchangeActions(
        session,
        before?.encode(),
        after?.encode(),
        after?.expires,
      );
    }
    if ((await r.revision()).$1 != session ||
        !_local.enabled ||
        _local.body != before?.encode()) {
      return false;
    }
    _local.body = after?.encode();
    return true;
  }

  Future<bool> current(Plan p) async =>
      (await read()).$2?.encode() == p.encode();
}

class ActionRunner {
  ActionRunner(this.slot, {this.ledger, AlarmPlatform? platform})
    : platform = platform ?? AlarmPlatform.instance;
  final ActionSlot slot;
  final MoneyStore? ledger;
  final AlarmPlatform platform;

  Future<T> _money<T>(Future<T> Function(MoneyStore) fn) async {
    final db = ledger ?? MoneyStore.onDevice();
    try {
      return await fn(db);
    } finally {
      if (ledger == null) await db.close();
    }
  }

  Future<List<Json>> sources(StepDraft step) => _money(
    (db) => db.transaction(() async {
      final generation = await db.setting('z_restore_id') ?? '';
      final accounts = await db.accounts();
      return [
        for (final a in accounts)
          if (a['archived'] == 0 &&
              (step.kind == Kind.expense
                  ? AccountKind.values.byName(a['kind']).isFunding
                  : AccountKind.values.byName(a['kind']).isMoney))
            {
              'source': a['id'],
              'sourceLabel': "${a['book_name']} · ${a['name']}",
              'book': a['book_id'],
              'version': a['revision'],
              'generation': generation,
            },
      ];
    }),
  );

  Future<void> _write(
    StepDraft s,
    Plan p,
    Future<bool> Function()? allowed,
  ) async {
    final d = s.data;
    await _money((db) async {
      if (!await slot.current(p)) throw StateError('session');
      final ok = await db.transaction(() async {
        final a = (await db.rows(
          'SELECT * FROM accounts WHERE id=? AND archived=0 AND icon<>?',
          [d['source'], '__deleted__'],
        )).firstOrNull;
        if (a == null ||
            a['revision'] != d['version'] ||
            a['book_id'] != d['book'] ||
            (await db.setting('z_restore_id') ?? '') != d['generation']) {
          d.remove('source');
          d.remove('sourceLabel');
          return false;
        }
        if ((await db.rows('SELECT id FROM transactions WHERE id=?', [
          s.id,
        ])).isEmpty) {
          if (allowed != null && !await allowed()) throw StateError('voice');
          await db.record(
            s.kind == Kind.income ? Operation.income : Operation.expense,
            d['amount'],
            d['source'],
            id: s.id,
            category: d['category'],
            date: d['date'],
            note: s.label,
          );
        }
        return true;
      });
      if (!ok) {
        s.stage = Stage.retry;
        s.result = 'Sổ đã thay đổi. Chọn lại nguồn.';
        return;
      }
      if (!await _receipt(db, s)) throw StateError('receipt');
      s.stage = Stage.done;
      s.result = 'Đã ghi ${dong(d['amount'])} · ${d['sourceLabel']}';
      try {
        if (await db.setting('z_auto') != 'off') {
          await platform.invoke<void>('moneyChanged');
        }
      } catch (_) {
        s.result += ' · Mở MoneyFlow để kiểm tra sao lưu.';
      }
    });
  }

  Future<bool> _receipt(MoneyStore db, StepDraft s) async {
    final d = s.data;
    return (await db.rows(
      'SELECT id FROM transactions WHERE id=? AND operation=? AND source_id=? AND amount=? AND business_date=? AND revision=1 AND category=? AND note=?',
      [
        s.id,
        s.kind.name,
        d['source'],
        d['amount'],
        d['date'],
        d['category'],
        s.label,
      ],
    )).isNotEmpty;
  }

  Future<List<Json>> reminders() async => [
    for (final row in await platform.invoke<List>('listReminders') ?? [])
      Map<String, dynamic>.from(row),
  ];

  void selectTask(StepDraft step, Json target) {
    step.data['target'] = target;
    if (step.kind != Kind.taskEdit) return;
    final changes = Map<String, dynamic>.of(step.data);
    final scheduled = DateTime.fromMillisecondsSinceEpoch(target['at'] as int);
    step.data.addAll(storedRule(target));
    step.data['note'] = target['note'] ?? '';
    if (changes['rule'] != null) {
      step.data.remove('advanceDays');
      step.data['calendar'] = 'solar';
    }
    step.data.addAll(changes);
    if (step.at == null && changes['rule'] == null) {
      step.data['keepSchedule'] = changes['newTitle'] != null;
      step.data['at'] = target['next_at'] ?? target['at'];
      step.data['zone'] = scheduled.timeZoneOffset.inMinutes;
      return;
    }
    final time = step.at;
    if (step.repeating) {
      final clock = step.data['localTime'];
      var at = scheduled;
      if (clock is String &&
          RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d(?::|$)').hasMatch(clock)) {
        final local = clock.split(':').take(2).map(int.parse).toList();
        at = DateTime.utc(2000, 1, 1, local[0], local[1]);
      }
      step.setTime(nextTaskPreview(DateTime.now(), at, step.data));
      step.data['localTime'] = '${two(at.hour)}:${two(at.minute)}';
      if (changes['rule'] != null) step.data.remove('leapMarch');
    } else if (time != null &&
        changes['editDate'] != true &&
        changes['delayMs'] == null) {
      step.setTime(
        DateTime(
          scheduled.year,
          scheduled.month,
          scheduled.day,
          time.hour,
          time.minute,
        ),
      );
    }
    step.data['ambiguous'] = changes['ambiguous'];
  }

  /// Đặt thẻ "Mình hiểu là…" chờ người dùng bấm Làm. Null khi đang có thẻ khác
  /// chờ xử lý, khi tắt tách lệnh, hoặc khi Z không có việc này.
  Future<Plan?> propose(
    String command, {
    required String heard,
    bool learn = true,
  }) async {
    final (enabled, before) = await slot.read();
    if (!enabled ||
        before != null &&
            (before.busy ||
                !before.immediate &&
                    before.guess == null &&
                    before.steps.any(
                      (s) => s.editable || s.stage == Stage.uncertain,
                    ))) {
      return null;
    }
    final plan = Planner.proposal(
      command,
      (await slot.repo.revision()).$1,
      DateTime.now(),
      heard: heard,
      learn: learn,
    );
    if (plan == null) return null;
    await prepareTasks(plan);
    return await slot.swap(before, plan) ? plan : null;
  }

  Future<void> prepareTasks(Plan plan) async {
    final alarms = plan.steps.where((step) => step.kind == Kind.alarmChange);
    if (alarms.isNotEmpty) {
      final rows = await platform.list();
      for (final step in alarms) {
        AlarmCommands.match(step, rows);
      }
    }
    final changes = plan.steps.where((step) => step.taskChange).toList();
    if (changes.isNotEmpty) {
      final rows = await reminders();
      for (final step in changes) {
        final title = Planner.normalize(step.label);
        final matches = rows
            .where((row) => Planner.normalize(row['title'] as String) == title)
            .toList();
        if (matches.length == 1) {
          selectTask(step, matches.single);
        } else if (matches.isEmpty) {
          step.checked = false;
          step.stage = Stage.skipped;
          step.result = 'Không tìm thấy việc đang chờ.';
        } else {
          step.data['matches'] = matches;
        }
      }
    }
    final newReminders = plan.steps.where((step) => step.kind == Kind.remind);
    for (final step in newReminders) {
      final at = step.at;
      if (at == null ||
          step.repeating ||
          step.data['ambiguous'] == true ||
          step.data['delayMs'] != null) {
        continue;
      }
      final next = Planner.upcoming(
        at,
        DateTime.fromMillisecondsSinceEpoch(plan.created),
        step.data,
      );
      if (next != at) step.setTime(next);
    }
    if (newReminders.isNotEmpty && platform.supported) {
      final zone = await platform.invoke<String>('taskZone');
      for (final step in newReminders) {
        if (zone != null) step.data['zoneId'] = zone;
      }
    }
  }

  void _savedBlocked(StepDraft step) {
    step.stage = Stage.done;
    step.data['registration'] = 'blocked';
    step.result = 'Đã lưu việc, nhưng thông báo đang tắt.';
  }

  Future<void> _saveTask(
    StepDraft step,
    Future<bool> Function()? allowed,
  ) async {
    final data = step.data;
    final target = data['target'] as Map?;
    final now = DateTime.now();
    final delay = data['delayMs'] as int?;
    final at = delay == null
        ? step.at!
        : now.add(Duration(milliseconds: delay));
    if (target == null &&
        (at.timeZoneOffset.inMinutes != data['zone'] ||
            data['zoneId'] != null &&
                platform.supported &&
                await platform.invoke<String>('taskZone') != data['zoneId'])) {
      step.stage = Stage.retry;
      step.result =
          'Múi giờ đã đổi. Gửi lại lời nhắc để chọn múi giờ hiện tại.';
      return;
    }
    if (!step.repeating &&
        !at.isAfter(now) &&
        (target == null || data['newTitle'] == null)) {
      step.stage = Stage.retry;
      step.result = 'Chọn lại giờ nhắc.';
      return;
    }
    final title = data['newTitle'] ?? step.label;
    if (allowed != null && !await allowed()) {
      step.stage = Stage.skipped;
      step.result = 'Phiên nói đã dừng. Chưa lưu việc.';
      return;
    }
    final mode = await platform.invoke<String>('putReminder', {
      'id': target?['id'] ?? step.id,
      'at': at.millisecondsSinceEpoch,
      'title': title,
      if (data.containsKey('ring')) 'ring': data['ring'],
      if (target != null) 'version': target['version'],
      if (data['note'] != null) 'note': data['note'],
      if (data['wallDate'] != null) 'wallDate': data['wallDate'],
      if (data['localTime'] != null && delay == null)
        'localTime': data['localTime'],
      if (target != null && data['keepSchedule'] == true) 'keepSchedule': true,
      if (data['zoneId'] != null) 'zone': data['zoneId'],
      if (step.repeating) ...{
        'rule': data['rule'],
        'calendar': data['calendar'] ?? 'solar',
        'advanceDays': advanceDays(data),
        if (data['ruleDay'] != null) 'ruleDay': data['ruleDay'],
        if (data['ruleMonth'] != null) 'ruleMonth': data['ruleMonth'],
        if (data['leapMarch'] != null) 'leapMarch': data['leapMarch'],
        if (data['anchor'] != null) 'anchor': data['anchor'],
      },
    });
    if (mode == 'blocked') {
      if (target == null) {
        _savedBlocked(step);
      } else {
        step.stage = Stage.done;
        step.result = 'Đã lưu việc. Thông báo đang tắt.';
      }
      return;
    }
    if (mode == 'invalid') {
      step.stage = Stage.retry;
      step.result = 'Không đổi được ngày âm.';
      return;
    }
    if (mode == 'past' || mode == 'changed') {
      step.stage = mode == 'changed' ? Stage.skipped : Stage.retry;
      step.result = mode == 'changed'
          ? 'Việc đã thay đổi. Gửi lại lệnh để xem bản mới.'
          : 'Chọn lại giờ nhắc.';
      return;
    }
    final receipt = (await reminders())
        .where(
          (row) =>
              row['id'] == (target?['id'] ?? step.id) && row['title'] == title,
        )
        .firstOrNull;
    if (!['exact', 'approx'].contains(mode) || receipt == null) {
      throw StateError('reminder');
    }
    data['savedAt'] = receipt['next_at'] ?? receipt['at'];
    step.result =
        'Đã đặt nhắc ${mode == 'approx' ? 'gần ' : ''}'
        '${stamp(DateTime.fromMillisecondsSinceEpoch(data['savedAt'] as int))}';
  }

  /// Claim one effect before invoking Android. With splitting off the slot
  /// remains disabled, so the result exists only in the originating panel.
  /// The same holds while [keep] waits in the slot: that card is never touched.
  Future<Plan?> runImmediate(
    Plan plan,
    Plan? previous, {
    required bool enabled,
    Plan? keep,
    required int lastMessageId,
    Future<bool> Function()? allowed,
  }) async {
    if (!plan.immediate || plan.steps.length != 1 || previous?.busy == true) {
      return null;
    }
    final step = plan.steps.single;
    final stored = enabled && keep == null;
    if (step.stage != Stage.draft && step.stage != Stage.clarify) return null;
    final name = 'petserve.phone.command.${plan.session}';
    final lock = ReceivePort();
    if (!IsolateNameServer.registerPortWithName(lock.sendPort, name)) {
      lock.close();
      return null;
    }
    try {
      Future<bool> current() async {
        final state = await slot.repo.readConversation(limit: 0);
        if (state.session != plan.session ||
            state.lastInsertedId != lastMessageId) {
          return false;
        }
        if (allowed != null && !await allowed()) return false;
        if (keep != null) return slot.current(keep);
        return enabled ? slot.current(plan) : !(await slot.read()).$1;
      }

      if (step.data['followUp'] == true) {
        final recent =
            previous != null &&
            previous.immediate &&
            previous.session == plan.session &&
            previous.expires > plan.created &&
            previous.steps.any(
              (item) =>
                  item.stage == Stage.done &&
                  (item.kind == Kind.countdown ||
                      item.kind == Kind.remaining) &&
                  item.result != CountdownTool.inactive &&
                  item.data['messageId'] == lastMessageId,
            );
        if (!recent) {
          step.stage = Stage.clarify;
          step.result = 'Bạn đang hỏi về bộ đếm hay việc khác?';
        }
      }
      if (step.stage == Stage.draft) {
        step.stage = Stage.running;
        step.data['started'] = plan.created;
        step.data['messageId'] = lastMessageId;
        step.result = 'Đang thực hiện…';
      }
      if (stored && !await slot.swap(previous, plan)) return null;
      if (!await current()) {
        if (stored) await slot.swap(plan, null);
        return null;
      }
      if (!plan.busy) return plan;
      final done = plan.copy();
      final output = done.steps.single;
      try {
        await _phone(output, current);
        if (output.stage == Stage.retry) {
          output.stage =
              output.kind == Kind.music &&
                  output.result.startsWith('Có nhiều bài khớp')
              ? Stage.clarify
              : Stage.failed;
        }
      } on PlatformException catch (error) {
        output.stage = Stage.failed;
        output.result =
            error.message ?? 'Android chưa thực hiện được lệnh này.';
      } catch (_) {
        output.stage = Stage.uncertain;
        output.result = 'Chưa xác minh được kết quả. Z sẽ không tự chạy lại.';
      }
      if (!await current()) {
        if (stored) await slot.swap(plan, null);
        return null;
      }
      if (stored && !await slot.swap(plan, done)) return null;
      return done;
    } finally {
      IsolateNameServer.removePortNameMapping(name);
      lock.close();
    }
  }

  Future<void> _phone(StepDraft s, Future<bool> Function() current) async {
    final d = s.data;
    switch (s.kind) {
      case Kind.music:
        final response = await dispatchMusicCommand(d['action'], d['value']);
        s.result = response.text;
        if (!response.isError &&
            d['action'] != 'now' &&
            !RegExp('^(Đã |Đang phát |Nhạc đã tắt)').hasMatch(response.text)) {
          s.stage = Stage.retry;
          return;
        }
        if (response.isError) {
          s.stage = response.errorCode == 'NO_PLAYER'
              ? Stage.failed
              : Stage.uncertain;
          return;
        }
      case Kind.countdown:
      case Kind.remaining:
      case Kind.cancelCountdown:
        final timer = s.kind == Kind.countdown
            ? await platform.invoke<Map>('getCountdown')
            : null;
        if (timer != null && timer['state'] != 'ringing') {
          s.stage = Stage.retry;
          s.result = 'Đang có bộ đếm. Hãy kiểm tra trước khi thay.';
          return;
        }
        s.result =
            await CountdownTool.execute(
              platform,
              {
                'action': switch (s.kind) {
                  Kind.countdown => 'start',
                  Kind.cancelCountdown => 'cancel',
                  _ => 'status',
                },
                'seconds': d['seconds'],
                'rounds': d['rounds'],
                'rest_seconds': d['restSeconds'],
                'silence': d['silence'],
                'control': ?d['control'],
              },
              current: current,
              confirm: (_) async => false,
              directStart: true,
              directCancel: true,
              onStarted: (id) => d['countdownId'] = id,
            ) ??
            'Phiên đã đổi. Z chưa thực hiện lệnh.';
        if (s.result == CountdownTool.inactive && d['followUp'] == true) {
          s.stage = Stage.clarify;
          s.result =
              'Không có bộ đếm đang chạy. Bạn muốn hỏi thời gian của việc nào?';
          return;
        }
      case Kind.alarms:
        final all = (await platform.list()).where(
          (a) => d['enabled'] == null || d['enabled'] == a['enabled'],
        );
        s.result = all.isEmpty
            ? 'Không có báo thức.'
            : all
                  .map(
                    (a) =>
                        "${a['time_hhmm']} · ${a['label']} · ${a['enabled'] == true ? 'Bật' : 'Tắt'}",
                  )
                  .join('\n');
      default:
        throw StateError('unsupported phone command');
    }
    s.stage = Stage.done;
  }

  /// Các lần nhắc trong [span], kể cả việc lặp chưa tới lượt hôm nay.
  Future<String> _agenda(AgendaSpan span) async {
    final now = DateTime.now();
    final range = span.range(now);
    final rows = <(DateTime, String)>[];
    for (final row in await reminders()) {
      final at = range == null
          ? DateTime.fromMillisecondsSinceEpoch(
              (row['next_at'] ?? row['at']) as int,
            )
          : occurrence(row, range.$1, range.$2, now);
      if (at == null || row['status'] != null && row['status'] != 'active') {
        continue;
      }
      final repeat = repeatLabel(storedRule(row));
      final day =
          '${two(at.hour)}:${two(at.minute)} · ${two(at.day)}/${two(at.month)}';
      rows.add((
        at,
        [
          row['title'] as String,
          day,
          if (at.isBefore(now)) 'Đã lỡ',
          if (repeat.isNotEmpty) repeat,
        ].join(' · '),
      ));
    }
    rows.sort((a, b) => a.$1.compareTo(b.$1));
    if (rows.isEmpty) {
      return switch (span) {
        AgendaSpan.all => 'Không có việc nào đang chờ.',
        AgendaSpan.tomorrow => 'Ngày mai chưa có lịch nhắc.',
        AgendaSpan.after => 'Ngày kia chưa có lịch nhắc.',
        AgendaSpan.week => 'Từ nay đến hết tuần chưa có lịch nhắc.',
        AgendaSpan.nextWeek => 'Tuần sau chưa có lịch nhắc.',
        AgendaSpan.today => 'Hôm nay bạn không còn việc nào.',
      };
    }
    const most = 15;
    return [
      for (final row in rows.take(most)) row.$2,
      if (rows.length > most) 'Còn ${rows.length - most} việc trong mục Việc.',
    ].join('\n');
  }

  Future<void> _changeAlarms(StepDraft s) async {
    final action = s.data['action'] as String;
    final targets = [
      for (final row in s.data['targets'] as List)
        Map<String, dynamic>.from(row as Map),
    ];
    final tool = ManageAlarmTool(platform);
    for (final alarm in targets) {
      try {
        await tool.execute({
          'action': action == 'delete' ? 'delete' : 'toggle',
          'alarm_id': alarm['id'],
          'expectedRevision': alarm['revision'] ?? 0,
          if (action != 'delete') 'enabled': action == 'on',
        });
      } catch (_) {
        // Phần đọc lại bên dưới cho biết lịch nào chưa đổi.
      }
    }
    // Đọc lại danh sách, chỉ báo xong khi Android đã đổi thật.
    final after = {for (final row in await platform.list()) row['id']: row};
    bool done(Json alarm) => switch (action) {
      'delete' => !after.containsKey(alarm['id']),
      'on' => after[alarm['id']]?['enabled'] == true,
      _ => after[alarm['id']]?['enabled'] != true,
    };
    final left = targets.where((alarm) => !done(alarm)).toList();
    if (left.isNotEmpty) {
      s.stage = Stage.skipped;
      s.result =
          'Chưa đổi được báo thức ${left.map((a) => a['time_hhmm']).join(', ')}. '
          '${action == 'on' ? 'Mở Báo thức để kiểm tra quyền rồi thử lại.' : 'Gửi lại lệnh để xem lịch mới.'}';
      return;
    }
    final word = switch (action) {
      'on' => 'bật',
      'delete' => 'xóa',
      _ => 'tắt',
    };
    s.result =
        'Đã $word ${targets.length == 1 ? '' : '${targets.length} '}báo thức '
        '${targets.map((a) => a['time_hhmm']).join(', ')}.';
  }

  Future<void> _execute(
    StepDraft s,
    Plan p,
    Future<bool> Function()? allowed,
  ) async {
    final d = s.data;
    if (!await slot.current(p)) return;
    if (allowed != null && !await allowed()) {
      s.stage = Stage.skipped;
      s.result = 'Phiên nói đã dừng. Chưa thực hiện.';
      return;
    }
    switch (s.kind) {
      case Kind.expense:
      case Kind.income:
        await _write(s, p, allowed);
        return;
      case Kind.remind:
      case Kind.taskEdit:
        await _saveTask(s, allowed);
        if (s.stage != Stage.running) return;
      case Kind.lunarAnswer:
        s.result = d['answer'] as String;
      case Kind.tasksToday when d['span'] != null:
        s.result = await _agenda(AgendaSpan.values.byName(d['span']));
      case Kind.tasksToday:
        final source = DailySource(platform: platform);
        final tasks = await source.tasks();
        final lines = [
          for (final task in tasks.remaining) '${task.title} · ${task.label}',
        ];
        try {
          final agenda = await _money(
            (db) => readDailyMoney(source.clock(), ledger: db),
          );
          final dues = [...agenda.today, ...agenda.upcoming];
          // Only the local action card receives these rows. They are never
          // task targets or chat messages in the synced conversation.
          d['moneyDues'] = [
            for (final due in dues)
              {'date': due.date, 'name': due.name, 'page': due.page.path},
          ];
          if (lines.isEmpty && dues.isEmpty) {
            lines.add('Hôm nay bạn không còn việc nào.');
          }
        } catch (_) {
          lines.add('Chưa đọc được MoneyFlow');
        }
        s.result = lines.join('\n');
      case Kind.alarmChange:
        await _changeAlarms(s);
        if (s.stage != Stage.running) return;
      case Kind.taskDone:
      case Kind.taskSnooze:
      case Kind.taskStop:
        final target = Map<String, dynamic>.from(d['target'] as Map);
        final action = switch (s.kind) {
          Kind.taskDone => 'done',
          Kind.taskSnooze => 'snooze',
          _ => 'stop',
        };
        final changed = await platform.invoke<bool>('changeTask', {
          'id': target['id'],
          'version': target['version'],
          'action': action,
          if (target['one_shot_missed_at'] != null)
            'occurrence': target['one_shot_missed_at'],
          if (d['minutes'] != null) 'minutes': d['minutes'],
        });
        if (changed != true) {
          s.stage = Stage.skipped;
          s.result = 'Việc đã thay đổi. Gửi lại lệnh để xem bản mới.';
          return;
        }
        s.result = switch (action) {
          'done' => 'Đã hoàn tất lần này.',
          'snooze' => "Đã hoãn ${d['minutes']} phút.",
          _ => 'Đã hủy lịch nhắc.',
        };
      case Kind.music:
      case Kind.countdown:
      case Kind.remaining:
      case Kind.cancelCountdown:
      case Kind.alarms:
        await _phone(s, () => slot.current(p));
        return;
      default:
        throw StateError('unsupported');
    }
    s.stage = Stage.done;
  }

  Future<void> run(
    Plan plan,
    void Function(Plan) onChange, {
    Future<bool> Function()? allowed,
  }) async {
    if (plan.busy || plan.chosen.isEmpty || plan.chosen.any((s) => !s.ready)) {
      return;
    }
    var active = plan;
    final selected = plan.chosen.map((s) => s.id).toList();
    for (final id in selected) {
      final claim = active.copy();
      for (final item in claim.steps) {
        if (item.editable && !item.checked && !item.separate) {
          item.stage = Stage.skipped;
          item.result = 'Đã bỏ qua.';
        }
      }
      final step = claim.steps.singleWhere((s) => s.id == id);
      step.stage = Stage.running;
      step.result = 'Đang thực hiện…';
      step.data['started'] = DateTime.now().millisecondsSinceEpoch;
      if (!await slot.swap(active, claim)) return;
      onChange(claim);
      final next = claim.copy();
      final output = next.steps.singleWhere((s) => s.id == id);
      try {
        await _execute(output, claim, allowed);
      } catch (_) {
        output.stage = Stage.uncertain;
        output.result = 'Cần kiểm tra. Z sẽ không tự chạy lại.';
      }
      if (!await slot.swap(claim, next)) return;
      onChange(next);
      active = next;
    }
    if (active.guess case {
      'heard': final String heard,
      'command': final String command,
      'learn': true,
    } when active.steps.every((s) => s.stage == Stage.done)) {
      await PhraseBook.learn(heard, command);
    }
  }

  /// Never replay an interrupted write. Only reconcile verifiable receipts.
  Future<Plan> recover(Plan p) async {
    final next = p.copy();
    final s = next.steps.firstWhere((s) => s.stage == Stage.running);
    if (DateTime.now().millisecondsSinceEpoch - s.data['started'] < 45000) {
      return p;
    }
    var ok = false;
    try {
      if (s.financial) ok = await _money((db) => _receipt(db, s));
      if (s.kind == Kind.remind) {
        final receipt = (await reminders())
            .where((r) => r['id'] == s.id && r['title'] == s.label)
            .firstOrNull;
        final mode = receipt?['registration'];
        if (mode == 'blocked') {
          _savedBlocked(s);
        }
        ok = mode == 'exact' || mode == 'approx';
      }
    } catch (_) {}
    if (s.stage == Stage.running) {
      s.stage = ok ? Stage.done : Stage.uncertain;
      s.result = ok
          ? 'Đã đối chiếu thành công.'
          : 'Cần kiểm tra. Không tự chạy lại.';
    }
    return await slot.swap(p, next) ? next : p;
  }
}
