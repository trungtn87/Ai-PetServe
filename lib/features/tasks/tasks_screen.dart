import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../actions/plan.dart';
import '../alarm/data/alarm_platform.dart';
import 'task_editor.dart';
import 'task_schedule.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.missed = false});
  final bool missed;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with WidgetsBindingObserver {
  final _platform = AlarmPlatform.instance;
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
    try {
      // Android is the sole writer, including during boot and notification actions.
      final mode = await _platform.invoke<String>('prepareTasks');
      final db = await openReadOnlyDatabase(
        path.join(await getDatabasesPath(), 'z_tasks.db'),
        singleInstance: false,
      );
      try {
        const fields =
            't.*,r.rule,r.zone,r.rule_day,r.rule_month,r.leap_march,r.local_time,r.next_at,r.registration';
        final active = await db.rawQuery('''
          SELECT $fields, (
            SELECT scheduled_at FROM occurrences WHERE reminder_id=r.id
              AND r.rule='once' AND status='missed' LIMIT 1
          ) AS one_shot_missed_at
          FROM tasks t JOIN reminders r ON t.id=r.task_id
          WHERE t.status='active' ORDER BY t.due_at
        ''');
        final occurrences = await db.rawQuery('''
          SELECT $fields,o.scheduled_at,o.fire_at,o.status AS occurrence_status
          FROM occurrences o JOIN reminders r ON o.reminder_id=r.id
          JOIN tasks t ON r.task_id=t.id
          WHERE o.status IN ('done','missed') ORDER BY o.scheduled_at DESC
        ''');
        if (!mounted || version != _loadVersion) return;
        setState(() {
          _mode = mode;
          _active = active;
          _done = occurrences
              .where((row) => row['occurrence_status'] == 'done')
              .toList();
          _missed = occurrences
              .where((row) => row['occurrence_status'] == 'missed')
              .toList();
          _failed = false;
        });
      } finally {
        await db.close();
      }
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    }
  }

  Future<void> _change(Json row, String action) async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final args = <String, dynamic>{
        'id': row['id'],
        'version': row['version'],
      };
      Object? result;
      if (action == 'edit') {
        final draft = StepDraft(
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
          ...args,
          'at': data['at'],
          'title': data['newTitle'],
          'note': data['note'],
          'zone': data['zoneId'],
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
        final occurrence =
            row['scheduled_at'] ??
            (row['upcoming'] == true
                ? row['next_at']
                : row['one_shot_missed_at']);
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

  Widget _list(
    List<Json> rows,
    String empty, {
    bool done = false,
  }) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (rows.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(empty)),
        for (final row in rows)
          ListTile(
            title: Text(row['title'] as String),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    stamp(
                      DateTime.fromMillisecondsSinceEpoch(
                        (row['fire_at'] ?? row['due_at']) as int,
                      ),
                    ),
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
    final upcoming = [
      for (final row in rows)
        if ((row['due_at'] as int) >= tomorrow)
          row
        else if ((row['next_at'] as int? ?? 0) >= tomorrow)
          {...row, 'due_at': row['next_at'], 'upcoming': true},
    ]..sort((a, b) => (a['due_at'] as int).compareTo(b['due_at'] as int));
    return DefaultTabController(
      length: 3,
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
                  tabs: [
                    Tab(text: 'Hôm nay'),
                    Tab(text: 'Sắp tới'),
                    Tab(text: 'Đã xong'),
                  ],
                ),
        ),
        body: Column(
          children: [
            if (_failed)
              const ListTile(
                title: Text('Chưa đọc được danh sách việc. Hãy tải lại.'),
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
                          rows
                              .where((row) => (row['due_at'] as int) < tomorrow)
                              .toList(),
                          'Hôm nay bạn không còn việc nào.',
                        ),
                        _list(upcoming, 'Chưa có việc sắp tới.'),
                        _list(_done, 'Chưa có việc đã xong.', done: true),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
