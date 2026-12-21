import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/deadlines.dart';
import 'package:moneyflow/store.dart';

import '../actions/plan.dart';
import '../alarm/data/alarm_platform.dart';
import '../money.dart';
import 'task_editor.dart';
import 'task_calendar.dart';
import 'task_schedule.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.missed = false, this.ledger});
  final MoneyStore? ledger;
  final bool missed;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with WidgetsBindingObserver {
  final _platform = AlarmPlatform.instance;
  MoneyAgenda? _money;
  bool _moneyFailed = false;
  List<Json>? _active;
  List<Json> _done = [], _missed = [];
  bool _failed = false, _changing = false;
  int _loadVersion = 0;
  String? _mode;
  late bool _showMissed = widget.missed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    // Local task actions must stay responsive even if opening the ledger stalls.
    unawaited(_loadMoney(version));
    await _loadTasks(version);
  }

  Future<void> _loadMoney(int version) async {
    try {
      final store = widget.ledger ?? MoneyStore.onDevice();
      final MoneyAgenda agenda;
      try {
        agenda = await moneyAgenda(store);
      } finally {
        if (widget.ledger == null) await store.close();
      }
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _money = agenda;
        _moneyFailed = false;
      });
    } catch (_) {
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _money = null;
        _moneyFailed = true;
      });
    }
  }

  Future<void> _loadTasks(int version) async {
    try {
      final snapshot = (await _platform.invoke<Map>('loadTasksSnapshot'))!;
      if (!mounted || version != _loadVersion) return;
      List<Json> rows(String key) => (snapshot[key] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final mode = snapshot['mode'] as String;
      final active = rows('active');
      final done = rows('done');
      final missed = rows('missed');
      setState(() {
        _mode = mode;
        _active = active;
        _done = done;
        _missed = missed;
        _failed = false;
      });
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    }
  }

  Future<void> _change(Json row, String action, {DateTime? date}) async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final args = <String, dynamic>{
        'id': row['id'],
        'version': row['version'],
      };
      Object? result;
      if (action == 'edit' || date != null) {
        final draft = date != null
            ? (StepDraft(
                Kind.remind,
                '',
                data: {
                  'fromCalendar': true,
                  'day': date.millisecondsSinceEpoch,
                },
              )..setTime(DateTime(date.year, date.month, date.day, 8)))
            : StepDraft(
                Kind.taskEdit,
                row['title'] as String,
                data: {
                  ...storedRule(row),
                  'at': row['next_at'] ?? row['due_at'],
                  'target': row,
                  'note': row['note'],
                },
              );
        if (!await editTaskDraft(context, draft) || !mounted) return;
        final data = draft.data;
        result = await _platform.invoke<Object>('putReminder', {
          if (date == null) ...args else 'id': draft.id,
          'at': data['at'],
          'title': data['newTitle'] ?? draft.label,
          'note': data['note'],
          if (data['zoneId'] != null) 'zone': data['zoneId'],
          'calendar': data['calendar'],
          'advanceDays': advanceDays(data),
          'rule': data['rule'],
          'localTime': data['localTime'],
          if (data.containsKey('wallDate')) 'wallDate': data['wallDate'],
          if (data.containsKey('ruleDay')) 'ruleDay': data['ruleDay'],
          if (data.containsKey('ruleMonth')) 'ruleMonth': data['ruleMonth'],
          if (data.containsKey('leapMarch')) 'leapMarch': data['leapMarch'],
          if (data['keepSchedule'] == true) 'keepSchedule': true,
        });
      } else {
        if (action == 'stop') {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(
                row['rule'] == 'once' ? 'Hủy nhắc?' : 'Dừng cả chuỗi?',
              ),
              content: Text(row['title'] as String),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Giữ lịch'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Dừng'),
                ),
              ],
            ),
          );
          if (confirmed != true || !mounted) return;
        }
        final occurrence = row['scheduled_at'] ?? row['one_shot_missed_at'];
        result = await _platform.invoke<bool>('changeTask', {
          ...args,
          'action': action,
          'occurrence': ?occurrence,
        });
      }
      if (!mounted) return;
      final message = switch (result) {
        true || 'exact' => null,
        'approx' => 'Android sẽ nhắc gần giờ đã chọn.',
        'blocked' => 'Đã lưu việc. Thông báo đang tắt.',
        'invalid' => 'Không đổi được ngày âm.',
        'past' => 'Chọn giờ trong tương lai.',
        _ => 'Việc đã thay đổi. Kiểm tra lại danh sách.',
      };
      if (message != null) _message(message);
      await _load();
    } catch (_) {
      if (mounted) _message('Chưa kiểm tra được thay đổi.');
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _skipAllMissed() async {
    if (_changing || _missed.isEmpty) return;
    setState(() => _changing = true);
    try {
      await _platform.invoke<int>('skipAllMissedTasks');
      await _load();
    } catch (_) {
      if (mounted) _message('Chưa kiểm tra được thay đổi.');
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  int _fireAt(Json row) => (row['fire_at'] ?? row['due_at']) as int;

  Widget _list(
    List<Json> rows,
    String empty, {
    bool done = false,
    Iterable<MoneyDue>? dues,
  }) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (rows.isEmpty && (dues == null || (_money != null && dues.isEmpty)))
          Padding(padding: const EdgeInsets.all(16), child: Text(empty)),
        for (final due in dues ?? const <MoneyDue>[])
          ListTile(
            title: Text(due.name),
            subtitle: Wrap(
              children: [
                const Text('MoneyFlow'),
                Text(' · ${due.date.split('-').reversed.join('/')}'),
              ],
            ),
            onTap: () => openMoney(due.page.path),
          ),
        for (final row in rows)
          ListTile(
            title: Text(row['title'] as String),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    stamp(DateTime.fromMillisecondsSinceEpoch(_fireAt(row))),
                    if (row['rule'] != 'once') repeatLabel(storedRule(row)),
                    if ((row['note'] as String).isNotEmpty)
                      row['note'] as String,
                  ].join(' · '),
                ),
                if (row['occurrence_status'] == 'missed')
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: _changing
                            ? null
                            : () => _change(row, 'done'),
                        child: const Text('Xong'),
                      ),
                      TextButton(
                        onPressed: _changing
                            ? null
                            : () => _change(row, 'skip'),
                        child: const Text('Bỏ qua'),
                      ),
                    ],
                  ),
              ],
            ),
            trailing: done || row['occurrence_status'] == 'missed'
                ? null
                : PopupMenuButton<String>(
                    enabled: !_changing,
                    tooltip: 'Thao tác với việc',
                    onSelected: (action) => unawaited(_change(row, action)),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'done', child: Text('Xong')),
                      const PopupMenuItem(
                        value: 'snooze',
                        child: Text('Hoãn 15 phút'),
                      ),
                      const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                      PopupMenuItem(
                        value: 'stop',
                        child: Text(
                          row['rule'] == 'once' ? 'Hủy nhắc' : 'Dừng cả chuỗi',
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _active ?? [];
    final now = DateTime.now();
    final tomorrow = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    final today = <Json>[], upcoming = <Json>[];
    for (final row in rows) {
      (_fireAt(row) < tomorrow ? today : upcoming).add(row);
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_showMissed ? 'Nhắc đã lỡ' : 'Việc'),
          leading: _showMissed
              ? BackButton(onPressed: () => setState(() => _showMissed = false))
              : null,
          actions: [
            if (!_showMissed && _missed.isNotEmpty)
              IconButton(
                tooltip: 'Nhắc đã lỡ (${_missed.length})',
                icon: const Icon(Icons.notifications_paused_outlined),
                onPressed: () => setState(() => _showMissed = true),
              ),
            IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
            ),
          ],
          bottom: _showMissed
              ? null
              : const TabBar(
                  labelPadding: EdgeInsets.symmetric(horizontal: 2),
                  tabs: [
                    Tab(text: 'Hôm nay'),
                    Tab(text: 'Sắp tới'),
                    Tab(text: 'Đã xong'),
                    Tab(text: 'Lịch'),
                  ],
                ),
        ),
        body: Column(
          children: [
            if (_failed)
              const ListTile(
                title: Text('Chưa đọc được danh sách việc. Hãy tải lại.'),
              ),
            if (!_showMissed && _moneyFailed)
              const ListTile(title: Text('Chưa đọc được MoneyFlow')),
            if (!_showMissed && _money?.enabled == false)
              ListTile(
                title: const Text('Nhắc MoneyFlow đang tắt'),
                trailing: TextButton(
                  onPressed: () => openMoney(MoneyPage.reminders.path),
                  child: const Text('Cài đặt'),
                ),
              ),
            if (_mode == 'blocked')
              ListTile(
                title: const Text('Thông báo việc đang tắt'),
                trailing: TextButton(
                  onPressed: () => _platform.invoke<void>('reminderSettings'),
                  child: const Text('Cài đặt'),
                ),
              ),
            if (_showMissed && _missed.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _changing ? null : _skipAllMissed,
                  child: const Text('Bỏ qua tất cả'),
                ),
              ),
            Expanded(
              child: _active == null
                  ? (_failed
                        ? const SizedBox.shrink()
                        : const Center(child: CircularProgressIndicator()))
                  : _showMissed
                  ? _list(_missed, 'Không có nhắc đã lỡ.')
                  : TabBarView(
                      children: [
                        _list(
                          today,
                          'Hôm nay bạn không còn việc nào.',
                          dues: (_money?.dues ?? const <MoneyDue>[]).where(
                            (due) => due.date == _money?.today,
                          ),
                        ),
                        _list(
                          upcoming,
                          'Chưa có việc sắp tới.',
                          dues: (_money?.dues ?? const <MoneyDue>[]).where(
                            (due) => due.date != _money?.today,
                          ),
                        ),
                        _list(_done, 'Chưa có việc đã xong.', done: true),
                        TaskCalendar(
                          rows: [...rows, ..._done, ..._missed],
                          onAdd: _changing
                              ? null
                              : (date) => _change({}, 'add', date: date),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
