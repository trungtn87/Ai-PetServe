import 'package:material_ui/material_ui.dart';

import '../actions/plan.dart';
import '../alarm/data/alarm_platform.dart';
import '../alarm/presentation/countdown_screen.dart';
import 'task_schedule.dart';
import 'lunar.dart';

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
  var ring = data['ring'] == true || data['ring'] == 1;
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
  var lunar = data['calendar'] == 'lunar';
  var advances = advanceDays(data);
  void changeRule(String value, bool useLunar) {
    rule = value;
    lunar = useLunar && (rule == 'monthly' || rule == 'yearly');
    final origin = lunar ? toLunar(wallDay) : null;
    day = (origin?.day ?? wallDay.day).toString();
    month = (origin?.month ?? wallDay.month).toString();
    advances = advanceDays({
      'rule': rule,
      'calendar': lunar ? 'lunar' : 'solar',
    });
  }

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
            final showAdvance = rule == 'yearly' || lunar;
            (RegExpMatch?, int, int, bool, Json) readFields() {
              final time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$')
                  .firstMatch(clock);
              final d = int.tryParse(day) ?? 0, m = int.tryParse(month) ?? 0;
              final leap = !lunar && rule == 'yearly' && d == 29 && m == 2;
              final recurrence = <String, dynamic>{
                'rule': rule,
                'calendar': lunar ? 'lunar' : 'solar',
                'advanceDays': advances,
                if (rule == 'weekly') 'ruleDay': weekday,
                if (rule == 'monthly' || rule == 'yearly') 'ruleDay': d,
                if (rule == 'yearly') 'ruleMonth': m,
                if (leap) 'leapMarch': march,
              };
              return (time, d, m, leap, recurrence);
            }

            final (time, _, _, leap, recurrence) = readFields();
            final now = DateTime.now();
            final preview = lunar && time != null
                ? nextTaskPreview(
                    now,
                    DateTime.utc(
                      2000,
                      1,
                      1,
                      int.parse(time[1]!),
                      int.parse(time[2]!),
                    ),
                    recurrence,
                  )
                : null;
            void save() {
              // A submit can arrive before the next frame rebuilds the preview.
              final (time, d, m, leap, recurrence) = readFields();
              final now = DateTime.now();
              final parsed = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)
                  ? DateTime.tryParse('${date}T00:00Z')
                  : null;
              final validDate =
                  parsed != null &&
                  '${parsed.year}-${two(parsed.month)}-${two(parsed.day)}' ==
                      date;

              final yearly =
                  m >= 1 &&
                  m <= 12 &&
                  d >= 1 &&
                  (lunar ? d <= 30 : DateTime(2000, m, d).month == m);
              if (title.isEmpty ||
                  title.length > 200 ||
                  note.length > 2000 ||
                  time == null ||
                  rule == 'once' && !validDate ||
                  rule == 'monthly' && (d < 1 || d > (lunar ? 30 : 31)) ||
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
              // Only edit the schedule if a scheduling field changed.
              final retained =
                  (data['calendar'] == 'lunar') == lunar &&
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
              if (next == null) {
                refresh(() => error = 'Không đổi được ngày âm.');
                return;
              }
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
              data['ring'] = ring;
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
              title: Text(
                data['fromCalendar'] == true ? 'Thêm việc' : 'Sửa việc',
              ),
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
                    onChanged: (value) =>
                        refresh(() => changeRule(value!, lunar)),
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
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Dương')),
                        ButtonSegment(value: true, label: Text('Âm')),
                      ],
                      selected: {lunar},
                      onSelectionChanged: (v) =>
                          refresh(() => changeRule(rule, v.single)),
                    ),
                  if (rule == 'monthly' || rule == 'yearly')
                    KeyedSubtree(
                      key: ValueKey((rule, lunar)),
                      child: field(
                        lunar ? 'Ngày âm (1–30)' : 'Ngày',
                        day,
                        (v) => refresh(() => day = v),
                      ),
                    ),
                  if (rule == 'yearly')
                    KeyedSubtree(
                      key: ValueKey(lunar),
                      child: field(
                        lunar ? 'Tháng âm (1–12)' : 'Tháng',
                        month,
                        (v) => refresh(() => month = v),
                      ),
                    ),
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
                  KeyedSubtree(
                    key: const ValueKey('clock'),
                    child: field(
                      'Giờ (HH:mm)',
                      clock,
                      (v) => refresh(() => clock = v),
                    ),
                  ),
                  if (lunar && time != null)
                    Text(
                      preview == null
                          ? 'Không đổi được ngày âm.'
                          : 'Lần tới · ${stamp(preview)}',
                    ),
                  if (showAdvance) ...[
                    const SizedBox(height: 8),
                    const Text('Nhắc trước lúc 08:00 · tối đa 3 mốc'),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final n in advances)
                          InputChip(
                            label: Text(n == 0 ? 'Đúng ngày' : '$n ngày'),
                            onDeleted: () => refresh(() => advances.remove(n)),
                          ),
                        if (advances.length < 3)
                          PopupMenuButton<int>(
                            tooltip: 'Thêm mốc',
                            onSelected: (n) => refresh(() {
                              advances.add(n);
                              advances.sort((a, b) => b.compareTo(a));
                            }),
                            itemBuilder: (_) => [
                              for (var n = 0; n <= 30; n++)
                                if (!advances.contains(n))
                                  PopupMenuItem(
                                    value: n,
                                    child: Text(
                                      n == 0 ? '0 ngày (đúng ngày)' : '$n ngày',
                                    ),
                                  ),
                            ],
                            child: const Chip(label: Text('+ Thêm mốc')),
                          ),
                        if (advances.isNotEmpty)
                          TextButton(
                            onPressed: () => refresh(advances.clear),
                            child: const Text('Tắt nhắc trước'),
                          )
                        else
                          const Text('Đã tắt nhắc trước'),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: ring
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).dividerColor,
                      ),
                    ),
                    child: SwitchListTile(
                      title: const Text('Reo chuông'),
                      subtitle: const Text(
                        'Reo tới khi bạn bấm Xong hoặc Hoãn',
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      value: ring,
                      onChanged: (v) => refresh(() => ring = v),
                    ),
                  ),
                  if (ring) RingPermissions(platform: AlarmPlatform.instance),
                  if (data['zoneId'] case final String zone) Text(zone),
                  if (error != null) Text(error!),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: save,
                  child: Text(
                    data['fromCalendar'] == true ? 'Thêm việc' : 'Cập nhật',
                  ),
                ),
              ],
            );
          },
        ),
      ) ??
      false;
}
