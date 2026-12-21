import 'package:material_ui/material_ui.dart';

import '../actions/plan.dart';
import 'lunar.dart';
import 'task_schedule.dart';

class TaskCalendar extends StatefulWidget {
  const TaskCalendar({super.key, required this.rows, required this.onAdd});
  final List<Json> rows;
  final ValueChanged<DateTime>? onAdd;
  @override
  State<TaskCalendar> createState() => _TaskCalendarState();
}

class _TaskCalendarState extends State<TaskCalendar> {
  DateTime selected = DateTime.now();

  void move(int offset) {
    setState(() => selected = DateTime(selected.year, selected.month + offset));
  }

  // Project repeats in the visible month only. Snoozes and history already
  // have their own rows, so expand only the actual next scheduled deadline.
  Map<int, List<(DateTime, Json)>> _entries() {
    final start = DateTime(selected.year, selected.month);
    final end = DateTime(selected.year, selected.month + 1);
    final result = <int, List<(DateTime, Json)>>{};
    void add(DateTime at, Json row) {
      if (!at.isBefore(start) && at.isBefore(end)) {
        (result[at.day] ??= []).add((at, row));
      }
    }

    for (final row in widget.rows) {
      final fire = row['fire_at'] ?? row['due_at'];
      if (fire is! int) continue;
      final at = DateTime.fromMillisecondsSinceEpoch(fire);
      if (row['one_shot_missed_at'] == null ||
          row['occurrence_status'] == 'missed') {
        add(at, row);
      }
      if (row['occurrence_status'] != null ||
          row['next_at'] != fire ||
          row['rule'] == 'once' ||
          !at.isBefore(end)) {
        continue;
      }
      final rule = storedRule(row);
      var cursor = at.isBefore(start)
          ? start.subtract(const Duration(milliseconds: 1))
          : at;
      while (true) {
        final next = nextTaskPreview(cursor, at, rule);
        if (next == null || !next.isAfter(cursor) || !next.isBefore(end)) break;
        add(next, row);
        cursor = next;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final first = DateTime(selected.year, selected.month);
    final last = DateTime(selected.year, selected.month + 1, 0).day;
    final offset = first.weekday - 1;
    final lunar = toLunar(selected);
    final entries = _entries();
    final items = entries[selected.day] ?? [];
    items.sort((a, b) => a.$1.compareTo(b.$1));
    final today = DateTime.now();
    Widget cell(int day) {
      if (day < 1 || day > last) return const SizedBox.shrink();
      final date = DateTime(selected.year, selected.month, day);
      final l = toLunar(date);
      final active = day == selected.day;
      final isToday = DateUtils.isSameDay(date, today);
      final ink = active ? colors.onPrimary : colors.onSurface;
      return Semantics(
        selected: active,
        label:
            '$day/${date.month}/${date.year} · ${l?.label ?? "Không đổi được"}${entries.containsKey(day) ? " · Có việc" : ""}',
        child: InkWell(
          onTap: () => setState(() => selected = date),
          child: Container(
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              color: active
                  ? colors.primary
                  : isToday
                  ? colors.primaryContainer
                  : null,
              borderRadius: BorderRadius.circular(10),
            ),
            constraints: const BoxConstraints(minHeight: 60),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                ),
                if (l != null) ...[
                  Text(
                    l.day == 1 ? '1/${l.month}' : '${l.day}',
                    style: TextStyle(
                      fontSize: 11,
                      color: active ? ink : colors.onSurfaceVariant,
                    ),
                  ),
                  if (l.leap)
                    FittedBox(
                      child: Text(
                        'nhuận',
                        style: TextStyle(fontSize: 10, color: ink),
                      ),
                    ),
                ],
                SizedBox(
                  height: 7,
                  child: entries.containsKey(day)
                      ? Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active ? ink : colors.onSurfaceVariant,
                            ),
                            child: const SizedBox.square(dimension: 5),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Tháng trước',
              onPressed: first.year == 1900 && first.month == 1
                  ? null
                  : () => move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Center(
                child: Text(
                  'Tháng ${first.month}/${first.year}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Tháng sau',
              onPressed: first.year == 2199 && first.month == 12
                  ? null
                  : () => move(1),
              icon: const Icon(Icons.chevron_right),
            ),
            TextButton(
              onPressed: () => setState(() => selected = DateTime.now()),
              child: const Text('Về hôm nay'),
            ),
          ],
        ),
        Row(
          children: [
            for (final label in const [
              'T2',
              'T3',
              'T4',
              'T5',
              'T6',
              'T7',
              'CN',
            ])
              Expanded(child: Center(child: Text(label))),
          ],
        ),
        for (var i = 1 - offset; i <= last; i += 7)
          Row(
            children: [
              for (var j = 0; j < 7; j++) Expanded(child: cell(i + j)),
            ],
          ),
        const Divider(),
        Text(
          '${selected.day}/${selected.month}/${selected.year} · ${lunar?.label ?? "Không đổi được"}',
          textAlign: TextAlign.center,
        ),
        if (lunar?.holiday case final name?)
          Text(
            name,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        TextButton.icon(
          onPressed: widget.onAdd == null
              ? null
              : () => widget.onAdd!(selected),
          icon: const Icon(Icons.add),
          label: const Text('Thêm việc ngày này'),
        ),
        if (items.isEmpty) const Center(child: Text('Chưa có việc ngày này.')),
        for (final (at, row) in items)
          ListTile(
            title: Text(row['title'] as String),
            subtitle: Text(
              [
                stamp(at),
                if (row['rule'] != 'once') repeatLabel(storedRule(row)),
                if (row['occurrence_status'] == 'done') 'Đã xong',
                if (row['occurrence_status'] == 'missed') 'Đã lỡ',
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}
