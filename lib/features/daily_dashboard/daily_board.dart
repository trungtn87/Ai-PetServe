import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/deadlines.dart';

import '../money.dart';
import '../pet_overlay/pet_menu_items.dart';
import 'daily_data.dart';
import 'drive_section.dart';

class DailyBoard extends StatefulWidget {
  const DailyBoard({
    super.key,
    required this.source,
    this.onClose,
    this.memoryBuilder,
    this.insightsBuilder,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
    this.onPanCancel,
  });

  final DailySource source;
  final WidgetBuilder? memoryBuilder, insightsBuilder;
  final VoidCallback? onClose, onPanCancel;
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;

  @override
  State<DailyBoard> createState() => _DailyBoardState();
}

class _DailyBoardState extends State<DailyBoard> {
  bool get compact => widget.onClose != null;
  DailySource get source => widget.source;
  DailyTasks? _tasks;
  DailyMoney? _money;
  bool _busy = false, _failed = false, _moneyError = false;
  DailyPreferences _prefs = const DailyPreferences();
  String? _message;
  int _generation = 0;
  Timer? _boundary;
  DailyTask? _preview;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _boundary?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ++_generation;
    _boundary?.cancel();
    unawaited(_loadExtras(token));
    try {
      final result = await source.tasks();
      if (!mounted || token != _generation) return;
      setState(() {
        _failed = false;
        _tasks = result;
        _preview = null;
      });
      final now = source.clock();
      final evening = DateTime(now.year, now.month, now.day, 20);
      var boundary = now.isBefore(evening)
          ? evening
          : DateTime(now.year, now.month, now.day + 1);
      // The financial day rolls over at UTC+7, even when travelling.
      final vietnam = now.toUtc().add(const Duration(hours: 7));
      final rollover = DateTime.utc(
        vietnam.year,
        vietnam.month,
        vietnam.day + 1,
      ).subtract(const Duration(hours: 7));
      if (rollover.isBefore(boundary)) boundary = rollover;
      if (result.nextSourceMidnight case final midnight?) {
        final reset = DateTime.fromMillisecondsSinceEpoch(midnight);
        if (reset.isBefore(boundary)) boundary = reset;
      }
      if (result.today.isNotEmpty) {
        final due = DateTime.fromMillisecondsSinceEpoch(
          result.today.first.at + 1,
        );
        if (due.isBefore(boundary) && due.isAfter(now)) boundary = due;
      }
      _boundary = Timer(boundary.difference(now), () {
        if (_current && !_busy) _load();
      });
    } catch (_) {
      if (!mounted || token != _generation) return;
      setState(() {
        _failed = true;
        _tasks = null;
        _preview = null;
      });
    }
  }

  Future<void> _loadExtras(int token) async {
    final prefs = await DailyPreferences.load().catchError(
      (Object _) => const DailyPreferences(),
    );
    if (!mounted || token != _generation) return;
    setState(() {
      _prefs = prefs;
      _money = null;
      _moneyError = false;
    });
    if (compact && !prefs.count) return;
    try {
      final result = await source.money();
      if (mounted && token == _generation) setState(() => _money = result);
    } catch (_) {
      if (mounted && token == _generation) setState(() => _moneyError = true);
    }
  }

  bool get _current => mounted && ModalRoute.of(context)?.isCurrent != false;

  Future<void> _openTasks([bool missed = false]) async {
    if (await source.openTasks(missed: missed)) {
      if (mounted) widget.onClose?.call();
    } else if (mounted) {
      setState(() => _message = 'Chưa mở được Việc. Hãy mở từ Trang chủ.');
    }
  }

  Future<void> _perform(DailyTask item, DailyAction action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final outcome = await source.change(item, action, current: () => _current);
    if (!mounted) return;
    if (outcome == DailyResult.openTasks) await _openTasks(item.missed);
    if (!mounted) return;
    setState(() {
      _message = switch (outcome) {
        DailyResult.changed => 'Việc đã thay đổi. Đã bỏ qua.',
        DailyResult.approximate => 'Đã dời. Android sẽ nhắc gần giờ đã chọn.',
        DailyResult.notificationsOff => 'Đã lưu. Thông báo việc đang tắt.',
        DailyResult.unknown => 'Chưa rõ kết quả. Hãy kiểm tra lại trong Việc.',
        DailyResult.openTasks => _message,
        DailyResult.saved => switch (action) {
          DailyAction.tomorrow => 'Đã dời sang ngày mai.',
          DailyAction.snooze => 'Đã hoãn 15 phút.',
          DailyAction.done => 'Đã xong lượt này.',
        },
      };
    });
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openBuilder(WidgetBuilder builder) async {
    if (!await source.available() || !_current || !mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: builder));
    if (_current) _load();
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _row(DailyTask task, {bool done = false}) {
    final lateTask =
        !done &&
        (task.missed || task.at < source.clock().millisecondsSinceEpoch);
    final fallback = _tasks!.blocked || !task.hasTarget;
    final title = Text(
      task.title,
      maxLines: compact ? 1 : null,
      overflow: compact ? TextOverflow.ellipsis : null,
      style: Theme.of(context).textTheme.titleSmall,
    );
    final note = [
      if (lateTask && !task.missed) 'Quá hạn',
      task.label,
      if ((!compact || task.differentWallTime) && task.zone.isNotEmpty)
        task.zone,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                Text(
                  note,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: lateTask
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ],
            ),
          ),
          if (!done && fallback)
            IconButton(
              tooltip: 'Mở Việc',
              icon: const Icon(Icons.open_in_new),
              onPressed: _busy ? null : () => _openTasks(task.missed),
            )
          else if (!done) ...[
            IconButton(
              tooltip: 'Xong',
              icon: const Icon(Icons.check_circle_outline),
              onPressed: _busy ? null : () => _perform(task, DailyAction.done),
            ),
            if (task.canSnooze)
              IconButton(
                tooltip: 'Hoãn 15 phút',
                icon: const Icon(Icons.snooze_outlined),
                onPressed: _busy
                    ? null
                    : () => _perform(task, DailyAction.snooze),
              ),
          ],
        ],
      ),
    );
  }

  Widget _summary(DailyTasks data) {
    final choices = data.remaining.where((t) => t.canMove).toList();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ExpansionTile(
        key: ValueKey(('summary', _evening)),
        initiallyExpanded: _evening || _preview != null,
        title: const Text('Tổng kết tối'),
        subtitle: Text(
          '${data.doneToday} lượt hôm nay đã xong · Còn ${data.count}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          if (data.blocked && choices.isNotEmpty)
            TextButton(
              onPressed: _busy ? null : _openTasks,
              child: const Text('Mở Việc để kiểm tra quyền'),
            )
          else if (choices.isEmpty)
            const Text('Không có việc một lần cần dời.')
          else if (_preview case final task?) ...[
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            Text('Ngày mai · ${shortStamp(task.next!.wall)} · ${task.zone}'),
            Wrap(
              children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _preview = null),
                  child: const Text('Giữ nguyên'),
                ),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _perform(task, DailyAction.tomorrow),
                  child: const Text('Xác nhận dời'),
                ),
              ],
            ),
          ] else ...[
            const Text('Chọn từng việc một lần để xem giờ ngày mai.'),
            for (final task in choices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(task.title),
                subtitle: Text('${task.label} · ${task.zone}'),
                trailing: const Icon(Icons.arrow_forward),
                onTap: _busy ? null : () => setState(() => _preview = task),
              ),
          ],
        ],
      ),
    );
  }

  bool get _evening => _prefs.evening && source.clock().hour >= 20;

  Widget _due(MoneyDue due) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(switch (due.page) {
      MoneyPage.debts => 'Công nợ',
      MoneyPage.recurring => 'Lịch tài chính',
      MoneyPage.reminders => 'Nhắc hạn công nợ',
    }),
    subtitle: Text(due.date.split('-').reversed.join('/')),
    trailing: const Icon(Icons.open_in_new),
    onTap: () async {
      if (!await source.available() || !_current) return;
      if (!await openMoney(due.page.path) && mounted) {
        setState(() => _message = 'Chưa mở được MoneyFlow.');
      }
    },
  );

  List<Widget> _financial() {
    final money = _money;
    if (compact && !_prefs.count) return [];
    if (_moneyError) return [const Text('Chưa đọc được MoneyFlow.')];
    if (money == null) {
      return compact ? [] : [const Text('Đang đọc MoneyFlow…')];
    }
    if (compact) return [Text('MoneyFlow · ${money.today.length} hạn hôm nay')];
    return [
      _heading('MoneyFlow · Giờ Việt Nam'),
      if (!money.enabled) const Text('Nhắc MoneyFlow đang tắt'),
      const Text('Hôm nay'),
      if (money.today.isEmpty) const Text('Không có khoản đến hạn.'),
      ...money.today.map(_due),
      const Text('7 ngày tới'),
      if (money.upcoming.isEmpty) const Text('Không có khoản sắp đến hạn.'),
      ...money.upcoming.map(_due),
    ];
  }

  List<Widget> _body() {
    final data = _tasks;
    if (data == null) {
      if (_failed) {
        return [const Text('Chưa đọc được việc trên máy. Hãy tải lại.')];
      }
      return [const LinearProgressIndicator()];
    }
    return [
      if (_message != null) Semantics(liveRegion: true, child: Text(_message!)),
      if (data.blocked) const Text('Kiểm tra quyền nhắc trong Việc.'),
      if (compact) ...[
        if (data.count == 0) const Text('Hôm nay bạn không còn việc nào.'),
        ...data.firstThree.map(_row),
        if (data.count > 3) Text('Còn ${data.count - 3} việc khác'),
      ] else ...[
        if (_evening) _summary(data),
        if (data.overdue.isNotEmpty)
          _heading('Quá hạn · ${data.overdue.length}'),
        ...data.overdue.map(_row),
        _heading('Trong hôm nay · ${data.today.length}'),
        if (data.today.isEmpty) const Text('Không có lịch còn lại trong ngày.'),
        ...data.today.map(_row),
        if (!_evening) _summary(data),
        ExpansionTile(
          title: Text('Sắp tới · ${data.upcoming.length}'),
          children: [
            for (final task in data.upcoming)
              ListTile(
                title: Text(task.title),
                subtitle: Text('${task.label} · ${task.zone}'),
                onTap: _openTasks,
              ),
          ],
        ),
        ExpansionTile(
          title: Text('Đã xong · ${data.done.length}'),
          children: [for (final task in data.done) _row(task, done: true)],
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final count = _tasks?.count;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: compact ? BorderRadius.circular(22) : null,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: widget.onPanStart,
              onPanUpdate: widget.onPanUpdate,
              onPanEnd: widget.onPanEnd,
              onPanCancel: widget.onPanCancel,
              child: Row(
                children: [
                  if (!compact)
                    const BackButton()
                  else
                    const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      count == null ? 'Hôm nay' : 'Hôm nay · Còn $count',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tải lại',
                    onPressed: _busy ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                  if (compact)
                    IconButton(
                      tooltip: 'Thu gọn',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  ..._body(),
                  ..._financial(),
                  if (!compact) ...[
                    const Divider(height: 32),
                    DriveSection(
                      key: ValueKey(_generation),
                      clock: source.clock,
                    ),
                    if (widget.memoryBuilder case final builder?)
                      ListTile(
                        title: const Text('Trí nhớ'),
                        onTap: () => _openBuilder(builder),
                      ),
                    if (widget.insightsBuilder case final builder?)
                      ListTile(
                        title: const Text('Phân tích'),
                        onTap: () => _openBuilder(builder),
                      ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            if (compact)
              TextButton.icon(
                onPressed: _busy ? null : _openTasks,
                icon: const Icon(Icons.list_alt),
                label: const Text('Xem tất cả trong Việc'),
              ),
          ],
        ),
      ),
    );
  }
}
