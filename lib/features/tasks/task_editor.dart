import 'package:material_ui/material_ui.dart';

import '../actions/plan.dart';
import 'task_schedule.dart';

Future<bool> editTaskDraft(BuildContext context, StepDraft draft) async {
  final data = draft.data;
  final initial = draft.at ?? draft.day;
  final target = data['target'] as Map?;
  final zonedEdit = target != null && data['zoneId'] != null;
  final storedAt = target?['next_at'] ?? target?['due_at'] ?? target?['at'];
  final useStoredTime =
      target != null &&
      data['wallDate'] == null &&
      (storedAt == null || storedAt == data['at']);
  var title = data['newTitle'] as String? ?? draft.label;
  var note = data['note'] as String? ?? '';
  var rule = data['rule'] as String? ?? 'once';
  final savedDate =
      data['wallDate'] as String? ??
      (useStoredTime ? target['wallDate'] as String? : null) ??
      '${initial.year}-${two(initial.month)}-${two(initial.day)}';
  var date = savedDate;
  // A snooze moves a single deadline, never the clock of a recurring rule.
  final savedTime = useStoredTime && rule == 'once'
      ? target['wallTime'] as String?
      : data['localTime'] as String?;
  final savedClock =
      savedTime?.split(':').take(2).join(':') ??
      (draft.at == null ? '' : '${two(initial.hour)}:${two(initial.minute)}');
  var clock = savedClock;
  final wallDay = DateTime.parse('${savedDate}T00:00Z');
  var day = (data['ruleDay'] ?? wallDay.day).toString();
  var month = (data['ruleMonth'] ?? wallDay.month).toString();
  var weekday = rule == 'weekly' ? data['ruleDay'] as int : wallDay.weekday;
  bool? march = data['leapMarch'] as bool?;
  String? error;
  return await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) {
            Widget field(
              String label,
              String value,
              ValueChanged<String> set,
            ) => TextFormField(
              initialValue: value,
              decoration: InputDecoration(labelText: label),
              onChanged: (v) => set(v.trim()),
            );
            final leap = rule == 'yearly' && day == '29' && month == '2';
            void save() {
              final now = DateTime.now();
              final time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$')
                  .firstMatch(clock);
              final parsed = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)
                  ? DateTime.tryParse('${date}T00:00Z')
                  : null;
              final validDate =
                  parsed != null &&
                  '${parsed.year}-${two(parsed.month)}-${two(parsed.day)}' ==
                      date;
              final d = int.tryParse(day) ?? 0, m = int.tryParse(month) ?? 0;
              final yearly =
                  m >= 1 &&
                  m <= 12 &&
                  d >= 1 &&
                  DateTime(2000, m, d).month == m;
              if (title.isEmpty ||
                  title.length > 200 ||
                  note.length > 2000 ||
                  time == null ||
                  rule == 'once' && !validDate ||
                  rule == 'monthly' && (d < 1 || d > 31) ||
                  rule == 'yearly' && (!yearly || leap && march == null)) {
                refresh(
                  () => error = 'Kiểm tra tiêu đề, ngày giờ và quy tắc lặp.',
                );
                return;
              }
              final base = rule == 'once' ? parsed! : now;
              final hour = int.parse(time[1]!);
              final minute = int.parse(time[2]!);
              // Keep the input independent of any DST gap in the device preview.
              final enteredClock = '${two(hour)}:${two(minute)}';
              final entered = (rule == 'once' ? DateTime.new : DateTime.utc)(
                base.year,
                base.month,
                base.day,
                hour,
                minute,
              );
              final recurrence = <String, dynamic>{
                'rule': rule,
                if (rule == 'weekly') 'ruleDay': weekday,
                if (rule == 'monthly' || rule == 'yearly') 'ruleDay': d,
                if (rule == 'yearly') 'ruleMonth': m,
                if (leap) 'leapMarch': march,
              };
              // Only edit the schedule if a scheduling field changed.
              final retained =
                  useStoredTime &&
                  (data['rule'] ?? 'once') == rule &&
                  (rule != 'once' || savedDate == date) &&
                  savedClock == enteredClock &&
                  (recurrence['ruleDay'] == null ||
                      recurrence['ruleDay'] == data['ruleDay']) &&
                  (recurrence['ruleMonth'] == null ||
                      recurrence['ruleMonth'] == data['ruleMonth']) &&
                  (!leap || march == data['leapMarch']);
              final next = nextTaskPreview(now, entered, recurrence);
              // Android resolves the wall date and clock in the task's original zone.
              if (!retained && !zonedEdit && !next.isAfter(now)) {
                refresh(() => error = 'Chọn giờ trong tương lai.');
                return;
              }
              data.remove('ruleDay');
              data.remove('ruleMonth');
              data.remove('leapMarch');
              data.addAll(recurrence);
              draft.setTime(retained ? initial : next);
              data['localTime'] = enteredClock;
              data['note'] = note;
              if (retained) {
                data['keepSchedule'] = true;
              } else {
                data.remove('keepSchedule');
                if (rule == 'once') data['wallDate'] = date;
              }
              if (draft.kind == Kind.taskEdit) {
                data['newTitle'] = title;
              } else {
                draft.label = title;
              }
              draft.result = '';
              Navigator.pop(context, true);
            }

            return AlertDialog(
              insetPadding: const EdgeInsets.all(8),
              title: const Text('Sửa việc'),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  field('Tiêu đề', title, (v) => title = v),
                  field('Ghi chú', note, (v) => note = v),
                  DropdownButtonFormField<String>(
                    initialValue: rule,
                    decoration: const InputDecoration(labelText: 'Lặp'),
                    items: const [
                      DropdownMenuItem(value: 'once', child: Text('Một lần')),
                      DropdownMenuItem(
                        value: 'daily',
                        child: Text('Hằng ngày'),
                      ),
                      DropdownMenuItem(
                        value: 'weekly',
                        child: Text('Hằng tuần'),
                      ),
                      DropdownMenuItem(
                        value: 'monthly',
                        child: Text('Hằng tháng'),
                      ),
                      DropdownMenuItem(
                        value: 'yearly',
                        child: Text('Hằng năm'),
                      ),
                    ],
                    onChanged: (value) => refresh(() => rule = value!),
                  ),
                  if (rule == 'once')
                    field('Ngày (YYYY-MM-DD)', date, (v) => date = v),
                  if (rule == 'weekly')
                    DropdownButtonFormField<int>(
                      initialValue: weekday,
                      decoration: const InputDecoration(
                        labelText: 'Ngày trong tuần',
                      ),
                      items: [
                        for (var i = 1; i <= 7; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(i == 7 ? 'Chủ nhật' : 'Thứ ${i + 1}'),
                          ),
                      ],
                      onChanged: (value) => refresh(() => weekday = value!),
                    ),
                  if (rule == 'monthly' || rule == 'yearly')
                    KeyedSubtree(
                      key: ValueKey(rule),
                      child: field('Ngày', day, (v) => refresh(() => day = v)),
                    ),
                  if (rule == 'yearly')
                    field('Tháng', month, (v) => refresh(() => month = v)),
                  if (leap)
                    DropdownButtonFormField<bool>(
                      initialValue: march,
                      decoration: const InputDecoration(
                        labelText: 'Năm không nhuận',
                      ),
                      items: const [
                        DropdownMenuItem(value: false, child: Text('28/2')),
                        DropdownMenuItem(value: true, child: Text('1/3')),
                      ],
                      onChanged: (value) => refresh(() => march = value),
                    ),
                  field('Giờ (HH:mm)', clock, (v) => clock = v),
                  if (data['zoneId'] case final String zone) Text(zone),
                  if (error != null) Text(error!),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
                FilledButton(onPressed: save, child: const Text('Cập nhật')),
              ],
            );
          },
        ),
      ) ??
      false;
}
